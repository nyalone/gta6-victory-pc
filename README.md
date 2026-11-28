# GTA VI on PC (VIctory build for Radeon RX 9000)

A build of the VIctory compatibility layer that runs your own copy of the Xbox
Series release of GTA VI (1.0.2.1) natively on Windows, set up and tuned for
an **AMD Radeon RX 9070 XT** (RDNA 4) with a Ryzen 7 9800X3D and 64 GB of RAM.
It plays on a second monitor, with an fps panel on the picture, and can be
driven without keyboard focus (for automation).

**No game files are in this repository.** You need your own copy of the game.
Not affiliated with or endorsed by the game's developer or publisher.

## Requirements

- Windows 11, a CPU with AVX2, 64 GB of RAM (the game uses about 40 GB)
- A Direct3D 12 GPU with shader model 6.6 and mesh shaders, 16 GB of VRAM
  (tested on an RX 9070 XT, driver 32.0.32029)
- Rust (the toolchain in `rust-toolchain.toml` is picked up by itself) and the
  MSVC build tools
- Your own dump of the game: a folder with `game_scarlett_master.exe`

## Install

```powershell
git clone https://github.com/nyalone/gta6-victory-pc
cd gta6-victory-pc
cargo build --locked --release -p victory
.\setup.ps1 -GameDir "D:\Games\GTA"
```

`setup.ps1` writes `victory.toml` (your game folder), translates the game's
shaders and builds its pipelines once (about 20 minutes the first time; run it
again after every update).

## Play

```powershell
.\play.ps1
```

The game opens on the second monitor without taking the focus from the first
(`.\play.ps1 -MainScreen` for the main one), with ray tracing off and the
game's volume at 20% (`-RayTracing`, `-Volume 0.5`). A controller works; so does the
keyboard: WASD move, IJKL camera, Enter = A, Backspace = B, X, Y, Q/E =
LB/RB, Z/C = LT/RT, Esc = Menu, Tab = View (map), arrows = d-pad. The panel
in the corner shows fps, frame time, GPU, VRAM and RAM.

The game saves when a mission ends; closing it in the middle of one loses
that mission's progress.

## Settings

All settings live in [scripts/pc/common.ps1](scripts/pc/common.ps1). The ones
that matter on an RX 9070 XT:

| Setting | Why |
|---|---|
| `VICTORY_SHADER_OPT=59` | AMD's RDNA 4 shader compiler crashes (`amdxc64.dll+0x861b9f`) on shaders written with the full clean-up pass. Part of the shader cache key: run `setup.ps1` after changing it |
| `VICTORY_TWIN_EXACT=0` | Raw buffer views that do not start on 16 bytes remove the GPU device on this driver |
| `VICTORY_PORT_CONSTANTS_ORDER_BATCH=1` | Indirect commands clamped one pass per run instead of one pass each between two full GPU waits: the GPU's frame 49.9 -> 36.6 ms |
| `VICTORY_BVH_BUILDER=0`, `VICTORY_AMBIENT=1.0` | Ray tracing off; indirect light from an estimate of the frame. `-RayTracing` turns it on (with `VICTORY_AMBIENT_RT=1.0,2.5,1.0`: traced light kept between 1 and 2.5 times the estimate) at about half the frame rate |
| `VICTORY_OUTPUT=1920x1080` | 1080p output; the title renders at 1280x720 and upscales |

## Performance (RX 9070 XT, Ryzen 7 9800X3D, 1080p)

Frame times in the first boat mission, four-minute runs
(`scripts\pc\bench.ps1`), Series X profile:

| Scene | Ray tracing off (default) | Ray tracing on |
|---|---|---|
| Cutscenes | 32-35 ms (30 fps, the title's own cap) | |
| Driving the boat | 45-48 ms (21-22 fps) | 86-88 ms (11-12 fps) |

The same scene took 72 ms (ray tracing off) and 93-106 ms (on) at the start
of this build's work. The Series S profile measures the same here.

Where the rest of the frame goes, driving the boat: the CPU (8 cores) is
fully used by the title's threads and the layer's, and threads ready to run
wait for a core (a timeline shows 12 ms a frame of that); the GPU is busy
about 37 ms of each frame. The goal is 30 fps everywhere.

## What this build changes

- **Late gate**: a submission that reads constants the title writes after
  sending it no longer waits for every submission before it to finish. It is
  sent at once behind a GPU wait, and a thread copies those constants in when
  the work before it has run. Boat, ray tracing off: 72 -> 53.7 ms a frame.
- Large physical-memory allocations backed by 2 MiB sections (Windows walks
  a section's views for every large-page trade).
- The game's volume set in the Windows mixer ([scripts/pc/volume.ps1](scripts/pc/volume.ps1)).
- A view-table memory leak fixed: placed views no longer make a new table
  entry each time (stack garbage in their descriptions); a three-hour session
  had grown to 47 million entries (19 GB) and paged down to 2 fps.
- The ray-tracing shader that was skipped after a hung pipeline build
  (`CS_ScreenProbes_ActivateRays`) is built, so night foliage is no longer
  magenta.
- RDNA 4 compiler workarounds, settings and launcher for this card.
- `shader-info` can dump one shader (`VICTORY_DUMP=<hash>`) to compile it alone.
- Automation in [scripts/pc](scripts/pc/README.md): input through a file, a
  minimap autopilot, mission-fail skipping, benchmarks.
- The keys file takes part-way stick and trigger values (`LX=-0.4 RT=0.5`),
  so scripts steer cars and the camera gently at 15-20 fps; with the
  stop-and-go car driver and the camera-turning walker in scripts/pc, the
  first Jason mission (Gone Fishing) was played through to its save.
- The water light's tile lists take a slot a lane, right at any wave width:
  a host that runs a console wave as two 32-lane waves lost tiles and drew
  dark 16 x 16 blocks on open water (`VICTORY_WATER_TILE_SLOTS=0`: off). Kept
  on for every card; the blocks were not reproduced on this card in the
  boat-scene runs, so the gain here is unconfirmed.
- A texture a placed view aliases is held while its texels are copied: the
  title could free it in between (a copy from freed memory or from the next
  texture at that address). This was the patchwork of other textures' pieces
  on Cal's shirt in the boat cutscene: clean in 4 of 4 runs with the hold,
  against about one run in four without it (frame times unchanged).
- Views moved to the first level with tiles keep the title's minimum level
  of detail (it counts from the texture's level 0).

Technical notes on the layer, its switches and its renderer patches are in
[docs/base-notes.md](docs/base-notes.md) and [docs/architecture.md](docs/architecture.md).

## Credits

Built on [VIctory](https://github.com/Marvisak/VIctory) by Marvisak and its
contributors, and the community forks whose work is merged here (avatarmanz,
fxceless, DexNom, Belobug and others; their commits keep their authors). Full
list in [docs/base-notes.md](docs/base-notes.md#credits). The water tile-slot
idea is xss3009's (VIctory-NVIDIA forks), as hyphennn wrote it for
victory-fork; the alias pin follows CwWwWwW's fix (victory-fork #1336) and the
minimum-level fix victory-fork #1210. This build's changes were made with
[Claude Code](https://claude.com/claude-code).

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
