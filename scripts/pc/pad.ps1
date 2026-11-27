# Drives the game without the keyboard or focus: holds keys through the
# file VICTORY_KEYS_FILE names (the game reads it every 30 ms).
# Keys: W A S D (move), I J K L (camera), Enter=A, Back=B, X, Y, Q/E=LB/RB,
# Z/C=LT/RT, Esc=Menu, Tab=View, Up/Down/Left/Right=d-pad.
# Usage: pad.ps1 -Keys 'W' -Seconds 3        hold W for 3 s
#        pad.ps1 -Keys 'Z X' -Seconds 0.5    hold LT and X together
#        pad.ps1 -Steps 'W:4;Enter:0.4;_:2'  a sequence (_ = nothing held)
param([string]$Keys = '', [double]$Seconds = 0.5, [string]$Steps = '')
$file = "$env:LOCALAPPDATA\victory\keys.txt"
function Set-Held([string]$k) { [IO.File]::WriteAllText($file, $k) }
try {
    if ($Steps) {
        foreach ($step in $Steps.Split(';')) {
            $k, $s = $step.Split(':')
            Set-Held ($(if ($k.Trim() -eq '_') { '' } else { $k.Trim() }))
            Start-Sleep -Milliseconds ([int]([double]$s * 1000))
        }
    } else {
        Set-Held $Keys
        Start-Sleep -Milliseconds ([int]($Seconds * 1000))
    }
} finally {
    Set-Held ''
}
