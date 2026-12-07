function Get-XclPasswordValidationMessage {
  param([AllowNull()][AllowEmptyString()][string]$Password,[AllowNull()][AllowEmptyString()][string]$Confirmation)
  if($Password.Length -lt 1){return '密码不能为空，请重新输入。'}
  if($Password.Length -gt 256){return '密码最多 256 个字符，请重新输入。'}
  if($Password -cne $Confirmation){return '两次密码不一致，请重新输入。'}
  return $null
}
function Read-XclPanelPassword {
  while($true){
    Write-Host '设置手机控制面板密码（可用任意位数的数字，不可留空；只保存哈希）：'
    $secure=Read-Host -AsSecureString
    $secureAgain=Read-Host '再次输入密码' -AsSecureString
    $bstr=[IntPtr]::Zero;$bstrAgain=[IntPtr]::Zero
    $plain=$null;$again=$null
    try{
      $bstr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
      $bstrAgain=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureAgain)
      $plain=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
      $again=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstrAgain)
      $message=Get-XclPasswordValidationMessage -Password $plain -Confirmation $again
      if(!$message){return $plain}
      Write-Host $message -ForegroundColor Yellow
    }finally{
      if($bstr -ne [IntPtr]::Zero){[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)}
      if($bstrAgain -ne [IntPtr]::Zero){[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstrAgain)}
      if($secure){$secure.Dispose()};if($secureAgain){$secureAgain.Dispose()}
      $plain=$null;$again=$null
    }
  }
}
