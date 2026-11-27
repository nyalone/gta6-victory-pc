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
cargo build --locked --profile diag -p victory --features diagnostics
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
(`.\play.ps1 -MainScreen` for the main one). A controller works; so does the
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
| `VICTORY_BVH_BUILDER=1` | Ray-traced lighting on |
| `VICTORY_AMBIENT=1.0`, `VICTORY_AMBIENT_RT=1.0,2.5,1.0` | Indirect light kept between 1 and 2.5 times an estimate from the frame: no black rooms, no flicker |
| `VICTORY_OUTPUT=1920x1080` | The game renders at 1080p |

`.\play.ps1 -More @{ VICTORY_BVH_BUILDER = '0' }` turns ray tracing off:
about a third faster, with the indirect light from the estimate alone.

## Performance (RX 9070 XT, Ryzen 7 9800X3D, 1080p)

Median frame time in the world, five-minute runs (`scripts\pc\bench.ps1`):

| Scene | Ray tracing on | Ray tracing off |
|---|---|---|
| Opening (prison) | 100 ms (10 fps) | 67 ms (15 fps) |
| First boat mission | 93-106 ms (9-11 fps) | 66-72 ms (14-15 fps) |
| Town at night | about 150 ms (6-7 fps) | |

Rendering at 720p instead of 1080p is barely faster: most of each frame is
spent on the CPU, preparing and submitting the game's GPU work, not on the GPU
itself. That is what is being worked on; the goal is 30 fps everywhere.

## What this build changes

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

Technical notes on the layer, its switches and its renderer patches are in
[docs/base-notes.md](docs/base-notes.md) and [docs/architecture.md](docs/architecture.md).

## Credits

Built on [VIctory](https://github.com/Marvisak/VIctory) by Marvisak and its
contributors, and the community forks whose work is merged here (avatarmanz,
fxceless, DexNom, Belobug and others; their commits keep their authors). Full
list in [docs/base-notes.md](docs/base-notes.md#credits). This build's
changes were made with [Claude Code](https://claude.com/claude-code).

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
