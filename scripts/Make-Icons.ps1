$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$root=Split-Path $PSScriptRoot -Parent
foreach($size in @(192,512)){
  $bitmap=New-Object Drawing.Bitmap($size,$size)
  $graphics=[Drawing.Graphics]::FromImage($bitmap)
  $graphics.SmoothingMode=[Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $graphics.ScaleTransform($size/192.0,$size/192.0)
  $graphics.Clear([Drawing.ColorTranslator]::FromHtml('#275744'))
  $stem=New-Object Drawing.Pen([Drawing.ColorTranslator]::FromHtml('#dbe7bf'),9)
  $stem.StartCap=[Drawing.Drawing2D.LineCap]::Round;$stem.EndCap=$stem.StartCap
  $graphics.DrawLine($stem,96,142,96,91)
  $leaf1=New-Object Drawing.Drawing2D.GraphicsPath
  $leaf1.AddBezier(96,104,51,106,41,75,46,51);$leaf1.AddBezier(46,51,79,49,104,70,96,104)
  $leaf2=New-Object Drawing.Drawing2D.GraphicsPath
  $leaf2.AddBezier(98,92,96,53,122,34,150,38);$leaf2.AddBezier(150,38,154,67,134,93,98,92)
  $brush1=New-Object Drawing.SolidBrush([Drawing.ColorTranslator]::FromHtml('#dbe7bf'))
  $brush2=New-Object Drawing.SolidBrush([Drawing.ColorTranslator]::FromHtml('#9cbe83'))
  $graphics.FillPath($brush1,$leaf1);$graphics.FillPath($brush2,$leaf2)
  $graphics.DrawLine($stem,65,145,129,145)
  $bitmap.Save((Join-Path $root "public\icon-$size.png"),[Drawing.Imaging.ImageFormat]::Png)
  $graphics.Dispose();$bitmap.Dispose();$stem.Dispose();$brush1.Dispose();$brush2.Dispose();$leaf1.Dispose();$leaf2.Dispose()
}
