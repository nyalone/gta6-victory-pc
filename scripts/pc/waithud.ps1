# Waits until the game's HUD is back (the minimap's player arrow or N marker
# is seen on the second monitor), e.g. after a cutscene, or the time runs out.
# Usage: waithud.ps1 [-Seconds 120]   prints how long it waited
param([double]$Seconds = 120)
$src = Get-Content "$PSScriptRoot\autopilot.ps1" -Raw
if (-not ('HudEye' -as [type])) {
    $code = [regex]::Match($src, "(?s)-TypeDefinition @'\r?\n(.*?)\r?\n'@").Groups[1].Value -replace 'public static class RouteEye\d+', 'public static class HudEye'
    Add-Type -ReferencedAssemblies System.Drawing, System.Windows.Forms -TypeDefinition $code
}
Add-Type -AssemblyName System.Windows.Forms
$scr = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$sx = $scr.Bounds.X; $sy = $scr.Bounds.Y
$t0 = Get-Date
$seen = 0
while (((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
    $m = [HudEye]::Measure($sx, $sy, 397, 891, 36, 170)
    $n = [HudEye]::North($sx, $sy, 397, 891, 113, 664, 683, 970, 18)
    if (-not [double]::IsNaN($m[0]) -or -not [double]::IsNaN($n)) { $seen++ } else { $seen = 0 }
    if ($seen -ge 3) { "hud back after $([int]((Get-Date) - $t0).TotalSeconds) s"; return }
    Start-Sleep -Milliseconds 700
}
"no hud in $Seconds s"
