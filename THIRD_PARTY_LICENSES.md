# Third-Party Licenses & Redistribution Audit

Arrack itself is licensed under the **GNU General Public License v3.0** (see [LICENSE](LICENSE)).
This document tracks every upstream open-source component used, patched, or fetched by Arrack and its obligations for public binary redistribution (Phase 5 / `v0.5.0-beta`).

## Included / Patched Upstream Components

| Component | Upstream Source | License | How Arrack Uses It | Redistribution Obligation |
|---|---|---|---|---|
| **Wine 11.23** | [winehq.org](https://www.winehq.org/) (`deps/wine-11.23.tar.xz`) | **LGPL-2.1-or-later** ([LICENSES/LGPL-2.1.txt](LICENSES/LGPL-2.1.txt)) | Core Windows compatibility runtime (`engine/run`, `engine/patched`, `engine/dx12`) with Arrack patches in `patches/wine-11.23-*.patch`; `direct-syscall` is a one-line fix taken from upstream Wine | Include LGPL-2.1 license text and provide corresponding source (tarball + patches) for any distributed Wine binaries |
| **CrossOver 26.2.0 (`winemac.drv` hunks)** | CodeWeavers `crossover-sources-26.2.0.tar.gz` | **LGPL-2.1-or-later** ([LICENSES/LGPL-2.1.txt](LICENSES/LGPL-2.1.txt)) | Adapted into `patches/wine-11.23-winemac-crossover.patch` (fullscreen permission-dialog uncapture and prefix-scoped external quit) | Keep LGPL-2.1-or-later notice and ship matching patch/source alongside any binary `winemac.so` |
| **DXMT v0.81** | [3Shain/dxmt](https://github.com/3Shain/dxmt) | **MIT** | Direct3D 11-to-Metal translation layer (`patches/dxmt-0.81-split-tessellation.patch`, experimental `patches/dxmt-0.81-dx12.patch`) | Preserve copyright and MIT permission notice in binary distributions |
| **LLVM 15.0.7** | [llvm/llvm-project](https://github.com/llvm/llvm-project) | **Apache-2.0 with LLVM-exception** | Linked into `winemetal.so`, the Mac half of DXMT (`bin/build-dxmt-mac`), as in DXMT's own release | Include the license text when distributing the binary |
| **Proton `lsteamclient` (bridge)** | [ValveSoftware/Proton](https://github.com/ValveSoftware/Proton) | **BSD-3-Clause / MIT / LGPL-2.1** (per-file) | `lsteamclient/` bridge architecture connecting Windows SteamAPI calls to native macOS `steamclient.dylib` | Retain upstream copyright notices and license headers |
| **Proton `steam_helper`** | [ValveSoftware/Proton](https://github.com/ValveSoftware/Proton) | **BSD-3-Clause** (Valve) | `winsteam/steam.c` follows its behaviour, including the answer to Steam's startup wrapper | Retain Valve's copyright notice and the BSD-3-Clause text |
| **VeriSign Class 3 Public Primary CA G5** | Public root certificate | Public certificate, no software license | `winsteam/verisign-g5.h`; added to each game's own Windows certificate store so older genuine `steam_api` signatures check out. The Mac's trust settings aren't changed | None known |
| **FreeType** | [freetype.org](https://freetype.org/) | **FTL / GPL-2.0-or-later** | Font rendering for Wine (`bin/build-patched`) | Include FreeType credit/license notice when bundling binaries |
| **LLVM-MinGW** | [mstorsjo/llvm-mingw](https://github.com/mstorsjo/llvm-mingw) | **ISC / Apache-2.0 with LLVM-exception** | Build-time cross-compiler for PE/DLL components (`winsteam/`, tests); not shipped to end users | Build-time only; retain runtime lib notices if any runtime DLLs are bundled |

## Excluded / Never Bundled

- **Steam client files & `steamclient.dylib`:** Owned by Valve; not in this repository, never modified on disk. `bin/fetch-steamclient` downloads `steamclient.dll` and `steamclient64.dll` from Valve to your Mac during setup. Don't include them in binary releases.
- **CrossOver proprietary app, Crossties, or artwork:** Never inspected, copied, or used.
- **Apple D3DMetal (Game Porting Toolkit):** Proprietary Apple Silicon binary; never used or bundled by Arrack.
- **Anti-cheat software or bypasses:** Arrack only detects anti-cheat directories to warn the player and never bypasses or modifies anti-cheat.

## Pre-Beta Release Checklist

- [ ] Include `LICENSE`, `LICENSES/LGPL-2.1.txt`, and `THIRD_PARTY_LICENSES.md` inside distributed `Arrack.app/Contents/Resources/`
- [ ] Publish corresponding source archive (or tagged commit + upstream source URLs/hashes) for every binary engine release
- [ ] Sign and notarize `Arrack.app` with an Apple Developer ID certificate before public beta downloads
