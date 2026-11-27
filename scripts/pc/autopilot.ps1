# Follows the pink GPS route on the minimap: reads the minimap of the game
# on the second monitor ~10 times a second, finds which way the route leaves
# the player's arrow and which way the arrow (the player's heading) points,
# and steers the difference away with the throttle held, through the keys
# file the game reads (no focus needed). The minimap turns with the camera,
# which lags the vehicle; the arrow turns with the vehicle at once, so the
# difference of the two is the heading error without the camera's lag.
# Usage: autopilot.ps1 [-Seconds 20] [-Throttle C] [-Left A] [-Right D] [-Dead 8]
#   on foot: -Throttle W ; a car: -Throttle C (RT)
param(
    [double]$Seconds = 20,
    [string]$Throttle = 'C',
    [string]$Left = 'A',
    [string]$Right = 'D',
    [double]$Dead = 8,
    [double]$Full = 45,      # error (degrees) at which the stick is held all the time
    [double]$Lead = 0.25,    # seconds ahead the error is predicted
    [double]$Bearing = [double]::NaN,  # hold this compass bearing (0 = north, 90 = east) instead of the route
    [switch]$NoArrow,       # steer on the minimap angle alone (the arrow reading is unreliable)
    [switch]$Nearest,       # the nearest pink blip only (several packages)
    [switch]$Cyan,          # follow the cyan marker (a car to get in)
    [double]$SlowTurn = 0,   # error (deg) above which the throttle is held one tick in three
    [double]$BackTurn = 0,   # error (deg) above which it backs up steering the other way
    [int]$ThrottleEvery = 1,  # throttle held on one tick of every N (slow taxi)
    [int]$LostLimit = 30,    # ticks (~0.1 s) without a route before stopping
    [switch]$Foot,           # on foot: steer the camera (use -Left J -Right L -Throttle W)
    [string]$Reverse = 'Z',  # held to back off when stuck ('' = never)
    [double]$StuckBelow = 0.1,
    [int]$Inner = 36,
    [int]$Outer = 170
)
$keys = "$env:LOCALAPPDATA\victory\keys.txt"
$log = "$env:LOCALAPPDATA\victory\autopilot.log"
if (-not ('RouteEye17' -as [type])) {
    Add-Type -ReferencedAssemblies System.Drawing, System.Windows.Forms -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public static class RouteEye17 {
    static int[] Grab(int x0, int y0, int size) { return Grab(x0, y0, size, size); }
    static int[] Grab(int x0, int y0, int w, int h) {
        using (var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
            using (var g = Graphics.FromImage(bmp))
                g.CopyFromScreen(x0, y0, 0, 0, new Size(w, h));
            var data = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            var px = new int[w * h];
            Marshal.Copy(data.Scan0, px, 0, px.Length);
            bmp.UnlockBits(data);
            return px;
        }
    }
    public static int Cyan = 0;
    public static int Nearest = 0; // 1: steer at the nearest blip, not the mean of all pink   // 1: follow a cyan marker instead of the pink route
    static bool Pink(int c) {
        int R = (c >> 16) & 255, G = (c >> 8) & 255, B = c & 255;
        if (Cyan == 1) return G > 190 && B > 160 && R < 90 && G - R > 120;
        return R > 190 && R - G > 90 && B > 90 && B < R && B - G > 20;
    }
    static int Lum(int c) { return (((c >> 16) & 255) + ((c >> 8) & 255) + (c & 255)) / 3; }
    static bool White(int c) {
        int R = (c >> 16) & 255, G = (c >> 8) & 255, B = c & 255;
        return R > 185 && G > 185 && B > 185;
    }
    // Template of the arrow pointing up (x right, y down), filled chevron.
    static readonly double[][] Poly = {
        new double[] {0, -8.5}, new double[] {7.5, 5.5}, new double[] {0, 2.0}, new double[] {-7.5, 5.5}
    };
    static System.Collections.Generic.List<double[]> tmpl;
    static bool Inside(double x, double y) {
        bool inside = false;
        for (int i = 0, j = Poly.Length - 1; i < Poly.Length; j = i++) {
            double xi = Poly[i][0], yi = Poly[i][1], xj = Poly[j][0], yj = Poly[j][1];
            if (((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)) inside = !inside;
        }
        return inside;
    }
    // Measures: heading of the arrow and angle of the route (degrees,
    // 0 = up, + = clockwise), NaN when not seen. Returns the circle centre.
    public static double[] Measure(int sx, int sy, int cx, int cy, int inner, int outer) {
        if (tmpl == null) {
            tmpl = new System.Collections.Generic.List<double[]>();
            for (double y = -10; y <= 7; y += 0.5)
                for (double x = -9; x <= 9; x += 0.5)
                    if (Inside(x, y)) tmpl.Add(new double[] { x, y });
        }
        // The arrow: white pixels near the expected place with the dark disc
        // on both sides; the template (recentred on its own centroid) is
        // matched at their centroid, a point on the dark disc costing one.
        const int W = 80;
        var a = Grab(sx + cx - W / 2, sy + cy - W / 2, W);
        double ccx = cx, ccy = cy, heading = double.NaN;
        double mx = 0, my = 0; int nw = 0;
        for (int y = 13; y < W - 13; y++)
            for (int x = 13; x < W - 13; x++) {
                if (!White(a[y * W + x])) continue;
                int dx = x - W / 2, dy = y - W / 2;
                if (dx * dx + dy * dy > 28 * 28) continue;
                bool le = false, ri = false, up = false, dn = false;
                for (int k = 1; k <= 12; k++) {
                    if (Lum(a[y * W + x - k]) < 55) le = true;
                    if (Lum(a[y * W + x + k]) < 55) ri = true;
                    if (Lum(a[(y - k) * W + x]) < 55) up = true;
                    if (Lum(a[(y + k) * W + x]) < 55) dn = true;
                }
                if (!((le && ri) || (up && dn))) continue;
                mx += x; my += y; nw++;
            }
        if (nw >= 40) {
            double lx = mx / nw, ly = my / nw;
            ccx = cx - W / 2 + lx;
            ccy = cy - W / 2 + ly;
            // The arrow is a triangle (in perspective) with a notch in its
            // back edge: its corners are the white pixel farthest from the
            // centroid, the one farthest from that, and the one farthest
            // from the line through both. The edge with the most non-white
            // pixels just inside it is the back; the tip is the corner
            // across from it.
            var pts = new System.Collections.Generic.List<int[]>();
            for (int y = 13; y < W - 13; y++)
                for (int x = 13; x < W - 13; x++) {
                    if (!White(a[y * W + x])) continue;
                    double ddx = x - lx, ddy = y - ly;
                    if (ddx * ddx + ddy * ddy > 14 * 14) continue;
                    pts.Add(new int[] { x, y });
                }
            if (pts.Count >= 30) {
                Func<int[], double, double, double> d2 = (p, qx, qy) => (p[0] - qx) * (p[0] - qx) + (p[1] - qy) * (p[1] - qy);
                int[] c1 = pts[0]; foreach (var p in pts) if (d2(p, lx, ly) > d2(c1, lx, ly)) c1 = p;
                int[] c2 = pts[0]; foreach (var p in pts) if (d2(p, c1[0], c1[1]) > d2(c2, c1[0], c1[1])) c2 = p;
                Func<int[], double> area = p => Math.Abs((double)(c2[0] - c1[0]) * (p[1] - c1[1]) - (double)(c2[1] - c1[1]) * (p[0] - c1[0]));
                int[] c3 = pts[0]; foreach (var p in pts) if (area(p) > area(c3)) c3 = p;
                var cs = new[] { c1, c2, c3 };
                double gx = (c1[0] + c2[0] + c3[0]) / 3.0, gy = (c1[1] + c2[1] + c3[1]) / 3.0;
                int bestEdge = -1; double bestN = -1;
                for (int e = 0; e < 3; e++) {
                    var p = cs[(e + 1) % 3]; var q = cs[(e + 2) % 3];   // edge across from corner e
                    double ex = q[0] - p[0], ey = q[1] - p[1], len = Math.Sqrt(ex * ex + ey * ey);
                    if (len < 1) continue;
                    int inside = 0, total = 0;
                    for (int y = 13; y < W - 13; y++)
                        for (int x = 13; x < W - 13; x++) {
                            // distance inward from the edge (towards the triangle's centre)
                            double side = ((x - p[0]) * ey - (y - p[1]) * ex) / len;
                            double inward = ((gx - p[0]) * ey - (gy - p[1]) * ex) > 0 ? side : -side;
                            if (inward < 1.5 || inward > 4.5) continue;
                            double along = ((x - p[0]) * ex + (y - p[1]) * ey) / len;
                            if (along < len * 0.2 || along > len * 0.8) continue;
                            total++; if (!White(a[y * W + x])) inside++;
                        }
                    double frac = total > 0 ? (double)inside / total : 0; if (frac > bestN) { bestN = frac; bestEdge = e; }
                }
                if (bestEdge >= 0) {
                    var tip = cs[bestEdge]; var p = cs[(bestEdge + 1) % 3]; var q = cs[(bestEdge + 2) % 3];
                    double fx = tip[0] - (p[0] + q[0]) / 2.0, fy = tip[1] - (p[1] + q[1]) / 2.0;
                    heading = Math.Atan2(fx, -fy) * 180.0 / Math.PI;
                }
            }
        }
        // The route around the arrow.
        int size = outer * 2 + 1;
        var b = Grab(sx + (int)ccx - outer, sy + (int)ccy - outer, size);
        double vx = 0, vy = 0; int count = 0;
        for (int y = 0; y < size; y++)
            for (int x = 0; x < size; x++) {
                int dx = x - outer, dy = outer - y;
                double r = Math.Sqrt(dx * dx + dy * dy);
                if (r < inner || r > outer) continue;
                if (Pink(b[y * size + x])) {
                    double w = 1.0 / r;
                    vx += dx / r * w; vy += dy / r * w; count++;
                }
            }
        double route = count < 12 ? double.NaN : Math.Atan2(vx, vy) * 180.0 / Math.PI;
        if (Nearest == 1 && count >= 12) {
            // only the blip nearest the arrow: the pink pixels within 22 px
            // of the nearest pink pixel
            int bx = 0, by = 0; double br = 1e9;
            for (int y = 0; y < size; y++)
                for (int x = 0; x < size; x++) {
                    int dx = x - outer, dy = outer - y;
                    double r = Math.Sqrt(dx * dx + dy * dy);
                    if (r < inner || r > outer || r >= br) continue;
                    if (Pink(b[y * size + x])) { br = r; bx = dx; by = dy; }
                }
            double sx2 = 0, sy2 = 0; int n2 = 0;
            for (int y = 0; y < size; y++)
                for (int x = 0; x < size; x++) {
                    int dx = x - outer, dy = outer - y;
                    if ((dx - bx) * (dx - bx) + (dy - by) * (dy - by) > 22 * 22) continue;
                    if (Pink(b[y * size + x])) { sx2 += dx; sy2 += dy; n2++; }
                }
            if (n2 > 0) route = Math.Atan2(sx2 / n2, sy2 / n2) * 180.0 / Math.PI;
        }
        return new double[] { heading, route, count, ccx, ccy };
    }
    // A coarse grey picture of the minimap around the arrow (the arrow itself
    // left out): it scrolls while the player moves, stays put when stuck.
    public static double[] Grid(int sx, int sy, int cx, int cy) {
        const int W = 400, H = 220, S = 8;
        var a = Grab(sx + cx - W / 2, sy + cy - 170, W, H);
        var g = new double[(W / S) * (H / S)];
        int i = 0;
        for (int y = 0; y + S <= H; y += S)
            for (int x = 0; x + S <= W; x += S) {
                double sum = 0;
                for (int yy = 0; yy < S; yy++)
                    for (int xx = 0; xx < S; xx++) {
                        int dx = x + xx - W / 2, dy = y + yy - 170;
                        if (dx * dx + dy * dy < 30 * 30) continue;
                        if (Pink(a[(y + yy) * W + x + xx])) sum++;
                    }
                g[i++] = sum;
            }
        return g;
    }
    // Where north is on the minimap (degrees from up, clockwise; NaN when
    // the N marker is not seen): the marker is a dark disc with a white N
    // riding the minimap's border. Border box in monitor pixels.
    public static double North(int sx, int sy, int cx, int cy, int x0, int y0, int x1, int y1, int band) {
        int w = x1 - x0 + 2 * band, h = y1 - y0 + 2 * band;
        int size = w;
        var a = Grab(sx + x0 - band, sy + y0 - band, w, h);
        double mx = 0, my = 0; int n = 0, best = -1;
        const int R = 10;
        for (int y = R + 1; y < h - R - 1; y += 2)
            for (int x = R + 1; x < w - R - 1; x += 2) {
                int X = x + x0 - band, Y = y + y0 - band;
                // only the band along the border
                int dIn = Math.Min(Math.Min(Math.Abs(X - x0), Math.Abs(X - x1)), Math.Min(Math.Abs(Y - y0), Math.Abs(Y - y1)));
                bool insideBox = X >= x0 && X <= x1 && Y >= y0 && Y <= y1;
                if (insideBox && dIn > band) continue;
                // a dark ring of radius R round a white glyph
                int dark = 0;
                for (int k = 0; k < 16; k++) {
                    double t = k * Math.PI / 8;
                    int px = x + (int)Math.Round(R * Math.Cos(t)), py = y + (int)Math.Round(R * Math.Sin(t));
                    if (Lum(a[py * size + px]) < 75) dark++;
                }
                if (dark < 13) continue;
                // the N: white pixels in the middle, dark ones round them
                int wc = 0, dc = 0;
                for (int yy = -5; yy <= 5; yy++)
                    for (int xx = -5; xx <= 5; xx++) {
                        int l = Lum(a[(y + yy) * size + x + xx]);
                        if (l > 180) wc++; else if (l < 75) dc++;
                    }
                if (wc < 12 || dc < 20) continue;
                int score = dark * 100 + wc * 2 + dc;
                if (score > best) { best = score; mx = X; my = Y; }
                n++;
            }
        if (n < 1) return double.NaN;
        return Math.Atan2(mx - cx, cy - my) * 180.0 / Math.PI;
    }
    // A coarse grey picture of the scene above the minimap: it changes while
    // the camera moves with the player, hardly at all when stuck.
    public static double[] Scene(int sx, int sy) {
        const int X0 = 300, Y0 = 160, W = 1320, H = 440, S = 10;
        var a = Grab(sx + X0, sy + Y0, W, H);
        var g = new double[(W / S) * (H / S)];
        int i = 0;
        for (int y = 0; y + S <= H; y += S)
            for (int x = 0; x + S <= W; x += S) {
                double sum = 0;
                for (int yy = 0; yy < S; yy += 2)
                    for (int xx = 0; xx < S; xx += 2) sum += Lum(a[(y + yy) * W + x + xx]);
                g[i++] = sum / ((S / 2) * (S / 2));
            }
        return g;
    }
    public static double MeanDiff(double[] a, double[] b) {
        double d = 0;
        for (int i = 0; i < a.Length; i++) d += Math.Abs(a[i] - b[i]);
        return d / a.Length;
    }
    // Share of the route's pixels that moved (0 = the same picture).
    public static double Diff(double[] a, double[] b) {
        double d = 0, t = 0;
        for (int i = 0; i < a.Length; i++) { d += Math.Abs(a[i] - b[i]); t += a[i] + b[i]; }
        return t < 50 ? 1.0 : d / t;
    }
}
'@
}
Add-Type -AssemblyName System.Windows.Forms
$scr = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$sx = $scr.Bounds.X; $sy = $scr.Bounds.Y
# The player's arrow on the minimap, monitor pixels (1920x1080 game picture).
$cx = 397; $cy = 891
$t0 = Get-Date
$lost = 0
$prevE = $null; $prevT = 0.0; $rate = 0.0
[RouteEye17]::Cyan = $(if ($Cyan) { 1 } else { 0 })
[RouteEye17]::Nearest = $(if ($Nearest) { 1 } else { 0 })
$prevGrid = $null; $gridT = -10.0; $still = 0; $stuckCount = 0
$period = 0.1
"start $(Get-Date -Format HH:mm:ss)" | Set-Content $log
function Wrap([double]$d) { while ($d -gt 180) { $d -= 360 }; while ($d -lt -180) { $d += 360 }; $d }
try {
    while (((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
        $m = [RouteEye17]::Measure($sx, $sy, $cx, $cy, $Inner, $Outer)
        $heading = $m[0]; $route = $m[1]
        if (-not [double]::IsNaN($Bearing)) {
            $north = [RouteEye17]::North($sx, $sy, $cx, $cy, 113, 664, 683, 970, 18)
            $route = if ([double]::IsNaN($north)) { [double]::NaN } else { Wrap ($north + $Bearing) }
        }
        $now = ((Get-Date) - $t0).TotalSeconds
        $tick++; $base = @(); if ($Throttle -and (($tick % $ThrottleEvery) -eq 0)) { $base += $Throttle }
        $steer = $null; $duty = 0.0; $err = [double]::NaN; $pred = [double]::NaN
        if ([double]::IsNaN($route)) {
            $lost++
        } else {
            $lost = 0
            $h = if ($Foot -or $NoArrow -or [double]::IsNaN($heading)) { 0.0 } else { $heading }
            $err = Wrap ($route - $h)
            if ($null -ne $prevE -and $now -gt $prevT) {
                $rate = 0.6 * $rate + 0.4 * ((Wrap ($err - $prevE)) / ($now - $prevT))
            }
            $prevE = $err; $prevT = $now
            $pred = $err + $rate * $Lead
            if ([math]::Abs($pred) -gt $Dead) {
                $steer = if ($pred -gt 0) { $Right } else { $Left }
                $duty = [math]::Min(1.0, [math]::Max(0.3, [math]::Abs($pred) / $Full))
            }
        }
        "{0,6:n1}s head {1,7:n1} route {2,7:n1} err {3,7:n1} pred {4,7:n1} duty {5:n2} {6}" -f $now, $heading, $route, $err, $pred, $duty, $steer | Add-Content $log
        if ($BackTurn -gt 0 -and -not [double]::IsNaN($pred) -and [math]::Abs($pred) -gt $BackTurn) {
            # target far round to the side: back up steering the other way
            # (the bow swings toward it), the circle ahead is too wide
            $base = @($Reverse); $steer = if ($pred -gt 0) { $Left } else { $Right }; $duty = 1.0
        } elseif ($SlowTurn -gt 0 -and -not [double]::IsNaN($pred) -and [math]::Abs($pred) -gt $SlowTurn -and ($tick % 3) -ne 0) { $base = @() }
        if ($steer) {
            [IO.File]::WriteAllText($keys, (($base + $steer) -join ' '))
            Start-Sleep -Milliseconds ([int](1000 * $period * $duty))
        }
        [IO.File]::WriteAllText($keys, ($base -join ' '))
        if ($duty -lt 1) { Start-Sleep -Milliseconds ([int](1000 * $period * (1 - $duty))) }
        if ($lost -gt $LostLimit) { break }   # no route for a while: stop
        # Stuck: the minimap has not scrolled for a while with the throttle
        # held. Back off turning the other way, then carry on.
        if ($Reverse -and $now - $gridT -ge 1.5) {
            $grid = if ($Foot) { [RouteEye17]::Scene($sx, $sy) } else { [RouteEye17]::Grid($sx, $sy, $cx, $cy) }
            if ($null -ne $prevGrid) {
                $moved = if ($Foot) { [RouteEye17]::MeanDiff($grid, $prevGrid) } else { [RouteEye17]::Diff($grid, $prevGrid) }
                "        moved {0:n2}" -f $moved | Add-Content $log
                if ($moved -lt $StuckBelow) { $still++ } else { $still = 0 }
                if ($still -ge 2) {
                    $away = if ($err -gt 0) { $Left } else { $Right }
                    if ($Foot) {
                        # on foot: a step back, then a long sidestep
                        $side = if (($stuckCount % 2) -eq 0) { 'A' } else { 'D' }
                        "        stuck: stepping back and $side" | Add-Content $log
                        [IO.File]::WriteAllText($keys, $Reverse)
                        Start-Sleep -Milliseconds 1200
                        [IO.File]::WriteAllText($keys, $side)
                        Start-Sleep -Milliseconds 2500
                    } else {
                        "        stuck: backing off ($Reverse $away)" | Add-Content $log
                        [IO.File]::WriteAllText($keys, "$Reverse $away")
                        Start-Sleep -Milliseconds 1800
                        [IO.File]::WriteAllText($keys, $Reverse)
                        Start-Sleep -Milliseconds 600
                    }
                    $stuckCount++
                    $still = 0; $prevE = $null; $rate = 0.0
                }
            }
            $prevGrid = $grid; $gridT = $now
        }
    }
} finally {
    [IO.File]::WriteAllText($keys, '')
}
"done after $([int]((Get-Date) - $t0).TotalSeconds) s, lost=$lost"
