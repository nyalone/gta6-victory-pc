# Shared by the scripts here (dot-source it): where things are, and the
# settings the RX 9070 XT / Ryzen 7 9800X3D PC plays with.
#
# $RepoRoot  this repository
# $VictoryExe  the build (VICTORY_EXE, else target\diag\victory.exe:
#            cargo build --locked --profile diag -p victory --features diagnostics)
# $GameExe   your own copy of the title (VICTORY_GAME_DIR, else
#            [paths].game_dir in victory.toml)
# $Work      %LOCALAPPDATA%\victory: the keys file, logs, pictures, bench saves
$RepoRoot = (Resolve-Path "$PSScriptRoot\..\..").Path
$VictoryExe = if ($env:VICTORY_EXE) { $env:VICTORY_EXE } else { Join-Path $RepoRoot 'target\diag\victory.exe' }
$GameDir = $env:VICTORY_GAME_DIR
if (-not $GameDir -and (Test-Path "$RepoRoot\victory.toml")) {
    $m = Select-String -Path "$RepoRoot\victory.toml" -Pattern "^\s*game_dir\s*=\s*['""](.+?)['""]" | Select-Object -First 1
    if ($m) { $GameDir = $m.Matches[0].Groups[1].Value }
}
$GameExe = if ($GameDir) { Join-Path $GameDir 'game_scarlett_master.exe' } else { $null }
$Work = "$env:LOCALAPPDATA\victory"
New-Item -ItemType Directory -Force "$Work\logs" | Out-Null

# The faster ways and renderer patches of the fork, ray tracing on, and what
# this card needs. Series X profile at 1080p output.
$PlaySettings = [ordered]@{
    VICTORY_TEXTURE_NO_WAIT = '1'; VICTORY_RELAY = '2'; VICTORY_WIDE_BACK = '1'; VICTORY_CARD_REHASH_RUNS = '1'
    VICTORY_JOIN_COPIES = '1'; VICTORY_INDIRECT_WINDOW = '1'; VICTORY_RELAY_COPY = '1'; VICTORY_CARD_STEPS = '2'
    VICTORY_INDIRECT_BATCH = '2'; VICTORY_MAP_THREADS = '1'; VICTORY_TITLE_PRIORITIES = '0'; VICTORY_CARD_AWAKE = '1'
    VICTORY_SHOW_AFTER = '1'; VICTORY_D3D12_DRED = 'light'
    VICTORY_THIN = '1'; VICTORY_JOIN_PARTS = '8'; VICTORY_UPLOAD_AHEAD = '1'
    VICTORY_PORT_CONSTANTS = '1'; VICTORY_PORT_DESCRIPTORS = '1'; VICTORY_PORT_CBV = '1'
    VICTORY_PORT_GUARD = '1'; VICTORY_PORT_JOURNAL = '1'
    # In-place indirect commands clamped one pass a run, not a pass each with
    # a full GPU wait before and after: 1,098 passes a frame became 138, the
    # GPU 49.9 -> 36.6 ms and boat driving 52.8 -> 48.3 ms (runs s1/b1).
    VICTORY_PORT_CONSTANTS_ORDER_BATCH = '1'
    # RX 9070 XT (RDNA 4): without the clean-up pass that makes AMD's shader
    # compiler fault at amdxc64.dll+0x861b9f. Part of the translation's key:
    # run `victory shaders <game dir>` and `victory warm` with it set.
    VICTORY_SHADER_OPT = '59'
    # Exact raw twins (fork #437) remove the device on this card (an unaligned
    # raw view: D3D12 asks 16 bytes): off.
    VICTORY_TWIN_EXACT = '0'
    # Ray tracing on: without it the lighting resolve never runs and trees,
    # white cloth and water come out magenta on RDNA 4 (avatarmanz #71).
    VICTORY_BVH_BUILDER = '1'
    # The traced indirect light kept in a band around the stand-in's estimate:
    # no black rooms, no flicker. Brighter than the fork's 0.7,1.5 at 0.8.
    VICTORY_AMBIENT = '1.0'
    VICTORY_AMBIENT_RT = '1.0,2.5,1.0'
    VICTORY_OUTPUT = '1920x1080'
    # The numbers panel (fps, frame time, GPU, VRAM, RAM) on the picture.
    VICTORY_PANEL = '1'
}

function Use-Settings([System.Collections.IDictionary]$Settings) {
    Get-ChildItem Env:VICTORY_* | Where-Object { $_.Name -notin 'VICTORY_EXE', 'VICTORY_GAME_DIR', 'VICTORY_CONFIG', 'VICTORY_CACHE_DIR', 'VICTORY_DATA_DIR' } |
        ForEach-Object { Remove-Item "Env:$($_.Name)" }
    foreach ($k in $Settings.Keys) { if ($Settings[$k] -ne '') { Set-Item "env:$k" $Settings[$k] } }
}
