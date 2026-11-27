param([string]$Out = "$env:LOCALAPPDATA\victory\mini.png")
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$s = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$b = $s.Bounds
# minimap region of the game picture on monitor 2 (full resolution)
$r = New-Object System.Drawing.Rectangle ($b.X + 100), ($b.Y + 650), 600, 340
$bmp = New-Object System.Drawing.Bitmap $r.Width, $r.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($r.X, $r.Y, 0, 0, $bmp.Size)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
$Out
