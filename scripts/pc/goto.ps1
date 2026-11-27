# On foot toward the pink objective blip, in short legs, with a burst of
# lock-on fire between legs when -Fight is given (enemies near the path).
# Usage: goto.ps1 [-Legs 6] [-Leg 8] [-Fight]
param([int]$Legs = 6, [double]$Leg = 8, [switch]$Fight, [double]$FightSeconds = 4, [int]$Outer = 330)
$r = "$env:LOCALAPPDATA\victory"
for ($i = 0; $i -lt $Legs; $i++) {
    & "$PSScriptRoot\autopilot.ps1" -Seconds $Leg -Foot -Throttle W -Left J -Right L -Reverse 'S' -StuckBelow 25 -Full 120 -Dead 12 -Outer $Outer -LostLimit 80 | Out-Null
    if ($Fight) { & "$PSScriptRoot\combat.ps1" -Seconds $FightSeconds | Out-Null }
}
"walked $Legs legs"
