function Get-XclNodeRuntime {
  param([int]$MinimumMajor=22)
  $nodeCommand=Get-Command node.exe -ErrorAction Stop
  $nodePath=$nodeCommand.Source
  # Windows PowerShell 5.1 strips embedded quotes in native -p/-e arguments.
  # --version needs no JavaScript expression or embedded quoting.
  $versionOutput=& $nodePath --version 2>&1
  $versionExit=$LASTEXITCODE
  $versionText=($versionOutput -join "`n").Trim()
  if($versionExit -ne 0){throw "无法读取 Node.js 版本（退出码 $versionExit）：$versionText"}
  if($versionText -notmatch '^v(?<major>\d+)\.(?<minor>\d+)\.(?<patch>\d+)(?:[-+][0-9A-Za-z.-]+)?$'){
    throw "无法识别 Node.js 版本输出：$versionText"
  }
  $major=[int]$Matches.major
  if($major -lt $MinimumMajor){throw "需要 Node.js $MinimumMajor 或以上，当前版本为 $versionText。"}
  [pscustomobject]@{path=$nodePath;version=$versionText;major=$major}
}
