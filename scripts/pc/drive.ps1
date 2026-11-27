# Drives a car along the pink GPS route in pulses, for low frame rates where
# the chase camera (and so the minimap, which turns with it) trails the car
# by seconds: measure the route's angle on the minimap, steer for a time in
# proportion to it, then drive straight until the camera has caught up, and
# measure again. Times are stretched by 30/fps (the title's clock runs by
# its frames). A target behind is turned to by backing up.
# Usage: drive.ps1 [-Seconds 120] [-TurnRate 70] [-Settle 1.2] [-Cyan] [-Nearest]
param(
    [double]$Seconds = 120,
    [double]$TurnRate = 70,     # degrees a second the car turns, at full speed of the title's clock
    [double]$Settle = 1.2,      # seconds (title clock) of straight driving after a turn
    [double]$Straight = 1.5,    # seconds (title clock) of straight driving when on course
    [double]$Dead = 12,
    [switch]$Cyan,
    [switch]$Nearest,
    [int]$Outer = 330
)
$r = "$env:LOCALAPPDATA\victory"
$keys = "$r\keys.txt"
$log = "$r\drive.log"
$src = Get-Content "$PSScriptRoot\autopilot.ps1" -Raw
if (-not ('DriveEye' -as [type])) {
    $code = [regex]::Match($src, "(?s)-TypeDefinition @'\r?\n(.*?)\r?\n'@").Groups[1].Value -replace 'public static class RouteEye\d+', 'public static class DriveEye'
    Add-Type -ReferencedAssemblies System.Drawing, System.Windows.Forms -TypeDefinition $code
}
[DriveEye]::Cyan = $(if ($Cyan) { 1 } else { 0 })
[DriveEye]::Nearest = $(if ($Nearest) { 1 } else { 0 })
Add-Type -AssemblyName System.Windows.Forms
$scr = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$sx = $scr.Bounds.X; $sy = $scr.Bounds.Y
function Hold([string]$k, [double]$s) { [IO.File]::WriteAllText($keys, $k); Start-Sleep -Milliseconds ([int](1000 * $s)) }
function Scale {
    $t = (Get-Process victory -ErrorAction SilentlyContinue | Select-Object -First 1).MainWindowTitle
    if ($t -match '([\d.]+) fps') { [math]::Min(6.0, [math]::Max(1.0, 30.0 / [math]::Max(1.0, [double]$Matches[1]))) } else { 3.0 }
}
$t0 = Get-Date
$last = $null; $same = 0
"start $(Get-Date -Format HH:mm:ss)" | Set-Content $log
try {
    while (((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
        $k = Scale
        $m = [DriveEye]::Measure($sx, $sy, 397, 891, 20, $Outer)
        $a = $m[1]
        if ([double]::IsNaN($a)) {
            "{0,6:n1}s no route; straight" -f ((Get-Date) - $t0).TotalSeconds | Add-Content $log
            Hold 'C' ($Straight * $k); continue
        }
        if ([math]::Abs($a) -le $Dead) {
            "{0,6:n1}s on course {1:n0}; straight" -f ((Get-Date) - $t0).TotalSeconds, $a | Add-Content $log
            Hold 'C' ($Straight * $k); continue
        }
        $side = if ($a -gt 0) { 'D' } else { 'A' }
        $other = if ($a -gt 0) { 'A' } else { 'D' }
        if ([math]::Abs($a) -gt 120) {
            # behind: back up turning the other way (the nose swings to it)
            "{0,6:n1}s behind {1:n0}; back up" -f ((Get-Date) - $t0).TotalSeconds, $a | Add-Content $log
            Hold "Z $other" (1.5 * $k); Hold '' (0.3 * $k)
            continue
        }
        # Stuck: the same angle after a turn (nothing moved). Back up
        # straight, then the other way round, and carry on.
        if ($null -ne $last -and [math]::Abs($a - $last) -lt 2) { $same++ } else { $same = 0 }
        $last = $a
        if ($same -ge 2) {
            "{0,6:n1}s stuck at {1:n0}; back up" -f ((Get-Date) - $t0).TotalSeconds, $a | Add-Content $log
            Hold 'Z' (1.5 * $k); Hold "Z $other" (1.5 * $k); Hold '' (0.3 * $k)
            $same = 0; $last = $null
            continue
        }
        $turn = [math]::Min(2.5, [math]::Abs($a) / $TurnRate)
        "{0,6:n1}s angle {1:n0}; steer {2} {3:n2}s x{4:n1}" -f ((Get-Date) - $t0).TotalSeconds, $a, $side, $turn, $k | Add-Content $log
        Hold "C $side" ($turn * $k)
        Hold 'C' ($Settle * $k)
    }
} finally {
    [IO.File]::WriteAllText($keys, '')
}
"drove $([int]((Get-Date) - $t0).TotalSeconds) s"
