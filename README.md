# Miogames Engine · Vice Nights

**A Windows x64 Direct3D 12 compatibility runtime and a custom desktop launcher.** Tune rendering, traffic, crowds and memory use in one place. The launcher closes automatically when the game window opens.

[Features](#features) · [Profiles](#profiles) · [Build](#build-on-windows) · [First launch](#first-launch) · [Troubleshooting](#troubleshooting) · [Credits](#provenance-and-license)

> **Source release · 14 December 2026.** Build the software locally and provide your own legally authorized game files. This repository includes no game package, keys, personal saves, compiled executables, runtime DLLs or mods.

## Features

| Area | Controls and behavior |
| --- | --- |
| Vice Nights desktop | Sunset skyline with moving traffic and birds. Pause the scene manually or let it pause when the launcher loses focus. |
| Graphics | 720p, 1080p or 1440p output, borderless or windowed mode, DLSS Performance, Balanced or Quality, and 30, 40 or 60 FPS targets. |
| World detail | Independent draw distance, crowd and traffic settings. Density adjustments depend on game version. |
| Image quality | Full texture detail or one to two mip levels lower. RCAS and CAS sharpening with strength up to 50%. |
| Latency and motion | NVIDIA Reflex, optional Boost and optional 2×, 3× or 4× frame generation requests. Availability depends on the hardware, driver and installed components. |
| Saves and input | Controller support, save snapshots and restore controls. Optional Menyoo sessions use a separate story save. |
| Diagnostics | Check available RAM, virtual memory, disk space and runtime files. Review session logs for frame times, draw counts and memory samples. |

### Engine changes

- Translate shaders, load replacement HLSL compiled by DXC and reuse cached pipelines.
- Iterate command lists without allocating an intermediate vector per list. Preserve submission order and dependency checks.
- Forward all three dimensions of valid direct mesh dispatches. Indirect mesh dispatch support remains limited.
- Retry pooled buffer growth after temporary memory shortages. Reuse cleared CPU mip buffers within a bounded pool.
- Handle a known MFG shutdown fault after the game window closes. The launcher checks the previous session on the next start.

## Profiles

The primary test PC uses an RTX 3060 12 GB, a Ryzen 5 8400F and 16 GB RAM. On similar hardware, start with **Adaptive**, 1080p and frame generation off. All four presets start at a 30 FPS target.

| Home preset | DLSS | World settings |
| --- | --- | --- |
| Adaptive | Performance | Starts with reduced detail and adjusts during sustained load |
| Performance | Performance | Fixed reduced detail with conservative memory settings |
| Balanced | Balanced | Standard world detail |
| Cinematic | Quality | Standard world detail and a higher internal rendering resolution |

In **Tuning**, choose **Lighter city** to preview 60% draw distance, 50% crowds and 50% traffic. **Sharper DLSS** previews RCAS at 20%. Click **Save tuning** to apply. Manual city settings switch Adaptive to fixed Performance. **Reset tuning** followed by **Save tuning** clears the overrides.

## Build on Windows

Use Visual Studio C++ Build Tools, the Windows SDK with DXC, the [pinned Rust toolchain](rust-toolchain.toml), Windows PowerShell 5.1 and .NET Framework 4.x. Run from the project root in Developer PowerShell with the default Cargo target directory.

**Drive layout** — The current launcher uses `E:\Neptune-Custom` for runtime data. If you have no E: drive, adapt the paths in the [launcher](miogames/source/Miogames.ps1), [bootstrap](miogames/source/Bootstrap.cs) and [build script](miogames/Build-Launcher.ps1) first.

~~~powershell
cargo build --locked --release -p larp --bin vodka
cargo test --locked -p larp-gpu --lib -- sendprep:: mesh_dispatch_dimensions heaps::
powershell.exe -NoProfile -File .\miogames\Build-Launcher.ps1
~~~

For a fresh installation, copy the outputs to the runtime directory. Back up existing installations before upgrading.

~~~powershell
$rt = 'E:\Neptune-Custom\runtime'
if ((Test-Path "$rt\vodka.exe") -or (Test-Path "$rt\shader-replace-055")) {
    throw 'Existing installation found. Back it up before replacing files.'
}
Copy-Item .\target\release\vodka.exe $rt
Copy-Item .\target\shader-replace "$rt\shader-replace-055" -Recurse
~~~

Review the [runtime download script](scripts/get-runtimes.ps1) first. The following command requests only D3D12 Agility, DLSS and SDL3 from their publishers. Omitting the component list requests additional downloads.

~~~powershell
.\scripts\get-runtimes.ps1 -Destination $rt -Components D3D12,DLSS,SDL3
& "$rt\vodka.exe" --help
powershell.exe -NoProfile -STA -File .\miogames\source\Miogames.ps1 -SelfTest
~~~

## First launch

1. Run `.\miogames\Miogames.exe`. Keep its `source` folder beside it. The separate `launcher/` directory contains the upstream VODKA launcher.
2. Select **Browse** and choose your local game executable. The published launcher starts with a blank game path.
3. Click **Check setup**. Menyoo is optional for normal Play.
4. Select **Adaptive** and **Play**. The first launch can take longer while shaders compile. Miogames closes once it detects the game window. Reopen it after play to inspect logs.

### Optional features

**Frame generation** starts off. On the RTX 3060 the MFG path relies on an unofficial unsigned third-party mod. The [file checks](miogames/source/FrameGen.ps1) expect Streamline and MFG-Unlocker under `miogames/FrameGen-1.7.3/` in separate `streamline/` and `mfg/` folders. A matching hash confirms file identity only. Use components you trust. MFG requests Reflex On. Start at 2× and disable it if latency, artifacts or crashes increase.

**Menyoo** uses separately supplied ViceHook and Menyoo files. The [launcher checks](miogames/source/Miogames.ps1) require matching versions and the expected data folder under `E:\Neptune-Custom\mods\MenyooVI`. Create a normal save first. The first modded launch copies existing progress into `menyoo-data`. Subsequent progress stays separate. Open the menu with **F3** or **RB + D-pad left**. Both Play buttons use the selected frame generation mode.

## Troubleshooting

- **Low FPS** — Compare the same route after warming the cache, with frame generation off. The engine counter measures rendered frames. Interpolated frames can improve displayed motion without speeding up the simulation. No frame rate is guaranteed.
- **Memory pressure** — Close unused apps, choose Performance or lower texture detail one level. Reducing resolution may have little effect in CPU-heavy scenes.
- **Launch failure** — Inspect the first error in Logs. Check runtime paths and optional component versions. Share only redacted excerpts.
- **Compatibility** — Windows x64 and NVIDIA are the primary target. Other GPUs, game versions and mod combinations may behave differently. Graphics artifacts and stutter can still occur.

## Provenance and license

Based on [VODKA](https://github.com/skuza-oss/vodka) 0.5.5 plus selected later fixes. See [upstream documentation and credits](UPSTREAM.md), [GPL-3.0-or-later](LICENSE), third-party notices and [shader notes](shaders/replace/README.md). This project is independent of the title publisher and upstream projects.

Additional references and adaptations include [LarpCity](https://github.com/larpcity/larp), [Legend](https://github.com/fixafail/Legend/commit/ef1bfef59dc86a151f11b2dd05fe45f346fc1965), [GIMZZY](https://git.gtahub.st/gimzzy/GimzzyLarp/commit/5966f3b026b41a7f02d60e5a8496ba73a9eb17a0), [DarlingLucia heap recovery](https://github.com/Praisser/DarlingLucia/blob/4bf735ee6e7456a7d9f1613556405b33f7239ceb/crates/larp-gpu/src/heaps.rs), [DarlingLucia submission work](https://github.com/Praisser/DarlingLucia/commit/25e83af65c21b4e362614267caa56d29207aa32a) and [larpiest mesh dispatch](https://github.com/dagorhir-larpiest/dagorhir/commit/397551cad9dd76be716d436ebe8d8ca09efd4c48). Credit to their authors and contributors, including montesbelosent-cloud, Hoernchen and owsware.
