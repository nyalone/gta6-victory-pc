# One-time setup after building (and again after every update): points the
# build at your copy of the game, translates its shaders and builds the
# pipelines, with the settings play.ps1 uses. See README.md.
# Usage: .\setup.ps1 -GameDir <folder with game_scarlett_master.exe>
param([string]$GameDir = '')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
if (-not (Test-Path victory.toml)) {
    if (-not $GameDir) { throw 'First run: .\setup.ps1 -GameDir <folder with game_scarlett_master.exe>' }
    if (-not (Test-Path (Join-Path $GameDir 'game_scarlett_master.exe'))) { throw "No game_scarlett_master.exe in $GameDir" }
    "[paths]`ngame_dir = '$GameDir'`ntest_titles = []" | Set-Content victory.toml -Encoding utf8
    'wrote victory.toml'
}
. "$PSScriptRoot\scripts\pc\common.ps1"
if (-not (Test-Path $VictoryExe)) {
    'building (first time: about 20 minutes)'
    cargo build --locked --profile diag -p victory --features diagnostics
}
Use-Settings $PlaySettings
'translating shaders (a few minutes)'
& $VictoryExe shaders $GameDir
'building pipelines (first time: about 15 minutes)'
& $VictoryExe warm
'done: .\play.ps1'
