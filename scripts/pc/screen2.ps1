# Dot-source before launching VIctory: the game window goes to the
# secondary monitor's work area and is shown without taking the focus
# (the user works on the primary monitor meanwhile).
Add-Type -AssemblyName System.Windows.Forms
$second = [System.Windows.Forms.Screen]::AllScreens | Where-Object { -not $_.Primary } | Select-Object -First 1
if ($second) {
    $w = $second.WorkingArea
    $env:VICTORY_WINDOW_AREA = "$($w.X),$($w.Y),$($w.Width),$($w.Height)"
} else {
    Remove-Item Env:VICTORY_WINDOW_AREA -ErrorAction SilentlyContinue
}
$env:VICTORY_WINDOW_NO_ACTIVATE = '1'
# Input without focus: pad.ps1 writes the keys to hold here.
$env:VICTORY_KEYS_FILE = "$env:LOCALAPPDATA\victory\keys.txt"
[IO.File]::WriteAllText($env:VICTORY_KEYS_FILE, '')
