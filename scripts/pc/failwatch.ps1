# Watches the game on the second monitor for the mission-failed menu (black
# screen, red "FAILED", Retry / Skip checkpoint / Restart) and picks
# "Skip checkpoint" (X) when it shows, through the keys file.
# Usage: failwatch.ps1 [-Seconds 120] [-Key X]   (prints what it did)
param([double]$Seconds = 120, [string]$Key = 'X')
$keys = "$env:LOCALAPPDATA\victory\keys.txt"
if (-not ('FailEye' -as [type])) {
    Add-Type -ReferencedAssemblies System.Drawing, System.Windows.Forms -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
public static class FailEye {
    // [dark share of the frame, red pixels in the title band, white pixels in the options box]
    public static double[] Look(int sx, int sy) {
        const int W = 1920, H = 1080, S = 4;
        using (var bmp = new Bitmap(W, H, PixelFormat.Format32bppArgb)) {
            using (var g = Graphics.FromImage(bmp)) g.CopyFromScreen(sx, sy, 0, 0, new Size(W, H));
            var data = bmp.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            var px = new int[W * H];
            Marshal.Copy(data.Scan0, px, 0, px.Length);
            bmp.UnlockBits(data);
            double dark = 0, all = 0, red = 0, white = 0;
            for (int y = 0; y < H; y += S)
                for (int x = 0; x < W; x += S) {
                    int c = px[y * W + x];
                    int R = (c >> 16) & 255, G = (c >> 8) & 255, B = c & 255;
                    all++;
                    if (R + G + B < 45) dark++;
                    if (y > 300 && y < 620 && x > 450 && x < 1480 && R > 180 && G < 90 && B < 100) red++;
                    if (y > 720 && y < 980 && x > 1300 && x < 1850 && R > 220 && G > 220 && B > 220) white++;
                }
            return new double[] { dark / all, red, white };
        }
    }
}
'@
}
Add-Type -AssemblyName System.Windows.Forms
$scr = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$t0 = Get-Date
while (((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
    $v = [FailEye]::Look($scr.Bounds.X, $scr.Bounds.Y)
    # The red FAILED/WASTED title (on a dark or a red-tinted picture), then
    # the options (Retry / Skip / Restart, white, lower right) on black:
    # press the key only once the options are up, else it is not read.
    if ($v[1] -gt 3000) {
        $t1 = Get-Date
        while (((Get-Date) - $t1).TotalSeconds -lt 25) {
            $v = [FailEye]::Look($scr.Bounds.X, $scr.Bounds.Y)
            if ($v[0] -gt 0.6 -and $v[2] -gt 150) { break }
            Start-Sleep -Milliseconds 300
        }
        Start-Sleep -Milliseconds 600
        [IO.File]::WriteAllText($keys, $Key)
        Start-Sleep -Milliseconds 400
        [IO.File]::WriteAllText($keys, '')
        "fail menu seen after $([int]((Get-Date) - $t0).TotalSeconds) s (dark $([math]::Round($v[0],2)) red $($v[1]) white $($v[2])): pressed $Key"
        return
    }
    Start-Sleep -Milliseconds 400
}
"no fail menu in $Seconds s"
