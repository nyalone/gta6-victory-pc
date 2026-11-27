# Plays the game with this build's settings. See README.md.
# Usage: .\play.ps1 [-MainScreen] [-More @{ VICTORY_X = '1' }]
param([hashtable]$More = @{}, [switch]$MainScreen)
& "$PSScriptRoot\scripts\pc\play.ps1" -More $More -MainScreen:$MainScreen
