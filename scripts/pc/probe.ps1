# Tries to reach an objective by pushing the stick in each of 16 directions
# from where Jason stands (going out -Out seconds and back), stopping as soon
# as the objective text at the bottom of the picture goes away (the objective
# was met, or a scene started). Usage: probe.ps1 [-Out 2.5] [-Press Y]
param([double]$Out = 2.5, [string]$Press = 'Y')
$V = "$env:LOCALAPPDATA\victory"
$keys = "$V\keys.txt"
if (-not ('TextBand' -as [type])) {
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class TextBand {
    // White pixels in the objective text band (bottom middle of the picture).
    public static int Count(int sx, int sy) {
        const int X = 740, Y = 900, W = 440, H = 80;
        using (var b = new Bitmap(W, H, PixelFormat.Format32bppArgb)) {
            using (var g = Graphics.FromImage(b)) g.CopyFromScreen(sx + X, sy + Y, 0, 0, new Size(W, H));
            var d = b.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            var px = new int[W * H]; Marshal.Copy(d.Scan0, px, 0, px.Length); b.UnlockBits(d);
            int n = 0; foreach (var c in px) if (((c >> 16) & 255) > 200 && ((c >> 8) & 255) > 200 && (c & 255) > 200) n++;
            return n;
        }
    }
}
'@
}
Add-Type -AssemblyName System.Windows.Forms
$scr = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$sx = $scr.Bounds.X; $sy = $scr.Bounds.Y
$inv = [Globalization.CultureInfo]::InvariantCulture
function Hold([string]$k) { [IO.File]::WriteAllText($keys, $k) }
$base = [TextBand]::Count($sx, $sy)
"text band at start: $base"
try {
    for ($k = 0; $k -lt 16; $k++) {
        $a = $k * 22.5 * [math]::PI / 180
        $lx = [math]::Sin($a); $ly = [math]::Cos($a)
        $go = 'LX={0} LY={1}' -f $lx.ToString('0.00', $inv), $ly.ToString('0.00', $inv)
        $t0 = Get-Date
        while (((Get-Date) - $t0).TotalSeconds -lt $Out) {
            Hold $go; Start-Sleep -Milliseconds 400
            Hold "$go $Press"; Start-Sleep -Milliseconds 150
            $n = [TextBand]::Count($sx, $sy)
            if ($n -lt $base * 0.3) { Hold ''; "direction $($k * 22.5): text gone ($n)"; return }
        }
        $back = 'LX={0} LY={1}' -f (-$lx).ToString('0.00', $inv), (-$ly).ToString('0.00', $inv)
        Hold $back; Start-Sleep -Milliseconds ([int]($Out * 1000)); Hold ''; Start-Sleep -Milliseconds 200
    }
    "no direction worked"
} finally { Hold '' }
