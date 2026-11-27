# Plays the title with this PC's settings (common.ps1), on the second monitor
# without taking the focus from the first (screen2.ps1), with the numbers
# panel on the picture. The log goes to %LOCALAPPDATA%\victory\logs.
# Usage: play.ps1 [-More @{ VICTORY_X = '1' }] [-MainScreen]
param([hashtable]$More = @{}, [switch]$MainScreen)
. "$PSScriptRoot\common.ps1"
if (-not $GameExe) { throw 'Set VICTORY_GAME_DIR or [paths].game_dir in victory.toml to your copy of the title.' }
$settings = [ordered]@{}; foreach ($k in $PlaySettings.Keys) { $settings[$k] = $PlaySettings[$k] }
foreach ($k in $More.Keys) { $settings[$k] = $More[$k] }
Use-Settings $settings
if (-not $MainScreen) { . "$PSScriptRoot\screen2.ps1" }
$log = "$Work\logs\play-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
Set-Location $RepoRoot   # victory.toml (the cache folder) is read here
& $VictoryExe run $GameExe --execute *>&1 | ForEach-Object { "$_" } | Tee-Object -FilePath $log | Out-Null
"exit: $LASTEXITCODE  log: $log"
