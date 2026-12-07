function Invoke-XclTailscale {
  param(
    [Parameter(Mandatory=$true)][string[]]$ArgumentList,
    [string]$ExecutablePath='C:\Program Files\Tailscale\tailscale.exe'
  )
  # Use a named array parameter at every call site. In Windows PowerShell 5.1,
  # ValueFromRemainingArguments can turn a passed array into one joined string.
  # Splat the bound string array directly to the executable, never join it.
  $commandOutput=& $ExecutablePath @ArgumentList 2>&1
  $commandExit=$LASTEXITCODE
  $outputText=($commandOutput -join "`n")
  if($commandExit -ne 0){throw "Tailscale（退出码 $commandExit）：$outputText"}
  return $outputText
}
