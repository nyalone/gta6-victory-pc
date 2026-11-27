# Fights through the keys file: lock on with LT (the title's aim assist
# picks the nearest enemy), fire bursts with RT, let go and lock on again
# so the next enemy is picked once one goes down. Optional cover (RB) first.
# Usage: combat.ps1 [-Seconds 20] [-Cover] [-Move '']   (-Move 'A' strafes while firing)
param([double]$Seconds = 20, [switch]$Cover, [string]$Move = '')
$keys = "$env:LOCALAPPDATA\victory\keys.txt"
function Hold([string]$k, [int]$ms) { [IO.File]::WriteAllText($keys, $k); Start-Sleep -Milliseconds $ms }
$t0 = Get-Date
try {
    if ($Cover) { Hold 'E' 300; Hold '' 600 }
    while (((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
        $m = if ($Move) { " $Move" } else { '' }
        Hold "Z$m" 700                 # lock on
        for ($i = 0; $i -lt 5; $i++) {
            Hold "Z C$m" 250           # shot
            Hold "Z$m" 250
        }
        Hold '' 300                    # let go: next lock picks a new target
    }
} finally {
    [IO.File]::WriteAllText($keys, '')
}
"fought $([int]((Get-Date) - $t0).TotalSeconds) s"
