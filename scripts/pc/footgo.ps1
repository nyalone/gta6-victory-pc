# On-foot homing with the camera: turns the camera (right stick, part-way
# keys-file axes) until the target is straight ahead, then walks forward.
# Target: the objective marker in the picture when it is seen, else the
# minimap blip. The minimap turns with the camera, so a blip straight up is
# straight ahead. -Cyan: cyan (a place to enter, a friend) instead of pink.
# -PressKey: tap it every few steps (Y to enter). Stops when the objective
# text at the bottom goes away (-StopOnText), or near the blip (-Near).
# Usage: footgo.ps1 [-Cyan] [-Seconds 60] [-Near 0] [-PressKey Y] [-StopOnText]
param([switch]$Cyan, [double]$Seconds = 60, [double]$Near = 0, [string]$PressKey = '',
      [switch]$StopOnText, [double]$ScanAt = 0, [double]$OffE = 0, [double]$OffN = 0, [switch]$NoScreen, [double]$Turn = 0.55, [double]$Walk = 0.8, [double]$MinR = 3, [switch]$Run)
$V = "$env:LOCALAPPDATA\victory"
$keys = "$V\keys.txt"
$log = "$V\footgo.log"
$pattern = "(?s)-TypeDefinition @'\r?\n(.*?)\r?\n'@"
if (-not ('MiniNav2' -as [type])) {
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition ([regex]::Match((Get-Content (Join-Path $PSScriptRoot 'nav.ps1') -Raw), $pattern).Groups[1].Value)
}
if (-not ('ScreenEye' -as [type])) {
    $m = [regex]::Matches((Get-Content (Join-Path $PSScriptRoot 'servo.ps1') -Raw), $pattern)
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition $m[$m.Count - 1].Groups[1].Value
}
if ($StopOnText -and -not ('TextBand' -as [type])) {
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition ([regex]::Match((Get-Content (Join-Path $PSScriptRoot 'probe.ps1') -Raw), $pattern).Groups[1].Value)
}
if (($OffE -ne 0 -or $OffN -ne 0) -and -not ('HudEye' -as [type])) {
    $code = [regex]::Match((Get-Content (Join-Path $PSScriptRoot 'autopilot.ps1') -Raw), $pattern).Groups[1].Value -replace 'public static class RouteEye\d+', 'public static class HudEye'
    Add-Type -ReferencedAssemblies System.Drawing, System.Windows.Forms -TypeDefinition $code
}
Add-Type -AssemblyName System.Windows.Forms
$scr = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$sx = $scr.Bounds.X; $sy = $scr.Bounds.Y
[MiniNav2]::Cyan = $(if ($Cyan) { 1 } else { 0 }); [MiniNav2]::MinR = $MinR
[ScreenEye]::CyanMarker = $(if ($Cyan) { 1 } else { 0 })
$inv = [Globalization.CultureInfo]::InvariantCulture
function F([double]$v) { $v.ToString('0.00', $inv) }
function Hold([string]$k) { [IO.File]::WriteAllText($keys, $k) }
$base = $(if ($StopOnText) { [TextBand]::Count($sx, $sy) } else { 0 })
"start $(Get-Date -Format HH:mm:ss) text $base" | Set-Content $log
$t0 = Get-Date; $tick = 0; $lastN = $null
try {
    while (((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
        $tick++
        $m = [ScreenEye]::Marker($sx, $sy)
        [MiniNav2]::Grab($sx, $sy)
        $b = [MiniNav2]::Blip([MiniNav2]::AX, [MiniNav2]::AY)
        if (-not [double]::IsNaN($b[0]) -and ($OffE -ne 0 -or $OffN -ne 0)) {
            # A point offset from the blip by compass (minimap pixels).
            $n = [HudEye]::North($sx, $sy, 397, 891, 113, 664, 683, 970, 18)
            if (-not [double]::IsNaN($n)) { $lastN = $n }
            if ($null -ne $lastN) {
                $tx = [MiniNav2]::BX - [MiniNav2]::AX; $ty = [MiniNav2]::BY - [MiniNav2]::AY
                $na = $lastN * [math]::PI / 180; $ea = ($lastN + 90) * [math]::PI / 180
                $tx += $OffN * [math]::Sin($na) + $OffE * [math]::Sin($ea)
                $ty += - $OffN * [math]::Cos($na) - $OffE * [math]::Cos($ea)
                $b = @(([math]::Atan2($tx, -$ty) * 180 / [math]::PI), [math]::Sqrt($tx * $tx + $ty * $ty))
            }
        }
        if (-not $NoScreen -and $m[2] -ge 3) { $err = ($m[0] - 960) / 960 * 35; $src = 'screen' }
        elseif (-not [double]::IsNaN($b[0])) { $err = $b[0]; $src = 'mini' }
        else { $err = $null; $src = 'none' }
        if ($Near -gt 0 -and $src -eq 'mini' -and $b[1] -lt $Near) { Hold ''; "near ($([int]$b[1]))"; break }
        if ($StopOnText -and [TextBand]::Count($sx, $sy) -lt $base * 0.3) { Hold ''; "text gone"; break }
        $press = $(if ($PressKey -and $tick % 3 -eq 0) { " $PressKey" } else { '' })
        $sprint = $(if ($Run) { ' Enter' } else { '' })
        if ($src -eq 'mini' -and $b[1] -lt $ScanAt) {
            # Close, but the marker is not in the picture (above or behind):
            # turn the camera round until it is.
            Hold ("RX=0.6 RY=0.25" + $press); $what = 'scan'
        } elseif ($null -eq $err) {
            Hold "LY=0.3$press"   # a small push shows the hidden minimap
            $what = 'look'
        } elseif ([math]::Abs($err) -gt 25) {
            $rx = [math]::Sign($err) * [math]::Max(0.5, [math]::Min(1.0, $Turn * [math]::Abs($err) / 60.0))
            Hold ("RX=" + (F $rx) + " LY=0.15" + $press)
            $what = "turn rx $(F $rx)"
        } else {
            $rx = $err / 60.0 * 0.35
            Hold ("LY=" + (F $Walk) + " RX=" + (F $rx) + $sprint + $press)
            $what = "walk rx $(F $rx)"
        }
        "{0,5:N1} {1,-6} err {2,7:N1} blip {3,6:N0} {4}" -f ((Get-Date) - $t0).TotalSeconds, $src, $(if ($null -eq $err) { 0 } else { $err }), $b[1], $what | Add-Content $log
        Start-Sleep -Milliseconds 220
    }
} finally { Hold '' }
"end $(Get-Date -Format HH:mm:ss)" | Add-Content $log
Get-Content $log -Tail 2
