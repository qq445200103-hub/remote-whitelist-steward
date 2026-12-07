param([Parameter(Mandatory=$true)][ValidateSet('wechat','browser','toolbox','inbox')][string]$App)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
try{
  $settings=Get-Content -LiteralPath (Join-Path $root 'config\apps.json') -Raw -Encoding UTF8|ConvertFrom-Json
  if($App -eq 'inbox'){Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ArgumentList ('"'+$settings.inbox+'"');exit 0}
  $item=$settings.$App
  if(!$item -or !(Test-Path -LiteralPath $item.path -PathType Leaf)){throw '软件路径不存在，请检查本地白名单配置。'}
  if($App -eq 'toolbox'){
    # The path comes only from the protected, install-time whitelist, never HTTP.
    Start-Process -FilePath $item.path -WorkingDirectory (Split-Path $item.path -Parent) -WindowStyle Hidden
  }else{Start-Process -FilePath $item.path -WorkingDirectory (Split-Path $item.path -Parent)}
}catch{Write-Error $_;exit 1}
