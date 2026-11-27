# Plays the title with this PC's settings (common.ps1), on the second monitor
# without taking the focus from the first (screen2.ps1), with the numbers
# panel on the picture. The log goes to %LOCALAPPDATA%\victory\logs.
# The game's volume is set to -Volume (0 to 1; 0.2) in the Windows mixer once
# its sound starts.
# -RayTracing: ray-traced lighting on (about half the frame rate).
# Usage: play.ps1 [-More @{ VICTORY_X = '1' }] [-MainScreen] [-Volume 0.2] [-RayTracing]
param([hashtable]$More = @{}, [switch]$MainScreen, [double]$Volume = 0.2, [switch]$RayTracing)
. "$PSScriptRoot\common.ps1"
if (-not $GameExe) { throw 'Set VICTORY_GAME_DIR or [paths].game_dir in victory.toml to your copy of the title.' }
$settings = [ordered]@{}; foreach ($k in $PlaySettings.Keys) { $settings[$k] = $PlaySettings[$k] }
if ($RayTracing) { $settings['VICTORY_BVH_BUILDER'] = '1'; $settings['VICTORY_AMBIENT_RT'] = '1.0,2.5,1.0' }
foreach ($k in $More.Keys) { $settings[$k] = $More[$k] }
Use-Settings $settings
if (-not $MainScreen) { . "$PSScriptRoot\screen2.ps1" }
$log = "$Work\logs\play-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
Start-Process powershell -WindowStyle Hidden -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "$PSScriptRoot\volume.ps1", '-Level', "$Volume", '-Wait', '600'
Set-Location $RepoRoot   # victory.toml (the cache folder) is read here
& $VictoryExe run $GameExe --execute *>&1 | ForEach-Object { "$_" } | Tee-Object -FilePath $log | Out-Null
"exit: $LASTEXITCODE  log: $log"
