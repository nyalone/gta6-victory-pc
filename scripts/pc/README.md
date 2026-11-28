# Playing on an RX 9070 XT + Ryzen 7 9800X3D

Scripts and settings used to run this fork on one PC: Radeon RX 9070 XT
16 GB (RDNA 4), Ryzen 7 9800X3D, 64 GB RAM, Windows 11. You need your own
copy of the title; nothing of the game is in this repository.

## Setup

1. Build: `cargo build --locked --profile diag -p victory --features diagnostics`
2. Copy `victory.example.toml` to `victory.toml` and set `[paths].game_dir`
   (or set `VICTORY_GAME_DIR`).
3. Translate the shaders and build the pipelines once per build, with the
   RDNA 4 setting the play script uses:
   ```powershell
   $env:VICTORY_SHADER_OPT = '59'
   target\diag\victory.exe shaders <game dir>
   target\diag\victory.exe warm
   ```
4. Play: `scripts\pc\play.ps1` (second monitor, no focus taken; `-MainScreen`
   for the main one; game volume 20%, `-Volume 0.5` for half). The numbers panel
   shows fps, frame time, GPU, VRAM and RAM.

## What differs from the fork on this card

- `VICTORY_SHADER_OPT=59`: AMD's RDNA 4 shader compiler faults
  (`amdxc64.dll+0x861b9f`) on programs written with the full clean-up.
- `VICTORY_TWIN_EXACT=0`: raw buffer views that do not begin on 16 bytes
  (fork #437) remove the device on this driver.
- Ray tracing on (`VICTORY_BVH_BUILDER=1`): without the title's lighting
  resolve, trees, white cloth and water come out magenta on RDNA 4.
- Brighter indirect light: `VICTORY_AMBIENT=1.0`,
  `VICTORY_AMBIENT_RT=1.0,2.5,1.0` (the traced light kept between 1 and 2.5
  times the stand-in's estimate).
- Fixes in the code of this branch:
  - The view table no longer grows without end: placed views' shapes leave
    out the description's stack-garbage words and use a wider record kind
    (a three-hour session had reached 47 million entries, 19 GB, and the
    machine paged down to 2 fps).
  - `shader-info` can dump one shader container (`VICTORY_DUMP=<hash>`) to
    compile it alone.

## Automation helpers

Driven through the keys file the build reads (`VICTORY_KEYS_FILE`, set by
`screen2.ps1`), so the game never needs the focus:

| Script | What it does |
|---|---|
| `pad.ps1 -Steps 'W:4;Enter:0.4;_:2'` | Hold keys for times (WASD move, IJKL camera, Enter=A, Back=B, X, Y, Q/E=LB/RB, Z/C=LT/RT, Esc=Menu, Tab=View, arrows=d-pad, F/H=stick clicks) |
| keys file axes | Besides keys, the file takes part-way stick and trigger values: `LX=-0.4 LY=1 RX=0.5 RY=0 LT=0.6 RT=0.5` (sticks -1 to 1, up and right positive; triggers 0 to 1). Keys push a stick all the way, which at 15-20 fps oversteers every car and swings the camera half round; part-way values walk in straight lines and steer gently |
| `stepdrive.ps1` | Car driver for low frame rates: each step snaps the camera behind the car (right stick click), reads the route's bearing off the minimap, drives a short burst with the stick part-way toward it, backs out or takes the game's RESET when stuck. Drove 0.9 mi of Key Lento streets in about 25 minutes, unattended |
| `footgo.ps1 [-Cyan]` | On foot: turns the camera toward the target, then walks straight; the in-world marker when it is in the picture, else the minimap blip; `-OffE`/`-OffN` aim at a point beside the blip |
| `compass.ps1 -Heading 270` | Walks a compass direction by the minimap's N marker (camera-proof); `-StopOnText` stops when the objective text goes |
| `servo.ps1` | Boats (and `-Foot` walking): steers at the blip or route, around land; stops on fail screens |
| `drive2.ps1`, `probe.ps1` | Continuous analog driver (boats); tries 16 directions until the objective text goes |
| `shot2.ps1` | Picture of the second monitor |
| `autopilot.ps1` | Follows the pink GPS route or a blip on the minimap (boats, cars, on foot); its heading reading is unreliable |
| `nav.ps1` | Experimental: drives to the nearest pink blip or along the route, around land read off the minimap (rays across +-80 degrees), backs out when stuck; `-Car` for roads. Collects the first boat package; still circles fast targets and jams in narrow channels |
| `drive.ps1` | Car driving in pulses for low frame rates |
| `goto.ps1`, `combat.ps1` | Walk to a blip, fight on the way |
| `failwatch.ps1` | Picks "Skip checkpoint" when a mission-failed menu shows |
| `waithud.ps1` | Waits until the HUD is back after a cutscene |
| `bench.ps1` | Fixed-time benchmark from a save template, median frame time |
| `volume.ps1 -Level 0.2` | The game's volume in the Windows mixer (kept by Windows for the program) |
