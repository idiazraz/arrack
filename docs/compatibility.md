# Compatibility results

Tested on one x86 Mac: **AMD Ryzen 9 5950X 16-Core Processor**, **AMD Radeon RX 6800 XT (16 GB)**, macOS **26.7.5**.

**Phase 2** · 10/20 Windows games tested · 5/10 with verified gameplay

`Rendered (startup)` and `Launched` entries come from unattended startup checks (~40 s), not full gameplay.
`Playable` requires in-game input or a tutorial check. Menus, garages and benchmarks count only toward games tested.

| Game | AppID | Status | Check | API / Engine | Avg FPS (worst ms) | Gaps | Cloud | GPU resets | Notes |
|---|---:|---|---|---|---:|---:|---|---:|---|
| Left 4 Dead 2 | `550` | Playable (issues) | gameplay | DX9 (WineD3D) / `patched` | n/a | n/a | none/n/a | 0 | Windows fallback. Dead Center rooftop in local single-player at 1280x720. Verified flashlight, pistol fire and reload (15 to 14 to 15). Microphone guard active. Quit shortcuts did not close the game, stopped with SIGTERM. Multiplayer untested. |
| Lethal Company | `1966720` | Rendered (startup) | startup | DX11 (DXMT) / `patched` | 180.0 (19) | 0 | none/n/a | 0 | Live Steam on patched held 180 FPS for 40 s with 0 freezes. Unprivileged mic-block branch unit-tested only; multiplayer and voice chat unverified. |
| METAL GEAR RISING: REVENGEANCE | `235460` | Playable | gameplay | DX9 (WineD3D) / `patched` | n/a | n/a | 1 dl, 1 conflict kept | 0 | Earlier manual run reached VR tutorial (1h47m stable). Title movie verified on patched via live Steam; 1-file Cloud conflict kept safely. Combat unverified. |
| METAL GEAR SOLID V: THE PHANTOM PAIN | `287700` | Blocked | startup | unknown / `patched` | n/a | 0 | 3 dl | 0 | Popped up 'Failed to load SteamAPI' dialog before reaching lsteamclient (steam.exe connected cleanly; zero missing DLL errors; binary contains Denuvo marker). 3/3 Cloud files downloaded, 0 deletions, 0 GPU resets. |
| Mortal Kombat X | `307780` | Playable (issues) | gameplay | DX11 (DXMT) / `patched` | 60.0 (27) | 0 | 1 uploaded | 0 | Scorpion vs Sub-Zero in Practice. Jump verified. 29 gameplay samples at 1280x720 windowed with auto-config off and WINEMSYNC=0. Default sync stalled for 15–16 seconds at the menu in both 5K fullscreen and 720p windowed tests. Online untested. |
| Ori and the Blind Forest: Definitive Edition | `387290` | Playable (issues) | gameplay | DX11 (DXMT) / `patched` | 141.0 (50) | 89 | 9 retained | 0 | Resumed Hollow Grove and verified keyboard movement at 1280x720 windowed. 29 gameplay samples over 30 seconds. Frequent logged audio gaps. Save files unchanged. Earlier fullscreen attempt stalled after switching away. |
| Ori and the Will of the Wisps | `1057090` | Playable | gameplay | DX11 (DXMT) / `patched` | 62.6 | 0 | 64 dl, 1 conflict kept | 0 | Opening gameplay averaged 62.6 FPS (30 s, jumping tested). Live Steam on patched downloaded 64/64 Cloud files; 1-file conflict safely preserved untouched. |
| Shadow of the Tomb Raider Trial | `974630` | Experimental | benchmark | DX12 / `dx12` | 60.0 | n/a | none/n/a | 3 | 1920x1080 windowed benchmark averaged ~60 FPS on experimental dx12 build. 3 historical zero-address GPU resets; not re-tested on patched. |
| The Witcher 3: Wild Hunt Remastered | `292030` | Blocked | startup | DX12 required / `patched` | n/a | n/a | 8 retained | 0 | REDlauncher opened. Play started witcher3.exe, which reported that DirectX 12 is required. This build has no DX11 executable. Launcher exited with code 0 despite the error. A separate device test in a cloned prefix passed on dx12 (feature level 11.1, shader model 6.0). Game rendering on dx12 unverified. |
| World of Tanks | `1407200` | Menu only | menu | DX11 (DXMT) / `run` | n/a | n/a | none/n/a | 5 | Garage verified in DX11; menu glitches and 5 process-matched historical GPU resets (1 time-only). Not re-tested on patched. |
