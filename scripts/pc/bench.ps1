# Benchmark of this build: a fresh copy of a save template (a folder under
# %LOCALAPPDATA%\victory holding a data folder, e.g. a copy of a play
# session's saves), Enter pressed through the menus, a fixed run time, then
# the median and p90 frame time of the samples in the world (more than 1,500
# draws), from the window's title every 2 s (logs\<name>.csv), and a picture
# of the second monitor. The settings are play.ps1's (common.ps1) and -Env's.
# Usage: bench.ps1 -Name a1 [-Seconds 300] [-Template bench-template-boat] [-SeriesX] [-Env @{...}]
param(
    [string]$Name = 'bench',
    [int]$Seconds = 300,
    [string]$Template = 'bench-template-boat',
    [switch]$SeriesX,
    [hashtable]$Env = @{},
    [string]$ExePath = '',
    [int]$ShotAt = 200        # a picture of monitor 2 at this second (logs\<name>.png)
)
. "$PSScriptRoot\common.ps1"
$exe = if ($ExePath) { $ExePath } else { $VictoryExe }
$data = "$Work\bench-data"
Get-Process victory -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep 2
Remove-Item $data -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item "$Work\$Template" $data -Recurse
# Only what this run sets: play.ps1's settings, the bench's own, -Env.
$settings = [ordered]@{}; foreach ($k in $PlaySettings.Keys) { $settings[$k] = $PlaySettings[$k] }
$settings.VICTORY_DATA_DIR = $data
$settings.VICTORY_KEYS = '9:Enter,12:Enter,15:Enter,18:Enter,24:Enter,30:Enter,36:Enter,44:Enter,52:Enter,60:Enter,70:Enter'
foreach ($k in $Env.Keys) { $settings[$k] = $Env[$k] }
Use-Settings $settings
. "$PSScriptRoot\screen2.ps1"
$log = "$Work\logs\$Name.log"
$args2 = @('run', $GameExe, '--execute')
if (-not $SeriesX) { $args2 += @('--console', 'series-s') }
Set-Location $RepoRoot   # victory.toml (the cache folder) is read here
$p = Start-Process -FilePath $exe -ArgumentList $args2 -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru -WindowStyle Hidden
$t0 = Get-Date
# The window's title says "<n> fps <ms> ms/frame <draws> draws/frame":
# one sample every 2 s into <name>.csv (seconds, ms a frame, draws).
$csv = "$Work\logs\$Name.csv"
"t,ms,draws" | Set-Content $csv
$shot = $false
$world = $false
$tries = 0
while (-not $p.HasExited -and ((Get-Date) - $t0).TotalSeconds -lt $Seconds) {
    Start-Sleep 2
    if (-not $shot -and ((Get-Date) - $t0).TotalSeconds -ge $ShotAt) {
        & "$PSScriptRoot\shot2.ps1" -Out "$Work\logs\$Name.png" | Out-Null
        $shot = $true
    }
    $title = (Get-Process -Id $p.Id -ErrorAction SilentlyContinue).MainWindowTitle
    if ($title -match '([\d.]+) ms/frame (\d+) draws') {
        "{0:n0},{1},{2}" -f ((Get-Date) - $t0).TotalSeconds, $Matches[1], $Matches[2] | Add-Content $csv
        # Menus (few draws) until the world has been seen: Enter now and
        # then (the scripted presses alone came too early when the title
        # loaded slowly), every other time Down first (a button not in focus).
        if ([int]$Matches[2] -gt 1500) { $world = $true }
        $el = ((Get-Date) - $t0).TotalSeconds
        if (-not $world -and $el -gt 20 -and $el -lt 180 -and [int]$Matches[2] -lt 200 -and $env:VICTORY_KEYS_FILE) {
            $k = if (($tries++ % 2) -eq 0) { 'Enter' } else { 'Down' }
            [IO.File]::WriteAllText($env:VICTORY_KEYS_FILE, $k); Start-Sleep -Milliseconds 400
            [IO.File]::WriteAllText($env:VICTORY_KEYS_FILE, '')
        }
    }
}
if ($env:VICTORY_KEYS_FILE) { [IO.File]::WriteAllText($env:VICTORY_KEYS_FILE, '') }
$crashed = $p.HasExited
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force }
Start-Sleep 1
# Busy samples (more than 1,500 draws: the world, not menus or loading).
$rows = Import-Csv $csv | Where-Object { [int]$_.draws -gt 1500 } | ForEach-Object { [double]$_.ms } | Sort-Object
$med = if ($rows) { $rows[[int]($rows.Count / 2)] } else { 0 }
$p90 = if ($rows) { $rows[[int]($rows.Count * 0.9)] } else { 0 }
"run ${Name}: $(if ($crashed) { "EXITED EARLY after $([int]((Get-Date)-$t0).TotalSeconds) s (exit $($p.ExitCode))" } else { "ran $Seconds s" }); world samples $($rows.Count): median $med ms, p90 $p90 ms"
