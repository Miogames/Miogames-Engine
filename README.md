# Miogames Engine

Windows x64 custom D3D12 compatibility runtime and Vice Nights desktop launcher. Source snapshot of 14 December 2026. Primary development machine uses a Ryzen 5 8400F, RTX 3060 12 GB and 16 GB of system memory.

## What is included

- Rust engine with shader translation, direct mesh dispatch dimensions, command list iteration without intermediate vectors, and pooled buffer recovery after temporary allocation failures.
- Miogames WPF launcher with graphics profiles, optional traffic and crowd tuning, low-motion background, preflight checks, separate mod save paths and automatic launcher exit when the game window appears.
- Optional frame generation configuration. The counter reports engine FPS. Displayed frames and native performance differ. There is no guaranteed frame rate.

No game package, saves, cache, personal settings, logs, SDK DLLs, mods or compiled launcher are distributed. Use only content you have permission to run. The launcher starts without a game path. Select your own executable with Browse.

## Build on Windows

Use Visual Studio C++ Build Tools, the Windows SDK including DXC, the Rust toolchain in rust-toolchain.toml, Windows PowerShell 5.1 and .NET Framework 4.x. Run from the project root in Developer PowerShell. This launcher targets the original E: layout. Use a fresh installation or back up your existing runtime before copying anything. Keep the compiler output in the default target directory.

    cargo build --locked --release -p larp --bin vodka
    cargo test --locked -p larp-gpu --lib -- sendprep:: mesh_dispatch_dimensions heaps::
    powershell.exe -NoProfile -File .\miogames\Build-Launcher.ps1
    $rt = 'E:\Neptune-Custom\runtime'
    Copy-Item .\target\release\vodka.exe $rt
    Copy-Item .\target\shader-replace "$rt\shader-replace-055" -Recurse
    & "$rt\vodka.exe" --help

Provide D3D12 Agility, SDL3 and DLSS in the runtime directory. Review scripts/get-runtimes.ps1 before explicitly requesting downloads from the vendors. For the normal path use only D3D12, DLSS and SDL3. Keep the launcher beside its source folder. Run miogames\Miogames.exe, select Browse and use Check setup. The System page contains original deployment path examples. The separate launcher/ directory belongs to upstream VODKA.

MFG is off by default. RTX 30-series support relies on an unofficial unsigned third-party mod. The optional hashes and expected layout are in miogames/source/FrameGen.ps1. Menyoo and ViceHook are likewise optional and verified separately. Do not substitute unknown binaries or disable signature checks. Saves stay outside this checkout.

## Provenance and license

Based on [VODKA](https://github.com/skuza-oss/vodka) 0.5.5 plus selected later fixes. See [upstream documentation and credits](UPSTREAM.md), [GPL-3.0-or-later](LICENSE), third-party notices and [shader notes](shaders/replace/README.md). This project is independent of the title publisher and upstream projects.

Additional references and adaptations include [LarpCity](https://github.com/larpcity/larp), [Legend](https://github.com/fixafail/Legend/commit/ef1bfef59dc86a151f11b2dd05fe45f346fc1965), [GIMZZY](https://git.gtahub.st/gimzzy/GimzzyLarp/commit/5966f3b026b41a7f02d60e5a8496ba73a9eb17a0), [DarlingLucia heap recovery](https://github.com/Praisser/DarlingLucia/blob/4bf735ee6e7456a7d9f1613556405b33f7239ceb/crates/larp-gpu/src/heaps.rs), [DarlingLucia submission work](https://github.com/Praisser/DarlingLucia/commit/25e83af65c21b4e362614267caa56d29207aa32a) and [larpiest mesh dispatch](https://github.com/dagorhir-larpiest/dagorhir/commit/397551cad9dd76be716d436ebe8d8ca09efd4c48). Credit to their authors and contributors, including montesbelosent-cloud, Hoernchen and owsware.
