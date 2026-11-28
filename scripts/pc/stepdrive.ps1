# Stop-and-go car driver for low frame rates: each step snaps the camera
# behind the car (right stick click), so up on the minimap is where the car
# points; reads the route (or blip) bearing; then drives a short burst with
# the stick part-way toward it (keys-file axes); reverses out when the
# minimap has not moved for a few steps.
# Usage: stepdrive.ps1 [-Steps 80] [-Burst 1.2] [-Gas 0.45] [-RingIn 22]
param([int]$Steps = 80, [double]$Burst = 1.2, [double]$Gas = 0.45, [double]$RingIn = 22,
      [double]$FullAt = 50, [double]$Near = 22)
$V = "$env:LOCALAPPDATA\victory"
$keys = "$V\keys.txt"
$log = "$V\stepdrive.log"
if (-not ('MiniNav2' -as [type])) {
    $src = Get-Content (Join-Path $PSScriptRoot 'nav.ps1') -Raw
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition ([regex]::Match($src, "(?s)-TypeDefinition @'\r?\n(.*?)\r?\n'@").Groups[1].Value)
}
if (-not ('ScreenEye' -as [type])) {
    $src = Get-Content (Join-Path $PSScriptRoot 'servo.ps1') -Raw
    $m = [regex]::Matches($src, "(?s)-TypeDefinition @'
?
(.*?)
?
'@")
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition $m[$m.Count - 1].Groups[1].Value
}
Add-Type -AssemblyName System.Windows.Forms
$scr = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$sx = $scr.Bounds.X; $sy = $scr.Bounds.Y
[MiniNav2]::Cyan = 0; [MiniNav2]::MinR = 14
$inv = [Globalization.CultureInfo]::InvariantCulture
function Hold([string]$k) { [IO.File]::WriteAllText($keys, $k) }
function F([double]$v) { $v.ToString('0.00', $inv) }
"start $(Get-Date -Format HH:mm:ss)" | Set-Content $log
$prev = $null; $still = 0
try {
    for ($s = 1; $s -le $Steps; $s++) {
        Hold 'H'; Start-Sleep -Milliseconds 120; Hold ''; Start-Sleep -Milliseconds 450
        [MiniNav2]::Grab($sx, $sy)
        $ax = [MiniNav2]::AX; $ay = [MiniNav2]::AY
        $b = [MiniNav2]::Blip($ax, $ay)
        $ring = [MiniNav2]::Ring($ax, $ay, $RingIn, $RingIn + 45)
        if ([double]::IsNaN($ring)) { $ring = [MiniNav2]::Ring($ax, $ay, $RingIn + 45, $RingIn + 110) }
        $err = $(if (-not [double]::IsNaN($ring)) { $ring } else { $b[0] })
        $src = $(if (-not [double]::IsNaN($ring)) { 'route' } else { 'blip' })
        if (-not [double]::IsNaN($b[0]) -and $b[1] -lt $Near) { "at the blip"; break }
        if ([double]::IsNaN($err)) { $err = 0; $src = 'none' }
        $grid = [MiniNav2]::Grid()
        if ($prev) { if ([MiniNav2]::Change($grid, $prev) -lt 0.006) { $still++ } else { $still = 0 } }
        $prev = $grid
        if ($still -ge 2) {
            # The game offers RESET (put back on the road) while the stuck
            # car is pushed: take it.
            Hold 'RT=0.7'; Start-Sleep -Milliseconds 1200
            [void][ScreenEye]::Marker($sx, $sy)
            if ([ScreenEye]::ResetPrompt -gt 150) {
                Hold ''; Start-Sleep -Milliseconds 200; Hold 'Tab'; Start-Sleep -Milliseconds 1500; Hold ''; Start-Sleep -Milliseconds 2500
                "{0,3} {1,-5} err {2,7:N1} still: reset" -f $s, $src, $err | Add-Content $log
                $still = 0; $prev = $null; continue
            }
            # Back out with the wheel the other way, then try again.
            $lx = $(if ($err -ge 0) { -0.9 } else { 0.9 })
            Hold ("LT=0.6 LX=" + (F $lx)); Start-Sleep -Milliseconds 1600; Hold ''; Start-Sleep -Milliseconds 300
            "{0,3} {1,-5} err {2,7:N1} still: backed out" -f $s, $src, $err | Add-Content $log
            $still = 0; $prev = $null; continue
        }
        $e = [math]::Abs($err)
        if ($e -gt 110) {
            # Behind: back up turning so the nose swings toward it.
            $lx = $(if ($err -gt 0) { -1.0 } else { 1.0 })
            Hold ("LT=0.6 LX=" + (F $lx)); Start-Sleep -Milliseconds ([int]($Burst * 1000))
            $what = 'reverse-turn'
        } else {
            $lx = [math]::Max(-1.0, [math]::Min(1.0, [double]$err / $FullAt))
            $g = $(if ($e -gt 40) { $Gas * 0.8 } elseif ($e -lt 12) { $Gas * 1.25 } else { $Gas })
            $len = $(if ($e -lt 12) { $Burst * 1.8 } else { $Burst })
            Hold ("RT=" + (F $g) + " LX=" + (F $lx)); Start-Sleep -Milliseconds ([int]($len * 1000))
            $what = "lx $(F $lx) rt $(F $g)"
        }
        Hold ''; Start-Sleep -Milliseconds 150
        "{0,3} {1,-5} err {2,7:N1} blip {3,7:N1}/{4,4:N0} {5}" -f $s, $src, $err, $b[0], $b[1], $what | Add-Content $log
    }
} finally { Hold '' }
"end $(Get-Date -Format HH:mm:ss)" | Add-Content $log
Get-Content $log -Tail 3
