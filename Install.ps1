#Requires -RunAsAdministrator
param([ValidateRange(1024,65535)][int]$HttpsPort=8443)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$OutputEncoding=[Text.UTF8Encoding]::new($false)
$installRoot=Join-Path $env:ProgramData 'XiaochalingRemote'
$ts='C:\Program Files\Tailscale\tailscale.exe'
$psExe="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$createdTasks=New-Object System.Collections.Generic.List[string]
$serveAdded=$false
$installStarted=$false
function Save-Json($Value,$Path){$Value|ConvertTo-Json -Depth 12|Set-Content -LiteralPath $Path -Encoding UTF8}
. (Join-Path $PSScriptRoot 'scripts\Invoke-Tailscale.ps1')
function Download([string]$Uri,[string]$OutFile){Invoke-WebRequest -UseBasicParsing -Uri $Uri -OutFile $OutFile -TimeoutSec 180}
try{
  if(Test-Path -LiteralPath $installRoot){throw "安装目录已存在，未覆盖任何文件。请先查看 $installRoot 的安装状态；需重装时先运行其中的 Rollback.ps1。"}
  if($env:COMPUTERNAME -ine 'xiaoyumi'){throw '当前主机不是 xiaoyumi，已停止安装。'}
  foreach($service in @('Tailscale','sshd','GameViewerService')){Get-Service $service -ErrorAction Stop|Out-Null}
  $uuTask=Get-ScheduledTask -TaskName 'Xiaochaling-UU-Recover' -ErrorAction Stop
  if(!$uuTask){throw '未找到现有 UU 恢复任务，停止安装。'}
  . (Join-Path $PSScriptRoot 'scripts\Get-NodeRuntime.ps1')
  $nodeRuntime=Get-XclNodeRuntime -MinimumMajor 22
  $node=$nodeRuntime.path
  Write-Host ('Node.js 检查通过：'+$nodeRuntime.version)
  $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
  $user=$identity.Name
  $tail=Invoke-XclTailscale -ExecutablePath $ts -ArgumentList @('status','--json')|ConvertFrom-Json
  if($tail.BackendState -ne 'Running' -or $tail.TailscaleIPs -notcontains '198.51.100.20'){throw 'Tailscale 未运行或本机 IP 不匹配，停止安装。'}
  $owner=$tail.User.($tail.Self.UserID.ToString()).LoginName
  if(!$owner){throw '无法确认 Tailscale 所属用户，停止安装。'}
  $dns=$tail.Self.DNSName.TrimEnd('.')
  if(!$dns.EndsWith('.ts.net')){throw '缺少 Tailscale MagicDNS 名称，需要先启用 Tailscale HTTPS。'}
  $origin='https://'+$dns+':'+$HttpsPort
  $serveBeforeRaw=Invoke-XclTailscale -ExecutablePath $ts -ArgumentList @('serve','status','--json')
  $serveBefore=$serveBeforeRaw|ConvertFrom-Json
  if($serveBefore.TCP -and $serveBefore.TCP.PSObject.Properties.Name -contains $HttpsPort.ToString()){throw "Tailscale Serve 端口 $HttpsPort 已被使用，未改动原配置。可用 -HttpsPort 指定其他端口。"}
  foreach($port in @(17401,17402,17403,17404,17405)){
    if(Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue){throw "本地端口 $port 已被使用，停止安装。"}
  }
  foreach($name in @('XCLRemote-Startup','XCLRemote-Open-wechat','XCLRemote-Open-browser','XCLRemote-Open-toolbox','XCLRemote-Open-inbox')){
    if(Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue){throw "计划任务 $name 已存在，未覆盖。"}
  }
  . (Join-Path $PSScriptRoot 'scripts\Read-PanelPassword.ps1')
  $plain=Read-XclPanelPassword
  New-Item -ItemType Directory -Path $installRoot|Out-Null
  $installStarted=$true
  # SYSTEM-executed code must never be writable by ordinary users.
  & icacls.exe $installRoot /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-32-545:(OI)(CI)RX'|Out-Null
  if($LASTEXITCODE -ne 0){throw '无法保护安装目录 ACL。'}
  foreach($dir in @('src','scripts','public','tests')){Copy-Item -LiteralPath (Join-Path $PSScriptRoot $dir) -Destination $installRoot -Recurse}
  foreach($file in @('package.json','Install.ps1','Rollback.ps1','README.md','NOTICE.md','LICENSE.txt')){if(Test-Path -LiteralPath (Join-Path $PSScriptRoot $file)){Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $installRoot}}
  foreach($dir in @('private','logs','vendor','config','source')){New-Item -ItemType Directory -Path (Join-Path $installRoot $dir)|Out-Null}
  $private=Join-Path $installRoot 'private'
  & icacls.exe $private /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F'|Out-Null
  if($LASTEXITCODE -ne 0){throw '无法保护私密配置 ACL。'}
  Export-ScheduledTask -TaskName 'Xiaochaling-UU-Recover'|Set-Content -LiteralPath (Join-Path $private 'before-uu-task.xml') -Encoding UTF8
  $serveBeforeRaw|Set-Content -LiteralPath (Join-Path $private 'before-serve.json') -Encoding UTF8
  Get-Service Tailscale,sshd,GameViewerService|Select-Object Name,Status,StartType|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $private 'before-services.json') -Encoding UTF8
  $ws=New-Object -ComObject WScript.Shell
  $toolboxLink=Join-Path ([Environment]::GetFolderPath('Desktop')) '小茶灵工具箱.lnk'
  if(!(Test-Path -LiteralPath $toolboxLink)){throw '未找到小茶灵工具箱桌面快捷方式。'}
  $toolbox=$ws.CreateShortcut($toolboxLink).TargetPath
  $wechat='C:\Program Files\Tencent\Weixin\Weixin.exe'
  $browser='C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
  foreach($file in @($toolbox,$wechat,$browser)){if(!(Test-Path -LiteralPath $file -PathType Leaf)){throw "软件路径不存在：$file"}}
  $inbox=Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads\Xiaochaling-Taildrop'
  New-Item -ItemType Directory -Path $inbox -Force|Out-Null
  Save-Json @{user=$user;inbox=$inbox;wechat=@{path=$wechat};browser=@{path=$browser};toolbox=@{path=$toolbox}} (Join-Path $installRoot 'config\apps.json')
  $passwordInput=@{password=$plain}|ConvertTo-Json -Compress
  $passwordHash=($passwordInput|& $node (Join-Path $installRoot 'scripts\hash-password.mjs'))|ConvertFrom-Json
  if($LASTEXITCODE -ne 0 -or !$passwordHash.hash){throw '密码哈希生成失败。'}
  $plain=$null;$again=$null;$passwordInput=$null
  $engineUser='xcl-'+[guid]::NewGuid().ToString('N')
  Save-Json @{username='admin';password=$passwordHash;allowedLogins=@($owner);publicOrigin=$origin;port=17401;preview=$false;engineUrl='http://localhost:17402';engineUser=$engineUser} (Join-Path $private 'settings.json')
  Write-Host '下载 OliveTin 官方 Windows 发行版并核对 SHA-256…'
  [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
  $release=Invoke-RestMethod -Uri 'https://api.github.com/repos/OliveTin/OliveTin/releases/tags/3000.21.0' -Headers @{'User-Agent'='XiaochalingRemote-Installer'} -TimeoutSec 30
  $asset=$release.assets|Where-Object name -eq 'OliveTin-windows-amd64.zip'|Select-Object -First 1
  $checksums=$release.assets|Where-Object name -eq 'checksums.txt'|Select-Object -First 1
  if(!$asset -or !$checksums -or $release.prerelease){throw '未找到官方稳定版 Windows ZIP 或 checksums.txt。'}
  $zip=Join-Path $private 'OliveTin-windows-amd64.zip'
  $checksumFile=Join-Path $private 'checksums.txt'
  Download $asset.browser_download_url $zip
  Download $checksums.browser_download_url $checksumFile
  $expected=$null
  foreach($line in Get-Content -LiteralPath $checksumFile){if($line -match '^([a-fA-F0-9]{64})\s+\*?OliveTin-windows-amd64\.zip$'){$expected=$matches[1].ToLower()}}
  $actual=(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
  $pinnedSha='bb9265c974f0c2645a20bc3afbeb9bacf2aab1fb751a3f01ae4c8266e97358f2'
  if(!$expected -or $expected -ne $actual -or $actual -ne $pinnedSha){throw 'OliveTin SHA-256 校验失败，停止安装。'}
  $unpack=Join-Path $private 'unpack'
  Expand-Archive -LiteralPath $zip -DestinationPath $unpack
  $exe=Get-ChildItem -LiteralPath $unpack -Recurse -Filter OliveTin.exe|Select-Object -First 1
  if(!$exe){throw '官方 ZIP 中找不到 OliveTin.exe。'}
  Get-ChildItem -LiteralPath $exe.DirectoryName|Copy-Item -Destination (Join-Path $installRoot 'vendor') -Recurse
  Save-Json @{version=$release.tag_name;url=$asset.browser_download_url;sha256=$actual;installedAt=(Get-Date).ToString('o')} (Join-Path $installRoot 'source\engine-version.json')
  # Retain the matching upstream source and license locally for AGPL access.
  Download $release.zipball_url (Join-Path $installRoot 'source\OliveTin-upstream-source.zip')
  Download 'https://raw.githubusercontent.com/OliveTin/OliveTin/3000.21.0/LICENSE' (Join-Path $installRoot 'source\OliveTin-LICENSE.txt')
  $config=@"
listenAddressSingleHTTPFrontend: localhost:17402
listenAddressRestActions: localhost:17403
listenAddressWebUI: localhost:17404
listenAddressPrometheus: localhost:17405
logLevel: INFO
authRequireGuestsToLogin: true
authHttpHeaderUsername: X-XCL-Engine-User
defaultPermissions:
  view: false
  exec: false
  logs: false
accessControlLists:
  - name: xcl-panel
    matchUsernames:
      - $engineUser
    permissions:
      view: true
      exec: true
      logs: true
    addToEveryAction: true
serviceLogs:
  directory: ../logs/engine-service/
actions:
"@
  foreach($id in @('status','uu-recover','restart','shutdown','cancel-power','open-wechat','open-browser','open-toolbox','taildrop-receive','open-inbox')){
    $execArgs=@($psExe,'-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',(Join-Path $installRoot 'scripts\Invoke-Action.ps1'),'-Action',$id)|ConvertTo-Json -Compress
    $config+="`n  - id: $id`n    title: $id`n    timeout: 35`n    exec: $execArgs`n"
  }
  $config|Set-Content -LiteralPath (Join-Path $private 'config.yaml') -Encoding UTF8
  $syntax=& (Join-Path $installRoot 'vendor\OliveTin.exe') -configdir $private -syntaxcheck 2>&1
  $syntax|Set-Content -LiteralPath (Join-Path $installRoot 'logs\syntax-check.log') -Encoding UTF8
  if($LASTEXITCODE -ne 0){throw 'OliveTin 配置校验失败，详见 logs\syntax-check.log。'}
  $sourceStage=Join-Path $private 'source-stage'
  New-Item -ItemType Directory -Path $sourceStage|Out-Null
  foreach($dir in @('src','scripts','public','tests')){Copy-Item -LiteralPath (Join-Path $installRoot $dir) -Destination $sourceStage -Recurse}
  foreach($file in @('package.json','Install.ps1','Rollback.ps1','README.md','NOTICE.md','LICENSE.txt')){Copy-Item -LiteralPath (Join-Path $installRoot $file) -Destination $sourceStage}
  Copy-Item -LiteralPath (Join-Path $installRoot 'source') -Destination (Join-Path $sourceStage 'upstream') -Recurse
  Compress-Archive -Path (Join-Path $sourceStage '*') -DestinationPath (Join-Path $installRoot 'source\xiaochaling-source.zip')
  $taskSettings=New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([timespan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
  foreach($app in @('wechat','browser','toolbox','inbox')){
    $name='XCLRemote-Open-'+$app
    $action=New-ScheduledTaskAction -Execute $psExe -Argument ('-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "'+(Join-Path $installRoot 'scripts\Open-App.ps1')+'" -App '+$app)
    $principal=New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $name -Action $action -Principal $principal -Settings $taskSettings -Description '小茶灵远程管家：固定白名单软件，在已登录用户桌面启动'|Out-Null
    $createdTasks.Add($name)
  }
  $startup=New-ScheduledTaskAction -Execute $node -Argument ('"'+(Join-Path $installRoot 'src\supervisor.mjs')+'"') -WorkingDirectory $installRoot
  $trigger=New-ScheduledTaskTrigger -AtStartup
  $system=New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
  Register-ScheduledTask -TaskName 'XCLRemote-Startup' -Action $startup -Trigger $trigger -Principal $system -Settings $taskSettings -Description '小茶灵远程管家：开机启动，只监听本机，由 Tailscale Serve 提供 HTTPS'|Out-Null
  $createdTasks.Add('XCLRemote-Startup')
  Save-Json @{root=$installRoot;httpsPort=$HttpsPort;origin=$origin;tasks=@($createdTasks);serveAdded=$false;complete=$false;user=$user} (Join-Path $private 'install-state.json')
  Start-ScheduledTask -TaskName 'XCLRemote-Startup'
  $ready=$false
  for($attempt=0;$attempt -lt 20;$attempt++){
    try{$who=Invoke-RestMethod -Method Post -Uri 'http://localhost:17402/api/WhoAmI' -ContentType application/json -Headers @{'Connect-Protocol-Version'='1';'X-XCL-Engine-User'=$engineUser} -Body '{}';if($who.authenticatedUser -eq $engineUser){$ready=$true;break}}catch{}
    Start-Sleep -Seconds 1
  }
  if(!$ready){throw 'OliveTin 启动或身份认证检查失败，详见 logs\olivetin.log。'}
  # Only the read-only status action is tested. No real recover/restart/shutdown/app actions.
  $smoke=Invoke-RestMethod -Method Post -Uri 'http://localhost:17402/api/StartActionAndWait' -ContentType application/json -Headers @{'Connect-Protocol-Version'='1';'X-XCL-Engine-User'=$engineUser} -Body '{"actionId":"status","arguments":[]}'
  Save-Json $smoke (Join-Path $installRoot 'logs\engine-smoke.json')
  if(!$smoke.logEntry.executionFinished -or $smoke.logEntry.exitCode -ne 0 -or $smoke.logEntry.blocked){throw 'OliveTin 状态动作未成功，停止开放访问。'}
  $healthRequest=[Net.WebRequest]::Create('http://localhost:17401/healthz')
  $healthRequest.Host=([uri]$origin).Authority
  $healthResponse=$healthRequest.GetResponse();$healthResponse.Close()
  $serveOutput=Invoke-XclTailscale -ExecutablePath $ts -ArgumentList @('serve','--bg',"--https=$HttpsPort",'http://localhost:17401')
  $serveAdded=$true
  Save-Json @{root=$installRoot;httpsPort=$HttpsPort;origin=$origin;tasks=@($createdTasks);serveAdded=$true;complete=$true;user=$user} (Join-Path $private 'install-state.json')
  $currentUu=Export-ScheduledTask -TaskName 'Xiaochaling-UU-Recover'
  $previousUu=Get-Content -LiteralPath (Join-Path $private 'before-uu-task.xml') -Raw -Encoding UTF8
  if($currentUu.Trim() -cne $previousUu.Trim()){throw '原有 UU 任务前后不一致，请检查备份。'}
  $report=@{installed=$true;phoneUrl=$origin;username='admin';startupTask=(Get-ScheduledTask 'XCLRemote-Startup').State.ToString();uuTaskUnchanged=$true;engine=$release.tag_name;test='OliveTin WhoAmI + read-only status action; no power actions executed';phoneTested=$false;at=(Get-Date).ToString('o')}
  Save-Json $report (Join-Path $installRoot 'logs\deployment-result.json')
  Write-Host "`n安装成功。手机连接 Tailscale 后访问：$origin" -ForegroundColor Green
  Write-Host "账号：admin；密码：刚才设置的密码。`n开机自启动任务：XCLRemote-Startup。`n请在手机验证登录和 UU。日志：$installRoot\logs"
}catch{
  $failure=$_.Exception.Message
  if($serveAdded){try{Invoke-XclTailscale -ExecutablePath $ts -ArgumentList @('serve',"--https=$HttpsPort",'off')|Out-Null}catch{Write-Warning $_}}
  foreach($name in $createdTasks){try{Stop-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue;Unregister-ScheduledTask -TaskName $name -Confirm:$false -ErrorAction Stop}catch{Write-Warning $_}}
  if($installStarted){
    try{Get-CimInstance Win32_Process|Where-Object{($_.Name -in @('node.exe','OliveTin.exe')) -and $_.CommandLine -and $_.CommandLine.Contains($installRoot)}|ForEach-Object{Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue}}catch{}
    $failure|Set-Content -LiteralPath (Join-Path $installRoot 'install-error.log') -Encoding UTF8
  }
  Write-Error "安装未完成：$failure。原有 UU、SSH 和网络设置未被本脚本修改。"
  exit 1
}
