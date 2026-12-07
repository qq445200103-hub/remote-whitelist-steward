param([string]$ProjectRoot=(Split-Path $PSScriptRoot -Parent))
$ErrorActionPreference='Stop'
$failures=New-Object System.Collections.Generic.List[string]
$results=foreach($file in Get-ChildItem -LiteralPath $ProjectRoot -Recurse -Filter *.ps1|Where-Object {$_.FullName -notmatch '\\backups\\'}){
  $tokens=$null;$parseErrors=$null
  [Management.Automation.Language.Parser]::ParseFile($file.FullName,[ref]$tokens,[ref]$parseErrors)|Out-Null
  if($parseErrors){$failures.Add($file.Name)}
  [pscustomobject]@{file=$file.Name;parseErrors=@($parseErrors|ForEach-Object Message)}
}
$plans=foreach($id in @('status','uu-recover','restart','shutdown','cancel-power','open-wechat','open-browser','open-toolbox','taildrop-receive','open-inbox')){
  $result=& (Join-Path $ProjectRoot 'scripts\Invoke-Action.ps1') -Action $id -DryRun|ConvertFrom-Json
  if(!$result.ok -or !$result.dryRun -or $result.action -ne $id){$failures.Add($id)}
  $result
}
. (Join-Path $ProjectRoot 'scripts\Get-NodeRuntime.ps1')
$nodeRuntime=Get-XclNodeRuntime -MinimumMajor 22
# Run the same native invocation as the installer in the actual shell, rather
# than relying solely on parsing or mocking Node's output.
if($nodeRuntime.major -lt 22 -or !(Test-Path -LiteralPath $nodeRuntime.path)){$failures.Add('node-version-live-check')}
$tooHighRejected=$false
try{Get-XclNodeRuntime -MinimumMajor 999|Out-Null}catch{
  if($_.Exception.Message -like '*999*'){$tooHighRejected=$true}else{throw}
}
if(!$tooHighRejected){$failures.Add('node-minimum-version-check')}
. (Join-Path $ProjectRoot 'scripts\Invoke-Tailscale.ps1')
$probe=Join-Path $PSScriptRoot 'argv-probe.mjs'
$argumentCases=@(
  @{name='status';values=@('status','--json')},
  @{name='serve-status';values=@('serve','status','--json')},
  @{name='serve-enable';values=@('serve','--bg','--https=8443','http://localhost:17401')},
  @{name='serve-disable';values=@('serve','--https=8443','off')},
  @{name='taildrop-get';values=@('file','get','/path/to/workspace\Downloads\收件 文件夹')},
  @{name='value-with-space';values=@('one argument','--flag=value with spaces')}
)
$argumentResults=foreach($case in $argumentCases){
  $bound=@($probe)+@($case.values)
  $received=Invoke-XclTailscale -ExecutablePath $nodeRuntime.path -ArgumentList $bound|ConvertFrom-Json
  $expectedJson=ConvertTo-Json -InputObject @($case.values) -Compress
  $receivedJson=ConvertTo-Json -InputObject @($received.received) -Compress
  $passed=$expectedJson -ceq $receivedJson
  if(!$passed){$failures.Add('tailscale-argv-'+$case.name)}
  [pscustomobject]@{name=$case.name;passed=$passed;received=$received.received}
}
$nativeFailureRejected=$false
try{Invoke-XclTailscale -ExecutablePath $nodeRuntime.path -ArgumentList @($probe,'--probe-fail')|Out-Null}catch{$nativeFailureRejected=$true}
if(!$nativeFailureRejected){$failures.Add('native-nonzero-exit')}
# Guard the production call sites too, not just the helper implementation.
$namedCallSites=0
foreach($script in @('Install.ps1','Rollback.ps1')){
  $tokens=$null;$parseErrors=$null
  $ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $ProjectRoot $script),[ref]$tokens,[ref]$parseErrors)
  $calls=$ast.FindAll({param($node) $node -is [Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Invoke-XclTailscale'},$true)
  foreach($call in $calls){
    $hasNamedArgument=@($call.CommandElements|Where-Object {$_ -is [Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'ArgumentList'}).Count -gt 0
    if(!$hasNamedArgument){$failures.Add('unnamed-tailscale-array-'+$script)}
    $namedCallSites++
  }
}
if($namedCallSites -ne 6){$failures.Add('tailscale-callsite-count')}
$tailscaleVersion=$null
if(Test-Path -LiteralPath 'C:\Program Files\Tailscale\tailscale.exe'){
  $tailscaleVersion=Invoke-XclTailscale -ArgumentList @('version')
  if(!$tailscaleVersion){$failures.Add('tailscale-installed-binary-version')}
}
$passwordValidation=& (Join-Path $PSScriptRoot 'Password-Validation.ps1') -ProjectRoot $ProjectRoot
$all=[pscustomobject]@{powershell=$PSVersionTable.PSVersion.ToString();nodeRuntime=$nodeRuntime;tailscaleVersion=$tailscaleVersion;minimumVersionRejectionPassed=$tooHighRejected;syntax=$results;dryRuns=$plans;nativeArgumentTests=$argumentResults;nativeFailureRejected=$nativeFailureRejected;namedTailscaleCallSites=$namedCallSites;passwordValidation=$passwordValidation;failures=@($failures)}
$all|ConvertTo-Json -Depth 8
if($failures.Count){exit 1}
