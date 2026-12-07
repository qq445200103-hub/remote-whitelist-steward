#Requires -RunAsAdministrator
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'scripts\Invoke-Tailscale.ps1')
$installRoot=[IO.Path]::GetFullPath((Join-Path $env:ProgramData 'XiaochalingRemote'))
if($installRoot -ne 'C:\ProgramData\XiaochalingRemote'){throw '安装根目录与预期不符，停止回滚。'}
if(!(Test-Path -LiteralPath $installRoot)){Write-Host '未发现安装目录。';exit 0}
$statePath=Join-Path $installRoot 'private\install-state.json'
if(Test-Path -LiteralPath $statePath){
  $state=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8|ConvertFrom-Json
  if($state.root -ne $installRoot){throw '安装记录不匹配。'}
  if($state.serveAdded){
    $ts='C:\Program Files\Tailscale\tailscale.exe'
    $current=Invoke-XclTailscale -ExecutablePath $ts -ArgumentList @('serve','status','--json')|ConvertFrom-Json
    $web=$current.Web.PSObject.Properties|Where-Object Name -eq ([uri]$state.origin).Authority
    if($web){
      $handler=$web.Value.Handlers.'/'
      if($handler.Proxy -ne 'http://localhost:17401'){throw 'Serve 配置已变化，停止回滚以免影响其他服务。'}
      Invoke-XclTailscale -ExecutablePath $ts -ArgumentList @('serve',('--https='+$state.httpsPort),'off')|Out-Null
    }
  }
}
foreach($name in @('XCLRemote-Startup','XCLRemote-Open-wechat','XCLRemote-Open-browser','XCLRemote-Open-toolbox','XCLRemote-Open-inbox')){
  $task=Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue
  if($task){
    if(!($task.Actions.Arguments -join '').Contains($installRoot)){throw "任务 $name 不属于本目录，停止回滚。"}
    Stop-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $name -Confirm:$false
  }
}
Get-CimInstance Win32_Process|Where-Object{($_.Name -in @('node.exe','OliveTin.exe')) -and $_.CommandLine -and $_.CommandLine.Contains($installRoot)}|ForEach-Object{Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue}
$archive=$installRoot+'.rolledback.'+(Get-Date -Format yyyyMMdd-HHmmss)
if([IO.Path]::GetDirectoryName($archive) -ne [IO.Path]::GetDirectoryName($installRoot)){throw '备份路径不安全。'}
Move-Item -LiteralPath $installRoot -Destination $archive
Write-Host "已回滚并保留备份：$archive。未修改原 UU 恢复任务、UU 服务、SSH 或 Tailscale 登录/路由。不会取消用户另行安排的关机任务。"
