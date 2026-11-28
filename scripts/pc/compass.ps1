# Walks (or swims) toward a compass direction: reads the minimap's N marker
# (the minimap turns with the camera, so its angle is north's bearing from
# where the camera looks) and holds the left stick toward -Heading degrees
# (0 north, 90 east, 180 south, 270 west), part-way stick values through the
# keys file. -Extra: more keys to hold (e.g. 'E' to dive while swimming).
# -StopOnText: stop when the objective text at the bottom goes away.
# Usage: compass.ps1 -Heading 270 [-Seconds 10] [-Extra ''] [-StopOnText]
param([double]$Heading = 270, [double]$Seconds = 10, [string]$Extra = '', [double]$Push = 1.0, [switch]$StopOnText)
$V = "$env:LOCALAPPDATA\victory"
$keys = "$V\keys.txt"
$pattern = "(?s)-TypeDefinition @'\r?\n(.*?)\r?\n'@"
if (-not ('HudEye' -as [type])) {
    $src = Get-Content (Join-Path $PSScriptRoot 'autopilot.ps1') -Raw
    $code = [regex]::Match($src, $pattern).Groups[1].Value -replace 'public static class RouteEye\d+', 'public static class HudEye'
    Add-Type -ReferencedAssemblies System.Drawing, System.Windows.Forms -TypeDefinition $code
}
if ($StopOnText -and -not ('TextBand' -as [type])) {
    $src = Get-Content (Join-Path $PSScriptRoot 'probe.ps1') -Raw
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition ([regex]::Match($src, $pattern).Groups[1].Value)
}
Add-Type -AssemblyName System.Windows.Forms
$scr = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
$sx = $scr.Bounds.X; $sy = $scr.Bounds.Y
$inv = [Globalization.CultureInfo]::InvariantCulture
$t0 = Get-Date; $last = [double]::NaN
$base = $(if ($StopOnText) { [TextBand]::Count($sx, $sy) } else { 0 })
try {
    while (((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
        $north = [HudEye]::North($sx, $sy, 397, 891, 113, 664, 683, 970, 18)
        if (-not [double]::IsNaN($north)) { $last = $north }
        if ([double]::IsNaN($last)) {
            [IO.File]::WriteAllText($keys, ("LY=0.3 $Extra").Trim()); Start-Sleep -Milliseconds 300; continue
        }
        $b = ($last + $Heading) * [math]::PI / 180   # bearing of the heading from the camera's forward
        $lx = [math]::Sin($b) * $Push; $ly = [math]::Cos($b) * $Push
        [IO.File]::WriteAllText($keys, ("LX={0} LY={1} {2}" -f $lx.ToString('0.00', $inv), $ly.ToString('0.00', $inv), $Extra).Trim())
        Start-Sleep -Milliseconds 250
        if ($StopOnText -and [TextBand]::Count($sx, $sy) -lt $base * 0.3) { "text gone"; break }
    }
} finally { [IO.File]::WriteAllText($keys, '') }
"north last seen at $last"
