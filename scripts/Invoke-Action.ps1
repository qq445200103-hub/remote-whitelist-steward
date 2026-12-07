param(
  [Parameter(Mandatory=$true)]
  [ValidateSet('status','uu-recover','restart','shutdown','cancel-power','open-wechat','open-browser','open-toolbox','taildrop-receive','open-inbox')][string]$Action,
  [switch]$DryRun
)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$root=Split-Path $PSScriptRoot -Parent
try {
  # DryRun returns the concrete plan before any service, task or power command.
  $plans=@{
    'status'='Read CPU, memory, local disks and GameViewerService';
    'uu-recover'='schtasks.exe /run /tn Xiaochaling-UU-Recover';
    'restart'='shutdown.exe /r /t 120 /c 小茶灵远程管家安排重启';
    'shutdown'='shutdown.exe /s /t 120 /c 小茶灵远程管家安排关机';
    'cancel-power'='shutdown.exe /a';
    'open-wechat'='Run task XCLRemote-Open-wechat in logged-on user session';
    'open-browser'='Run task XCLRemote-Open-browser in logged-on user session';
    'open-toolbox'='Run task XCLRemote-Open-toolbox in logged-on user session';
    'open-inbox'='Run task XCLRemote-Open-inbox in logged-on user session';
    'taildrop-receive'='tailscale.exe file get <fixed inbox>'
  }
  if($DryRun){@{ok=$true;dryRun=$true;action=$Action;plan=$plans[$Action]}|ConvertTo-Json -Compress;exit 0}
  if($Action -eq 'status'){
    $warnings=New-Object System.Collections.Generic.List[string]
    $cpu=$null;$memory=$null;$uu='Unknown';$disks=@()
    try{$cpu=[math]::Round((Get-CimInstance Win32_Processor -ErrorAction Stop | Measure-Object LoadPercentage -Average).Average,1)}catch{$warnings.Add('CPU 未读取：'+$_.Exception.Message)}
    try{$os=Get-CimInstance Win32_OperatingSystem -ErrorAction Stop;$memory=[math]::Round((1-$os.FreePhysicalMemory/$os.TotalVisibleMemorySize)*100,1)}catch{$warnings.Add('内存未读取：'+$_.Exception.Message)}
    try{$uu=(Get-Service GameViewerService -ErrorAction Stop).Status.ToString()}catch{$warnings.Add('UU 服务未读取：'+$_.Exception.Message)}
    try{$disks=@(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction Stop | ForEach-Object{@{name=$_.DeviceID;totalGB=[math]::Round($_.Size/1GB,1);freeGB=[math]::Round($_.FreeSpace/1GB,1);usedPercent=if($_.Size){[math]::Round((1-$_.FreeSpace/$_.Size)*100,1)}else{0}}})}catch{$warnings.Add('磁盘未读取：'+$_.Exception.Message)}
    @{ok=$true;computer=$env:COMPUTERNAME;cpuPercent=$cpu;memoryPercent=$memory;uuService=$uu;disks=$disks;warnings=$warnings.ToArray();at=(Get-Date).ToString('o')}|ConvertTo-Json -Depth 5 -Compress;exit 0
  }
  if($Action -eq 'uu-recover'){
    $task=Get-ScheduledTask -TaskName 'Xiaochaling-UU-Recover' -ErrorAction Stop
    $output=& schtasks.exe /run /tn 'Xiaochaling-UU-Recover' 2>&1
    if($LASTEXITCODE -ne 0){throw ($output -join ' ')}
    @{ok=$true;message='UU 恢复任务已提交。任务提交不等于手机已能连接，请回 UU App 验证。'}|ConvertTo-Json -Compress;exit 0
  }
  if($Action -in @('restart','shutdown','cancel-power')){
    # This invocation contains no /f. WARNING: Windows /t>0 itself implies /f.
    # A native warning is presented in the confirmation UI and deployment docs.
    $powerArgs=switch($Action){'restart'{@('/r','/t','120','/c','小茶灵远程管家安排重启')};'shutdown'{@('/s','/t','120','/c','小茶灵远程管家安排关机')};'cancel-power'{@('/a')}}
    $output=& "$env:SystemRoot\System32\shutdown.exe" @powerArgs 2>&1
    if($LASTEXITCODE -ne 0){throw ($output -join ' ')}
    $message=switch($Action){'restart'{'已安排 120 秒后重启，可点击取消。请先保存电脑上未保存的文件。'};'shutdown'{'已安排 120 秒后关机，可点击取消。请先保存电脑上未保存的文件。'};'cancel-power'{'已取消 Windows 正在等待的重启或关机。'}}
    @{ok=$true;message=$message}|ConvertTo-Json -Compress;exit 0
  }
  if($Action.StartsWith('open-')){
    $apps=Get-Content -LiteralPath (Join-Path $root 'config\apps.json') -Raw -Encoding UTF8|ConvertFrom-Json
    $signedIn=(Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).UserName
    if(!$signedIn -or $signedIn -ine $apps.user){throw '请先在 Windows 登录目标用户，再打开软件。锁屏但已登录时仍可提交启动任务。'}
    $key=$Action.Substring(5)
    $taskName='XCLRemote-Open-'+$key
    Start-ScheduledTask -TaskName $taskName -ErrorAction Stop
    @{ok=$true;message='已向当前 Windows 用户提交软件启动任务，请用 UU 查看电脑桌面确认。'}|ConvertTo-Json -Compress;exit 0
  }
  if($Action -eq 'taildrop-receive'){
    $apps=Get-Content -LiteralPath (Join-Path $root 'config\apps.json') -Raw -Encoding UTF8|ConvertFrom-Json
    $output=& 'C:\Program Files\Tailscale\tailscale.exe' file get $apps.inbox 2>&1
    if($LASTEXITCODE -ne 0){throw ($output -join ' ')}
    @{ok=$true;message=('Taildrop 接收检查完成。接收目录：'+$apps.inbox+"`n"+($output -join "`n")+'。若 Tailscale 已自动保存，请同时查看系统下载文件夹。')}|ConvertTo-Json -Compress;exit 0
  }
} catch {[Console]::Error.WriteLine($_.Exception.Message);exit 1}
