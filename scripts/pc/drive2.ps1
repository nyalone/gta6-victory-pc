# Drives a car along the minimap route with part-way stick and trigger
# values (the keys file's LX=/RT=/LT= entries; needs a build with analog keys
# file axes): steering in proportion to the bearing of the route ahead, gas
# eased off in turns, brakes before sharp ones, backs out when stuck, and
# takes the game's RESET when it is offered.
# Usage: drive2.ps1 [-Seconds 300] [-Gain 1.6] [-Gas 0.55] [-RingIn 30]
param(
    [double]$Seconds = 300,
    [double]$Gain = 1.6,        # stick per radian of bearing error
    [double]$MaxSteer = 0.8,
    [double]$Gas = 0.55,        # trigger on straights
    [double]$TurnGas = 0.35,    # trigger in turns (error over 30 degrees)
    [double]$RingIn = 30,       # the route is read where it crosses the ring [RingIn, RingIn+50]
    [double]$Tick = 120,        # ms between looks
    [double]$Until = 20,        # quit after this many seconds with no route or blip
    [switch]$Pwm                # a build without keys-file axes: pulse the keys (C/Z/A/D) for part-way values
)
$V = "$env:LOCALAPPDATA\victory"
$keys = "$V\keys.txt"
$log = "$V\drive2.log"
if (-not ('MiniNav2' -as [type])) {
    $src = Get-Content (Join-Path $PSScriptRoot 'nav.ps1') -Raw
    $code = [regex]::Match($src, "(?s)-TypeDefinition @'\r?\n(.*?)\r?\n'@").Groups[1].Value
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition $code
}
if (-not ('ScreenEye' -as [type])) {
    $src = Get-Content (Join-Path $PSScriptRoot 'servo.ps1') -Raw
    $m = [regex]::Matches($src, "(?s)-TypeDefinition @'\r?\n(.*?)\r?\n'@")
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition $m[$m.Count - 1].Groups[1].Value
}
Add-Type -AssemblyName System.Windows.Forms
$scr = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$sx = $scr.Bounds.X; $sy = $scr.Bounds.Y
[MiniNav2]::Cyan = 0; [MiniNav2]::MinR = 14; [MiniNav2]::WaterIsClear = 1
$inv = [Globalization.CultureInfo]::InvariantCulture
function Hold([string]$k) { [IO.File]::WriteAllText($keys, $k) }
function Axes([double]$lx, [double]$rt, [double]$lt) {
    if (-not $Pwm) {
        Hold ('LX={0} RT={1} LT={2}' -f $lx.ToString('0.000', $inv), $rt.ToString('0.000', $inv), $lt.ToString('0.000', $inv))
        return
    }
    # Eight 30 ms slots (the game reads the file every 30 ms): each key is
    # held for its share of them, spread out (Bresenham) so the game's own
    # smoothing sees an average.
    $steerKey = $(if ($lx -lt 0) { 'A' } else { 'D' })
    $acc = @(0.0, 0.0, 0.0)
    for ($i = 0; $i -lt 8; $i++) {
        $on = @()
        $acc[0] += [math]::Abs($lx); if ($acc[0] -ge 1) { $acc[0] -= 1; $on += $steerKey }
        $acc[1] += $rt; if ($acc[1] -ge 1) { $acc[1] -= 1; $on += 'C' }
        $acc[2] += $lt; if ($acc[2] -ge 1) { $acc[2] -= 1; $on += 'Z' }
        Hold ($on -join ' ')
        Start-Sleep -Milliseconds 30
    }
    Hold ''
}
"start $(Get-Date -Format HH:mm:ss)" | Set-Content $log
$t0 = Get-Date; $lastSeen = Get-Date
$prevGrid = $null; $still = 0; $steer = 0.0; $resets = 0; $bigSince = $null
$hist = New-Object 'System.Collections.Generic.List[object]'
try {
    while (((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
        [void][ScreenEye]::Marker($sx, $sy)
        if ([ScreenEye]::Dark -gt 0.93 -or [ScreenEye]::Red -gt 2000) { Hold ''; "fail or fade: stopped"; break }
        [MiniNav2]::Grab($sx, $sy)
        $ax = [MiniNav2]::AX; $ay = [MiniNav2]::AY
        $blip = [MiniNav2]::Blip($ax, $ay)
        $ring = [MiniNav2]::Ring($ax, $ay, $RingIn, $RingIn + 50)
        if ([double]::IsNaN($ring)) { $ring = [MiniNav2]::Ring($ax, $ay, $RingIn + 50, $RingIn + 120) }
        $src = 'route'; $err = $ring
        if ([double]::IsNaN($err)) { $err = $blip[0]; $src = 'mini' }
        if ([double]::IsNaN($err)) {
            $src = 'none'; $err = 0
            if (((Get-Date) - $lastSeen).TotalSeconds -gt $Until) { Hold ''; "no route for $Until s: done"; break }
        } else { $lastSeen = Get-Date }
        if ($src -eq 'mini' -and $blip[1] -lt 18) { Hold ''; "at the blip"; break }
        # Stuck: the minimap does not move.
        $grid = [MiniNav2]::Grid()
        if ($prevGrid) { if ([MiniNav2]::Change($grid, $prevGrid) -lt 0.004) { $still++ } else { $still = 0 } }
        $prevGrid = $grid
        # Also stuck: the error and the blip have not moved for 3 s.
        $hist.Add(@((Get-Date), $err, $blip[0], $blip[1]))
        while ($hist.Count -gt 0 -and ((Get-Date) - $hist[0][0]).TotalSeconds -gt 3) { $hist.RemoveAt(0) }
        if ($hist.Count -ge 3 -and ((Get-Date) - $hist[0][0]).TotalSeconds -gt 2.4) {
            $h0 = $hist[0]
            if ([math]::Abs($err - $h0[1]) -lt 1.0 -and ([double]::IsNaN($blip[0]) -or ([math]::Abs($blip[0] - $h0[2]) -lt 1.5 -and [math]::Abs($blip[1] - $h0[3]) -lt 2))) { $still = 99 }
        }
        $line = "{0,6:N1} {1,-5} err {2,7:N1} blip {3,7:N1}/{4,4:N0} still {5}" -f ((Get-Date) - $t0).TotalSeconds, $src, $err, $blip[0], $blip[1], $still
        if ($still -ge 14) {
            if ([ScreenEye]::ResetPrompt -gt 150 -and [ScreenEye]::MapOpen -lt 300 -and $resets -lt 20) {
                Hold 'Tab'; Start-Sleep -Milliseconds 1500; Hold ''; Start-Sleep -Milliseconds 2500; $resets++
                "$line  reset" | Add-Content $log
            } else {
                # Back out, wheel turned the other way, then on.
                $back = $(if ($err -ge 0) { -0.8 } else { 0.8 })
                if ($Pwm) { Hold ('Z ' + $(if ($back -lt 0) { 'A' } else { 'D' })); Start-Sleep -Milliseconds 1600; Hold '' }
                else { Axes $back 0 0.7; Start-Sleep -Milliseconds 1600; Hold '' }
                "$line  backed off" | Add-Content $log
            }
            $still = 0; $prevGrid = $null; $hist.Clear(); continue
        }
        $e = [math]::Abs($err)
        # Orbiting: a big error that does not shrink (the way on is inside
        # the turning circle): stop, back up on the other lock, go again.
        if ($e -gt 45) { if (-not $bigSince) { $bigSince = Get-Date } } else { $bigSince = $null }
        if ($bigSince -and ((Get-Date) - $bigSince).TotalSeconds -gt 4) {
            $other = $(if ($err -gt 0) { 'A' } else { 'D' })
            Hold 'Z'; Start-Sleep -Milliseconds 700
            Hold "Z $other"; Start-Sleep -Milliseconds 1500
            Hold ''; Start-Sleep -Milliseconds 300
            $bigSince = $null; $prevGrid = $null; $still = 0
            "$line  three-point turn" | Add-Content $log
            continue
        }
        if ($e -gt 100) {
            # The way on is behind: turn hard at low speed.
            $lx = [math]::Sign($err) * 1.0; $rt = 0.3; $lt = 0
        } else {
            $want = [math]::Max(-$MaxSteer, [math]::Min($MaxSteer, $Gain * $err * [math]::PI / 180))
            # Smooth the stick a little (the camera lags the car).
            $steer = 0.6 * $want + 0.4 * $steer
            $lx = $steer
            $rt = $(if ($e -gt 30) { $TurnGas } else { $Gas })
            $lt = 0
        }
        Axes $lx $rt $lt
        "$line  lx {0:N2} rt {1:N2} lt {2:N2}" -f $lx, $rt, $lt | Add-Content $log
        Start-Sleep -Milliseconds ([int]$Tick)
    }
} finally {
    Hold ''
}
"end $(Get-Date -Format HH:mm:ss)" | Add-Content $log
Get-Content $log -Tail 4
