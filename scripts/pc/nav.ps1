# Drives a boat or car to the pink blip on the minimap, around land.
# Reads the minimap on the second monitor ~10 times a second: the player's
# arrow, the nearest pink blip, and which way is clear of land (rays cast
# across +-80 degrees from straight ahead; the camera follows behind the
# vehicle, so straight up on the minimap is where the vehicle heads). Steers
# toward the clear direction nearest the blip; backs off when land is right
# ahead; stops when the blip is gone (reached) or the time is up.
# Keys go through the file the game reads (no focus needed).
# Usage: nav.ps1 [-Seconds 60] [-Throttle C] [-Brake Z] [-Left A] [-Right D] [-Need 70] [-Cyan]
param(
    [double]$Seconds = 60,
    [string]$Throttle = 'C',
    [string]$Brake = 'Z',
    [string]$Left = 'A',
    [string]$Right = 'D',
    [double]$Need = 70,      # minimap pixels of clear water wanted ahead (less when the blip is nearer)
    [double]$Gain = 40,      # degrees of error at which the stick is held all the time
    [switch]$Cyan,           # go to the cyan marker instead (a car to get in)
    [switch]$Water,          # only water is clear (boats); without it land is clear and water is not (cars)
    [switch]$ReadHeading,    # steer by the arrow's reading; without it straight up is the heading (the camera follows behind)
    [switch]$Car             # a car: follow the route, no land rays (roads cross what the minimap draws as land)
)
$keys = "$env:LOCALAPPDATA\victory\keys.txt"
$log = "$env:LOCALAPPDATA\victory\nav.log"
if (-not ('MiniNav2' -as [type])) {
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public static class MiniNav2 {
    // The minimap's box on the 1920x1080 picture, and where the arrow sits.
    public const int X0 = 113, Y0 = 664, W = 570, H = 306;
    public const int AX = 397 - X0, AY = 895 - Y0;
    static int[] px;
    public static void Grab(int sx, int sy) {
        using (var bmp = new Bitmap(W, H, PixelFormat.Format32bppArgb)) {
            using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(sx + X0, sy + Y0, 0, 0, new Size(W, H));
            var d = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            px = new int[W * H];
            Marshal.Copy(d.Scan0, px, 0, px.Length);
            bmp.UnlockBits(d);
        }
    }
    static int At(int x, int y) { return px[y * W + x]; }
    public static int Cyan = 0;
    static bool Pink(int c) {
        int R = (c >> 16) & 255, G = (c >> 8) & 255, B = c & 255;
        if (Cyan == 1) return G > 190 && B > 160 && R < 90 && G - R > 120;
        return R > 190 && R - G > 90 && B > 90 && B < R && B - G > 20;
    }
    static bool White(int c) { return ((c >> 16) & 255) > 200 && ((c >> 8) & 255) > 200 && (c & 255) > 200; }
    // Water on the minimap is blue; land grey, beige or green.
    static bool IsWater(int c) {
        int R = (c >> 16) & 255, G = (c >> 8) & 255, B = c & 255;
        return B - R > 35 && G - R > 25;
    }
    // Land is grey, beige or green: less blue than green. Water, and the
    // pink route's blended edges over it, have more.
    static bool IsLand(int c) {
        int R = (c >> 16) & 255, G = (c >> 8) & 255, B = c & 255;
        if (Pink(c) || White(c)) return false;
        // (Bridges drawn over water are grey, blue as much as green: passable.)
        return R > 85 && G > 85 && B < G - 12;
    }
    public static int WaterIsClear = 1;
    // Blocked: two of the five pixels round (x, y) are not clear.
    static bool Blocked(int x, int y) {
        int n = 0;
        int[,] o = { { 0, 0 }, { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } };
        for (int k = 0; k < 5; k++) {
            int c = At(x + o[k, 0], y + o[k, 1]);
            bool bad = WaterIsClear == 1 ? IsLand(c) : IsWater(c);
            if (bad) n++;
        }
        return n >= 2;
    }
    // The arrow: the dark disc it sits on (its pixels and the white glyph's,
    // averaged, are the disc's centre) and its heading (0 up, + clockwise;
    // NaN when the glyph is not seen).
    public static double[] Arrow() {
        double mx = 0, my = 0; int n = 0;
        var white = new System.Collections.Generic.List<int[]>();
        for (int y = AY - 24; y <= AY + 24; y++)
            for (int x = AX - 24; x <= AX + 24; x++) {
                int c = At(x, y);
                int l = ((c >> 16) & 255) + ((c >> 8) & 255) + (c & 255);
                bool w = White(c);
                if (w || l < 200) { mx += x; my += y; n++; }
                if (w) white.Add(new int[] { x, y });
            }
        if (n < 60 || white.Count < 12) return new double[] { AX, AY, double.NaN };
        mx /= n; my /= n;
        // The glyph sits off the disc's centre, toward its tip: the heading is
        // the direction the white pixels reach farthest from the centre.
        double best = -1e9, heading = double.NaN;
        for (int a = 0; a < 360; a += 2) {
            double s = Math.Sin(a * Math.PI / 180), c = Math.Cos(a * Math.PI / 180);
            double reach = -1e9;
            foreach (var p in white) reach = Math.Max(reach, (p[0] - mx) * s - (p[1] - my) * c);
            if (reach > best) { best = reach; heading = a > 180 ? a - 360 : a; }
        }
        return new double[] { mx, my, heading };
    }

    // The nearest pink blip: angle (0 up, + clockwise) and distance, or NaN.
    public static double MinR = 14;
    public static double[] Blip(double ax, double ay) {
        double best = 1e9; int bx = 0, by = 0;
        for (int y = 2; y < H - 2; y++)
            for (int x = 2; x < W - 2; x++) {
                if (!Pink(At(x, y))) continue;
                double dx = x - ax, dy = y - ay, r = dx * dx + dy * dy;
                if (r < MinR * MinR) continue;
                if (r < best) { best = r; bx = x; by = y; }
            }
        if (best >= 1e9) return new double[] { double.NaN, double.NaN };
        double sx = 0, sy = 0; int n = 0;
        for (int y = Math.Max(2, by - 14); y < Math.Min(H - 2, by + 14); y++)
            for (int x = Math.Max(2, bx - 14); x < Math.Min(W - 2, bx + 14); x++)
                if (Pink(At(x, y))) { sx += x; sy += y; n++; }
        double cx = sx / n - ax, cy = sy / n - ay;
        BX = sx / n; BY = sy / n;
        // A blip held at the minimap's edge is farther than the edge.
        bool edge = BX < 12 || BY < 12 || BX > W - 12 || BY > H - 12;
        double dist = Math.Sqrt(cx * cx + cy * cy);
        return new double[] { Math.Atan2(cx, -cy) * 180 / Math.PI, edge ? Math.Max(dist, 400) : dist };
    }
    // The route: where pink crosses the ring [inner, outer] round the arrow,
    // in clusters of angle; the cluster nearest straight ahead (angle 0),
    // or NaN when the ring holds too little pink (no route line drawn).
    public static double Ring(double ax, double ay, double inner, double outer) {
        var hist = new double[72];
        int n = 0;
        for (int y = 2; y < H - 2; y++)
            for (int x = 2; x < W - 2; x++) {
                double dx = x - ax, dy = y - ay, r = Math.Sqrt(dx * dx + dy * dy);
                if (r < inner || r > outer || !Pink(At(x, y))) continue;
                double a = Math.Atan2(dx, -dy) * 180 / Math.PI;
                hist[((int)Math.Floor((a + 180) / 5)) % 72] += 1; n++;
            }
        if (n < 15) return double.NaN;
        double best = double.NaN, bestOff = 1e9;
        for (int i = 0; i < 72; i++) {
            if (hist[i] < 3) continue;
            // the cluster round bin i: its weighted angle
            double sw = 0, sa = 0;
            for (int k = -3; k <= 3; k++) { int j = (i + k + 72) % 72; sw += hist[j]; sa += hist[j] * (j * 5 - 180 + 2.5); }
            double ang = sa / sw;
            if (Math.Abs(ang) < bestOff) { bestOff = Math.Abs(ang); best = ang; }
        }
        return best;
    }
    // A coarse grey picture of the minimap (the arrow's square left out):
    // it scrolls while the vehicle moves and stays put while it is stuck.
    public static double[] Grid() {
        const int S = 10;
        var g = new double[(W / S) * (H / S)];
        int i = 0;
        for (int y = 0; y + S <= H; y += S)
            for (int x = 0; x + S <= W; x += S) {
                double sum = 0;
                if (Math.Abs(x - AX) > 30 || Math.Abs(y - AY) > 30)
                    for (int yy = 0; yy < S; yy += 2)
                        for (int xx = 0; xx < S; xx += 2) {
                            int c = At(x + xx, y + yy);
                            sum += ((c >> 16) & 255) + ((c >> 8) & 255) + (c & 255);
                        }
                g[i++] = sum;
            }
        return g;
    }
    public static double Change(double[] a, double[] b) {
        double d = 0, t = 0;
        for (int i = 0; i < a.Length; i++) { d += Math.Abs(a[i] - b[i]); t += a[i] + b[i]; }
        return t < 1 ? 1 : d / t;
    }
    // How far a ray at angle a (degrees, 0 up) runs from the arrow before it
    // meets what is not clear; the box's edge counts as clear.
    // (The blip itself, with its outline, is not land: BX/BY, set by Blip.)
    public static double BX = -1000, BY = -1000;
    public static double Clear(double ax, double ay, double a, double most) {
        double s = Math.Sin(a * Math.PI / 180), c = -Math.Cos(a * Math.PI / 180);
        for (double r = 16; r <= most; r += 2) {
            int x = (int)Math.Round(ax + r * s), y = (int)Math.Round(ay + r * c);
            if (x < 3 || y < 3 || x >= W - 3 || y >= H - 3) return most;
            if ((x - BX) * (x - BX) + (y - BY) * (y - BY) < 20 * 20) continue;
            if (Blocked(x, y)) return r;
        }
        return most;
    }
}
'@
}
Add-Type -AssemblyName System.Windows.Forms
$scr = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$sx = $scr.Bounds.X; $sy = $scr.Bounds.Y
[MiniNav2]::Cyan = $(if ($Cyan) { 1 } else { 0 })
[MiniNav2]::WaterIsClear = $(if ($Water -or $true) { 1 } else { 0 })
$t0 = Get-Date
$heads = New-Object 'System.Collections.Generic.List[double]'
$prevGrid = $null; $still = 0
$dists = New-Object 'System.Collections.Generic.List[double]'
$duty = 0.0; $gone = 0; $backing = 0; $tick = 0; $escapes = 0; $lastEscape = -100.0; $toward = $Left; $away = $Right
"start $(Get-Date -Format HH:mm:ss)" | Set-Content $log
try {
    while (((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
        $tick++
        [MiniNav2]::Grab($sx, $sy)
        $a = [MiniNav2]::Arrow()
        $b = [MiniNav2]::Blip($a[0], $a[1])
        # The heading reading flips to a back corner now and then: of the
        # last five readings, the one with the most others within 25 degrees.
        if (-not [double]::IsNaN($a[2])) { $heads.Add($a[2]); if ($heads.Count -gt 5) { $heads.RemoveAt(0) } }
        $head = 0.0; $votes = -1
        if ($ReadHeading) { foreach ($h in $heads) {
            $v = 0
            foreach ($o in $heads) { $d = [Math]::Abs($h - $o); if ($d -gt 180) { $d = 360 - $d }; if ($d -le 25) { $v++ } }
            if ($v -gt $votes) { $votes = $v; $head = $h }
        } }
        # (Angles from here on are from the vehicle's heading.)
        $theta = $b[0] - $head; while ($theta -gt 180) { $theta -= 360 }; while ($theta -lt -180) { $theta += 360 }
        $dist = $b[1]
        # A route line drawn: follow it where it crosses the ring ahead.
        $ring = [MiniNav2]::Ring($a[0], $a[1], 45, 95)
        if (-not [double]::IsNaN($ring)) {
            $theta = $ring - $head; while ($theta -gt 180) { $theta -= 360 }; while ($theta -lt -180) { $theta += 360 }
            $dist = [Math]::Max($dist, 120)
        }
        if ([double]::IsNaN($theta)) {
            $gone++
            [IO.File]::WriteAllText($keys, '')
            "{0,6:n1}s no blip ({1})" -f ((Get-Date) - $t0).TotalSeconds, $gone | Add-Content $log
            if ($gone -ge 80) { 'blip gone: reached'; break }
            Start-Sleep -Milliseconds 100
            continue
        }
        $gone = 0
        $need = [Math]::Min($Need, [Math]::Max(20, $dist - 6))
        if ($dist -lt 40) { $need = 0 }   # nearly there: straight at it
        # Rays across +-80 degrees: the clear one nearest the blip's angle.
        $want = [Math]::Max(-80, [Math]::Min(80, $theta))
        if ($Car) { $need = 0 }
        $choice = [double]::NaN; $bestCost = 1e9; $widest = 0; $widestA = 0
        for ($ang = -80; $ang -le 80; $ang += 8) {
            $c = [MiniNav2]::Clear($a[0], $a[1], $ang + $head, 150)
            if ($c -gt $widest) { $widest = $c; $widestA = $ang }
            if ($c -ge $need) {
                $cost = [Math]::Abs($ang - $want)
                if ($cost -lt $bestCost) { $bestCost = $cost; $choice = $ang }
            }
        }
        if ([double]::IsNaN($choice)) { $choice = $widestA }
        $ahead = [Math]::Min([MiniNav2]::Clear($a[0], $a[1], $head, 150), [Math]::Min([MiniNav2]::Clear($a[0], $a[1], $head - 12, 150), [MiniNav2]::Clear($a[0], $a[1], $head + 12, 150)))
        # Land right ahead: get out in three steps (straight back; back with
        # the bow swinging toward the clearest water; forward that way). Three
        # such escapes within 20 s and it is stuck: hold View (reset).
        $now = ((Get-Date) - $t0).TotalSeconds
        # Stuck: the minimap has barely changed for 2 s while the throttle was held.
        $grid = [MiniNav2]::Grid()
        if ($prevGrid -and $tick % 5 -eq 0) {
            $change = [MiniNav2]::Change($grid, $prevGrid)
            if ($change -lt 0.004) { $still++ } else { $still = 0 }
            $prevGrid = $grid
        } elseif (-not $prevGrid) { $prevGrid = $grid }
        # (Open water draws the minimap one blue: unchanged is stuck only
        # when the blip's distance has not changed either.)
        $dists.Add($dist); if ($dists.Count -gt 20) { $dists.RemoveAt(0) }
        $distMoved = if ($dists.Count -ge 20) { [Math]::Abs($dists[19] - $dists[0]) } else { 99 }
        $stuck = $still -ge 4 -and $distMoved -lt 3
        if ($Car) { $ahead = 150 }
        if (($ahead -lt 24 -or $stuck) -and $backing -le 0) {
            $still = 0
            if ($now - $lastEscape -gt 20) { $escapes = 0 }
            $escapes++; $lastEscape = $now; $backing = 30
            $toward = if ($widestA -lt 0) { $Left } else { $Right }
            $away = if ($widestA -lt 0) { $Right } else { $Left }   # reversing swings the bow the other way
            if ($escapes -ge 3) {
                "{0,6:n1}s stuck: reset" -f $now | Add-Content $log
                # (Holding View opens the map here: no reset. Back off longer instead.)
                [IO.File]::WriteAllText($keys, $Brake); Start-Sleep -Milliseconds 2500
                [IO.File]::WriteAllText($keys, "$Throttle $toward"); Start-Sleep -Milliseconds 1500
                [IO.File]::WriteAllText($keys, '')
                $escapes = 0; $backing = 0
                continue
            }
        }
        $steer = ''
        $err = $choice
        if ($backing -gt 0) {
            $backing--
            $k = if ($backing -gt 18) { $Brake } elseif ($backing -gt 8) { "$Brake $away" } else { "$Throttle $toward" }
            [IO.File]::WriteAllText($keys, $k)
            "{0,6:n1}s out '{1}'  head {5,6:n1} blip {2,6:n1} at {3,5:n0}  ahead {4,4:n0}" -f $now, $k, $theta, $dist, $ahead, $head | Add-Content $log
            Start-Sleep -Milliseconds 100
            continue
        }
        # The stick in proportion to the error, as a duty over ticks.
        if ([Math]::Abs($err) -gt 5) {
            $duty += [Math]::Min(1.0, [Math]::Abs($err) / $Gain)
            if ($duty -ge 1.0) { $duty -= 1.0; $steer = if ($err -lt 0) { $Left } else { $Right } }
        }
        # Slow near the blip and in hard turns, so the turns are tight: the
        # throttle on one tick of every `$every`.
        # Far: full throttle whatever the turn (a moving boat turns, and the
        # camera swings round behind it, so the minimap's up is its heading
        # again); nearer, slower in hard turns; close, slow.
        $every = 1
        if ($dist -lt 300 -and [Math]::Abs($err) -gt 45) { $every = 2 }
        if ($dist -lt 70) { $every = 2 }
        if ($dist -lt 35) { $every = 3 }
        $gas = if ($tick % $every -eq 0) { $Throttle } else { '' }
        [IO.File]::WriteAllText($keys, (@($gas, $steer) | Where-Object { $_ }) -join ' ')
        "{0,6:n1}s head {7,6:n1} blip {1,6:n1} at {2,5:n0}  go {3,4:n0}  ahead {4,4:n0}  keys '{5} {6}'" -f ((Get-Date) - $t0).TotalSeconds, $theta, $dist, $choice, $ahead, $gas, $steer, $head | Add-Content $log
        Start-Sleep -Milliseconds 100
    }
} finally {
    [IO.File]::WriteAllText($keys, '')
}
"done after {0:n0} s" -f ((Get-Date) - $t0).TotalSeconds
