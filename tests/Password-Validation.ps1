param([string]$ProjectRoot=(Split-Path $PSScriptRoot -Parent))
$ErrorActionPreference='Stop'
$OutputEncoding=[Text.UTF8Encoding]::new($false)
. (Join-Path $ProjectRoot 'scripts\Read-PanelPassword.ps1')
. (Join-Path $ProjectRoot 'scripts\Get-NodeRuntime.ps1')
$runtime=Get-XclNodeRuntime
$cases=@('0','0007','123456','0123456789')
$results=foreach($candidate in $cases){
  if(Get-XclPasswordValidationMessage -Password $candidate -Confirmation $candidate){throw 'Short numeric password was rejected'}
  $inputJson=@{password=$candidate}|ConvertTo-Json -Compress
  $stored=($inputJson|& $runtime.path (Join-Path $ProjectRoot 'scripts\hash-password.mjs'))|ConvertFrom-Json
  if($LASTEXITCODE -ne 0 -or !$stored.hash){throw 'Hash helper rejected short password'}
  $probeInput=@{candidate=$candidate;stored=$stored}|ConvertTo-Json -Compress
  $check=($probeInput|& $runtime.path (Join-Path $PSScriptRoot 'password-probe.mjs'))|ConvertFrom-Json
  if($LASTEXITCODE -ne 0 -or !$check.matched -or !$check.differentRejected){throw 'Password failed native stdin roundtrip'}
  [pscustomobject]@{length=$candidate.Length;leadingZero=$candidate.StartsWith('0');passed=$true}
}
if(!(Get-XclPasswordValidationMessage -Password '' -Confirmation '')){throw 'Empty password must be rejected'}
if(!(Get-XclPasswordValidationMessage -Password '1' -Confirmation '2')){throw 'Mismatched confirmation must be rejected'}
# Simulate the actual secure prompt loop; no actual user password is read.
$script:replies=New-Object 'System.Collections.Generic.Queue[string]'
function Read-Host {
  param([string]$Prompt,[switch]$AsSecureString)
  if(!$AsSecureString -or !$script:replies.Count){throw 'Unexpected prompt'}
  $value=$script:replies.Dequeue()
  if($value.Length -eq 0){return (New-Object Security.SecureString)}
  return (ConvertTo-SecureString -String $value -AsPlainText -Force)
}
foreach($reply in @('1','2','0007','0007')){$script:replies.Enqueue($reply)}
$read=Read-XclPanelPassword 6>$null
if($read -cne '0007' -or $script:replies.Count){throw 'Mismatch retry did not preserve leading zeroes'}
foreach($reply in @('','','0','0')){$script:replies.Enqueue($reply)}
$read=Read-XclPanelPassword 6>$null
if($read -cne '0' -or $script:replies.Count){throw 'Empty password retry failed'}
[pscustomobject]@{numericRoundtrips=$results;emptyRejected=$true;mismatchRetryPassed=$true;emptyRetryPassed=$true}
