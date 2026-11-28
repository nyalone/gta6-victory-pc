# Drives a boat (or car) at the pink objective marker the game draws in the
# picture: steers so the marker sits in the middle of the screen. The camera
# trails behind the vehicle, so each correction is a short steer pulse
# followed by a settle time; the size of the pulse follows the error. When
# the marker is off screen the minimap blip gives the side to turn to (the
# minimap turns with the camera: up is where the camera looks). Land seen on
# the minimap straight ahead makes it turn to the clearer side.
# Keys go through the keys file (no focus needed).
# Usage: servo.ps1 [-Seconds 90] [-Fov 70] [-Throttle C] [-Brake Z] [-Left A] [-Right D] [-Until <s of no marker>]
param(
    [double]$Seconds = 90,
    [double]$Fov = 70,          # the camera's horizontal field of view, degrees
    [string]$Throttle = 'C',
    [string]$Brake = 'Z',
    [string]$Left = 'A',
    [string]$Right = 'D',
    [double]$Dead = 4,          # degrees of error left alone
    [double]$PulseMs = 9,       # steer milliseconds per degree of error
    [double]$MaxPulse = 600,
    [double]$Settle = 350,      # ms after a pulse before looking again
    [double]$Until = 12,        # quit after this many seconds with no marker or blip
    [switch]$NoLand,            # no land check (cars)
    [switch]$Foot,              # on foot: walk the W/A/S/D way nearest the blip (camera-relative)
    [switch]$Cyan,              # go for the cyan dot (a friend) instead of the pink one
    [switch]$Run,               # on foot: hold sprint (X... set -RunKey)
    [string]$RunKey = 'Enter',
    [double]$Near = 0,          # stop when the blip is this close on the minimap (0 = never)
    [double]$MinR = 14,         # blips nearer the arrow than this are left out (a friend's dot)
    [string]$PressKey = '',     # on foot: also tap this key every few looks (e.g. Y to enter)
    [switch]$NoRoute,           # ignore the route line: the blip only
    [switch]$ScreenFirst,       # steer by the marker in the picture when it is seen
    [switch]$Recenter,          # tap the camera-recenter button before each look
    [string]$RecenterKey = 'H',
    [switch]$Slow,              # a car: keep the speed down (gas pulses, brake before sharp turns)
    [switch]$Reset,             # stuck in a car: use the game's reset (hold View) first
    [string]$ResetKey = 'Tab',
    [double]$RingIn = 45        # the route is read where it crosses the ring [RingIn, RingIn+50] round the arrow
)
$V = "$env:LOCALAPPDATA\victory"
$keys = "$V\keys.txt"
$log = "$V\servo.log"
if (-not ('MiniNav2' -as [type])) {
    $src = Get-Content (Join-Path $PSScriptRoot 'nav.ps1') -Raw
    $code = [regex]::Match($src, "(?s)-TypeDefinition @'\r?\n(.*?)\r?\n'@").Groups[1].Value
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition $code
}
if (-not ('ScreenEye' -as [type])) {
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public static class ScreenEye {
    const int W = 1920, H = 1080;
    static Bitmap bmp = new Bitmap(W, H, PixelFormat.Format32bppArgb);
    static int[] px = new int[W * H];
    public static int CyanMarker = 0;
    static bool Pink(int c) {
        int R = (c >> 16) & 255, G = (c >> 8) & 255, B = c & 255;
        if (CyanMarker == 1) return G > 170 && B > 140 && R < 120 && G - R > 80;
        return R > 190 && R - G > 90 && B > 90 && B < R && B - G > 20;
    }
    // Parts of the picture that are not the world: the numbers panel, the
    // minimap and hint boxes, subtitles, and the edges.
    static bool Hud(int x, int y) {
        if (x < 580 && y < 350) return true;
        if (x < 700 && y > 540) return true;
        if (y > 880 || y < 60) return true;
        if (x < 40 || x > 1880) return true;
        return false;
    }
    public static double Dark, Red, ResetPrompt, MapOpen;
    // The marker: x, y of its pixels' middle and how many there are, or n = 0.
    public static double[] Marker(int sx, int sy) {
        using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(sx, sy, 0, 0, new Size(W, H));
        var d = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        Marshal.Copy(d.Scan0, px, 0, px.Length);
        bmp.UnlockBits(d);
        // Coarse pass: pink cells of 2x2; then the biggest cluster by column bands.
        var xs = new System.Collections.Generic.List<int>();
        var ys = new System.Collections.Generic.List<int>();
        for (int y = 60; y < 880; y += 2)
            for (int x = 40; x < 1880; x += 2) {
                if (Hud(x, y)) continue;
                if (Pink(px[y * W + x])) { xs.Add(x); ys.Add(y); }
            }
        // The fail screen: mostly dark, or the red FAILED title in the middle.
        double dark = 0, all = 0, red = 0;
        for (int y = 0; y < H; y += 8)
            for (int x = 0; x < W; x += 8) {
                int c = px[y * W + x];
                int R = (c >> 16) & 255, G = (c >> 8) & 255, B = c & 255;
                all++;
                if (R + G + B < 45) dark++;
                if (y > 300 && y < 620 && x > 450 && x < 1480 && R > 180 && G < 90 && B < 100) red++;
            }
        Dark = dark / all; Red = red;
        // The RESET prompt (bottom right) and the pause map's button list.
        int rw = 0, mw = 0;
        for (int y = 900; y < 990; y += 2)
            for (int x = 1590; x < 1820; x += 2) { int c = px[y * W + x]; if (((c >> 16) & 255) > 200 && ((c >> 8) & 255) > 200 && (c & 255) > 200) rw++; }
        for (int y = 540; y < 700; y += 2)
            for (int x = 1500; x < 1820; x += 2) { int c = px[y * W + x]; if (((c >> 16) & 255) > 200 && ((c >> 8) & 255) > 200 && (c & 255) > 200) mw++; }
        ResetPrompt = rw; MapOpen = mw;
        if (xs.Count < 2) return new double[] { 0, 0, 0 };
        // The densest 120-pixel-wide band holds the marker (text and stray
        // pink are elsewhere).
        int bestN = 0; double bx = 0, by = 0;
        for (int i = 0; i < xs.Count; i += Math.Max(1, xs.Count / 50)) {
            int n = 0; double sxs = 0, sys = 0;
            for (int j = 0; j < xs.Count; j++)
                if (Math.Abs(xs[j] - xs[i]) < 60 && Math.Abs(ys[j] - ys[i]) < 90) { n++; sxs += xs[j]; sys += ys[j]; }
            if (n > bestN) { bestN = n; bx = sxs / n; by = sys / n; }
        }
        return new double[] { bx, by, bestN };
    }
}
'@
}
Add-Type -AssemblyName System.Windows.Forms
$scr = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$sx = $scr.Bounds.X; $sy = $scr.Bounds.Y
[MiniNav2]::Cyan = $(if ($Cyan) { 1 } else { 0 })
[MiniNav2]::MinR = $MinR
[ScreenEye]::CyanMarker = $(if ($Cyan) { 1 } else { 0 })
[MiniNav2]::WaterIsClear = 1
function Hold([string]$k) { [IO.File]::WriteAllText($keys, $k) }
"start $(Get-Date -Format HH:mm:ss)" | Set-Content $log
$t0 = Get-Date
$lastSeen = Get-Date
$prevGrid = $null; $still = 0
$resets = 0; $slowBrake = 0; $tick = 0
$hist = New-Object 'System.Collections.Generic.List[object]'
try {
    while (((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
        if ($Recenter) {
            # Snap the camera behind the vehicle (right stick click), so up
            # on the minimap is where the vehicle points.
            $held = [IO.File]::ReadAllText($keys)
            Hold (@($held, $RecenterKey) | Where-Object { $_ }) -join ' '; Start-Sleep -Milliseconds 110
            Hold $held; Start-Sleep -Milliseconds 140
        }
        $m = [ScreenEye]::Marker($sx, $sy)
        if ([ScreenEye]::Dark -gt 0.93 -or [ScreenEye]::Red -gt 2000) {
            Hold ''
            "{0,5:N1} screen dark {1:N2} red {2}: stopped" -f ((Get-Date) - $t0).TotalSeconds, [ScreenEye]::Dark, [ScreenEye]::Red | Add-Content $log
            "fail or fade: stopped"; break
        }
        [MiniNav2]::Grab($sx, $sy)
        $ax = [MiniNav2]::AX; $ay = [MiniNav2]::AY
        $blip = [MiniNav2]::Blip($ax, $ay)
        # The minimap's bearing is from the vehicle itself (the camera sits
        # behind it, so near the target the screen shows too small an angle);
        # the screen marker only when the minimap has no blip.
        $src = ''; $dist = 400
        # A drawn route: follow where it crosses a ring round the arrow.
        $ring = $(if ($NoRoute) { [double]::NaN } else { [MiniNav2]::Ring($ax, $ay, $RingIn, $RingIn + 50) })
        if (-not $NoRoute -and [double]::IsNaN($ring)) { $ring = [MiniNav2]::Ring($ax, $ay, $RingIn + 50, $RingIn + 110) }
        if (-not $NoRoute -and [double]::IsNaN($ring)) { $ring = [MiniNav2]::Ring($ax, $ay, $RingIn + 110, $RingIn + 200) }
        if ($ScreenFirst -and $m[2] -ge 3) {
            $err = ($m[0] - 960) / 960 * ($Fov / 2); $src = 'screen'
            $lastSeen = Get-Date
        } elseif (-not [double]::IsNaN($ring)) {
            $err = $ring; $src = 'route'
            $lastSeen = Get-Date
        } elseif (-not [double]::IsNaN($blip[0])) {
            $err = $blip[0]; $dist = $blip[1]; $src = 'mini'
            $lastSeen = Get-Date
        } elseif ($m[2] -ge 2) {
            $err = ($m[0] - 960) / 960 * ($Fov / 2); $src = 'screen'
            $lastSeen = Get-Date
        } else {
            $err = 0; $src = 'none'
            if (((Get-Date) - $lastSeen).TotalSeconds -gt $Until) { "no marker for $Until s: done"; break }
        }
        if ($Near -gt 0 -and $src -eq 'mini' -and $dist -lt $Near) { "near the blip ($([int]$dist))"; break }
        if ($Foot) {
            # Eight ways round the camera: W ahead, D right, S back, A left.
            $ways = @('W', 'W D', 'D', 'S D', 'S', 'S A', 'A', 'W A')
            # (The minimap hides while standing still: a small push shows it.)
            $k = $(if ($src -eq 'none') { 'LY=0.25' } else { $ways[[int][math]::Floor((($err + 360 + 22.5) % 360) / 45)] })
            "{0,5:N1} {1,-6} err {2,6:N1} dist {3,5:N0} keys {4}" -f ((Get-Date) - $t0).TotalSeconds, $src, $err, $dist, $k | Add-Content $log
            $tick++
            $extra = $(if ($PressKey -and $tick % 4 -eq 0) { $PressKey } else { $null })
            Hold (@($k, $(if ($Run -and $k) { $RunKey }), $extra) | Where-Object { $_ }) -join ' '
            Start-Sleep -Milliseconds 300
            continue
        }
        # Land: rays every 15 degrees across +-90; take the clear direction
        # nearest the target (need ~2 s of clear water, less near the target).
        $ahead = [MiniNav2]::Clear($ax, $ay, 0, 100)
        $why = ''
        if (-not $NoLand) {
            $need = [math]::Max(30, [math]::Min(70, $dist * 0.8))
            $want = [math]::Max(-90, [math]::Min(90, $err))
            $best = $null; $bestCost = 1e9; $most = 0; $mostA = 0
            for ($a = -90; $a -le 90; $a += 15) {
                $c = [MiniNav2]::Clear($ax, $ay, $a, 100)
                if ($c -gt $most) { $most = $c; $mostA = $a }
                $cost = [math]::Abs($a - $want) + $(if ($c -lt $need) { 1000 - $c } else { 0 })
                if ($cost -lt $bestCost) { $bestCost = $cost; $best = $a }
            }
            if ($bestCost -ge 900) { $best = $mostA }   # nothing clear enough: the most open way
            $raysClear = [MiniNav2]::Clear($ax, $ay, $want, 100) -ge $need
            if (-not $raysClear -or [math]::Abs($err) -gt 90 -and [MiniNav2]::Clear($ax, $ay, [math]::Sign($err) * 90, 100) -lt $need) {
                $why = " land->$best (ahead $([int]$ahead), most $([int]$most)@$mostA)"
                $err = $best
            }
        }
        # Stuck: the minimap does not move.
        $grid = [MiniNav2]::Grid()
        if ($prevGrid) { if ([MiniNav2]::Change($grid, $prevGrid) -lt 0.004) { $still++ } else { $still = 0 } }
        $prevGrid = $grid
        # Also stuck: the target's bearing and distance on the minimap have
        # not moved for 3 s while driving (lights flicker the grid test).
        $hist.Add(@((Get-Date), $blip[0], $blip[1]))
        while ($hist.Count -gt 0 -and ((Get-Date) - $hist[0][0]).TotalSeconds -gt 3) { $hist.RemoveAt(0) }
        if (-not $Foot -and $hist.Count -ge 3 -and ((Get-Date) - $hist[0][0]).TotalSeconds -gt 2.5) {
            $a0 = $hist[0][1]; $d0 = $hist[0][2]
            if (-not [double]::IsNaN($a0) -and $blip[1] -lt 380 -and $d0 -lt 380 -and [math]::Abs($blip[0] - $a0) -lt 2.5 -and [math]::Abs($blip[1] - $d0) -lt 3) { $still = 99 }
        }
        "{0,5:N1} {1,-6} err {2,6:N1} n {3,3} blip {4,6:N1}/{5,5:N0} ahead {6,3}{7} still {8}" -f ((Get-Date) - $t0).TotalSeconds, $src, $err, $m[2], $blip[0], $blip[1], [int]$ahead, $why, $still | Add-Content $log
        if ($Reset -and [ScreenEye]::MapOpen -gt 600) {
            # The map opened (a View press that was not a reset): close it.
            Hold 'Back'; Start-Sleep -Milliseconds 400; Hold ''; Start-Sleep -Milliseconds 1200
            "  map closed" | Add-Content $log
            continue
        }
        if ($still -ge 6 -and $Reset -and [ScreenEye]::ResetPrompt -gt 150 -and [ScreenEye]::MapOpen -lt 300 -and $resets -lt 30) {
            # The game's vehicle reset (hold View): puts the car back on the road.
            Hold ''; Start-Sleep -Milliseconds 300
            Hold $ResetKey; Start-Sleep -Milliseconds 1500
            Hold ''; Start-Sleep -Milliseconds 2500
            $still = 0; $prevGrid = $null; $hist.Clear(); $resets++
            "  reset $resets" | Add-Content $log
            continue
        }
        if ($still -ge 12) {
            # Back off with the wheel turned toward the target, then go on.
            $toward = $(if ($err -ge 0) { $Left } else { $Right })   # reversing turns the other way
            Hold "$Brake $toward"; Start-Sleep -Milliseconds 1800
            Hold ''; $still = 0; $prevGrid = $null; $hist.Clear()
            "  backed off" | Add-Content $log
            continue
        }
        if ($Slow) {
            # A car at low frame rates: keep the speed down. Straight: gas
            # then coast; a turn: brake a moment when sharp, steer without gas,
            # then coast while the camera swings round behind the car.
            $e = [math]::Abs($err)
            if ($e -le $Dead) { Hold $Throttle; Start-Sleep -Milliseconds 260; Hold ''; Start-Sleep -Milliseconds 120; continue }
            $steer = $(if ($err -gt 0) { $Right } else { $Left })
            if ($e -gt 60 -and $slowBrake -lt 2) { Hold $Brake; Start-Sleep -Milliseconds 140; $slowBrake++ } elseif ($e -le 60) { $slowBrake = 0 }
            $pulse = [math]::Min($MaxPulse, $e * $PulseMs)
            Hold "$Throttle $steer"; Start-Sleep -Milliseconds ([int]$pulse)
            Hold ''; Start-Sleep -Milliseconds ([int]$Settle)
            continue
        }
        if ([math]::Abs($err) -le $Dead) {
            Hold $Throttle; Start-Sleep -Milliseconds 150
            continue
        }
        $pulse = [math]::Min($MaxPulse, [math]::Abs($err) * $PulseMs)
        $steer = $(if ($err -gt 0) { $Right } else { $Left })
        # Near the target with a sharp turn to make, or land close ahead:
        # turn without power (tighter, and no overshoot).
        $gas = $Throttle
        if (($dist -lt 130 -and [math]::Abs($err) -gt 25) -or $ahead -lt 30) { $gas = '' }
        Hold (@($gas, $steer) | Where-Object { $_ }) -join ' '; Start-Sleep -Milliseconds ([int]$pulse)
        Hold $Throttle; Start-Sleep -Milliseconds ([int]$Settle)
    }
} finally {
    Hold ''
}
"end $(Get-Date -Format HH:mm:ss)" | Add-Content $log
Get-Content $log -Tail 6
