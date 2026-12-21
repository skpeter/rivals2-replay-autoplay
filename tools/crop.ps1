param([int]$x,[int]$y,[int]$w,[int]$h,[int]$scale=3)
Add-Type -AssemblyName System.Drawing
$src = [Drawing.Image]::FromFile("$PSScriptRoot\shot.png")
$dst = New-Object Drawing.Bitmap ($w*$scale), ($h*$scale)
$g = [Drawing.Graphics]::FromImage($dst); $g.InterpolationMode = 'NearestNeighbor'
$g.DrawImage($src, (New-Object Drawing.Rectangle 0,0,($w*$scale),($h*$scale)), (New-Object Drawing.Rectangle $x,$y,$w,$h), 'Pixel')
$dst.Save("$PSScriptRoot\crop.png"); $src.Dispose()
