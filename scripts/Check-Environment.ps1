$ErrorActionPreference='Continue'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$identity=[Security.Principal.WindowsIdentity]::GetCurrent()
$principal=[Security.Principal.WindowsPrincipal]$identity
$result=[ordered]@{computer=$env:COMPUTERNAME;user=$identity.Name;admin=$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator);errors=@()}
foreach($name in @('Tailscale','sshd','GameViewerService')){try{$s=Get-Service $name -ErrorAction Stop;$result[$name]=@{status=$s.Status.ToString();startType=$s.StartType.ToString()}}catch{$result.errors+=($name+': '+$_.Exception.Message)}}
try{$task=Get-ScheduledTask 'Xiaochaling-UU-Recover' -ErrorAction Stop;if(!$task){throw 'Task not returned'};$result.uuTask=@{state=$task.State.ToString();actions=$task.Actions|Select-Object Execute,Arguments}}catch{$result.errors+=('UU task: '+$_.Exception.Message)}
try{$ts=& 'C:\Program Files\Tailscale\tailscale.exe' status --json 2>&1;if($LASTEXITCODE -ne 0){throw ($ts -join ' ')};$status=$ts|ConvertFrom-Json;$result.tailscale=@{state=$status.BackendState;ips=$status.TailscaleIPs;dnsName=$status.Self.DNSName}}catch{$result.errors+=('Tailscale local API: '+$_.Exception.Message)}
$result|ConvertTo-Json -Depth 6
