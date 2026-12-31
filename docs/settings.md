# Tune a game

Each game has a folder, `steamapps/compatdata/<appid>/`, inside your Steam folder. Put `NAME=value` lines in a file called
`settings` there, one per line, then start the game again.

| Setting | What it does |
|---|---|
| `ARRACK_CPUS=4` | shows the game this many processor cores (normally at most 12; `0` shows all). Games that start a worker per core can run faster with fewer. In the launcher: **Processor cores the game sees** |
| `ARRACK_ALT_TAB=0` | leaves Alt+Tab to the game |
| `ARRACK_SCREEN=2560x1440` | shows the game a main screen this wide while the Mac keeps its own display mode, so a scaled (HiDPI) desktop and the other monitors stay as they are; choose borderless in the game. macOS scales the picture to fit, which can look slightly softer than the panel's native mode |
| `ARRACK_GPU_LOG=1` | writes failed graphics work to the log |
| `WINEMSYNC=0` | turns off fast sync (needs the msync patch to matter) |
| `ARRACK_ENGINE=/path/to/engine` | picks a specific engine (for example `engine/run` or `engine/dx12`) instead of the automatic default |
| `ARRACK_AUTO_DX12=1` | lets the automatic choice use the [experimental DirectX 12 engine](dx12.md) for games that only have DirectX 12. It can freeze the graphics card |
| `ARRACK_ARGS=-windowed -novid` | adds launch options to the end of the game's command, split at spaces (no quoting); replaces any from the built-in profile |
| `ARRACK_OVERLAY=0` | starts the game without the Steam overlay |
| `ARRACK_FOLLOW_SOUND=0` | keeps sound on the output it started on, instead of moving when you pick another one on the Mac |
| `ARRACK_DISABLE_MIC=1` | always blocks Wine audio input (voice chat unavailable); `=0` allows the macOS prompt |

By default (unset), the updated window adapter (`winbridge.dylib`) checks macOS Microphone
permission without blocking and skips audio input if permission is not granted. This prevents
hangs during microphone setup while leaving voice chat working once permission is granted.

## How the graphics engine is chosen

1. `ARRACK_ENGINE` in the game's settings, then the game's built-in profile. These win, except that AccelVK also has to pass [its check](accelvk.md#use-it).
2. Otherwise `bin/arrack-select` looks at the graphics card and at the DirectX files the game names:

| Game | Graphics card | Choice |
|---|---|---|
| DirectX 10 or 11 | Metal 3 (Radeon Vega, RX 5000 and 6000) | DXMT |
| DirectX 9 or older, OpenGL | any | Wine's own graphics |
| only DirectX 12 | Metal 3 | the normal engine, or `engine/dx12` with `ARRACK_AUTO_DX12=1` |
| can't tell, for example a launcher | any | the normal engine, which has both DXMT and Wine's graphics |

The choice and the reason are in `arrack.log`, on the line starting with `arrack: graphics=`.

If an experimental engine picked this way drew nothing, or a Wine program reset the graphics card since it was started, it isn't
picked for that game again. Delete `arrack-graphics.json` in the game's folder to try again. This can't tell which Wine
program caused a reset, and closing a game before its first picture also counts.

[AccelVK](accelvk.md) is never picked automatically. If you build it and choose it for a game, it runs only on the card and
macOS build it was tested on, and otherwise the game starts with DXMT.

## World of Tanks

The game starts a busy worker for each processor core it sees, and the extra ones slow down its main thread. Try
`ARRACK_CPUS=4`. In the [AccelVK lab](accelvk.md) that was much faster than the normal limit of 12. It hasn't been measured on
DXMT, the engine Arrack normally uses, so it isn't a built-in setting.

For 2560x1440 on a scaled desktop, add `ARRACK_SCREEN=2560x1440` and choose borderless in the game.

## Portal 2

The built-in profile adds `-force_vendor_id 0x10DE -force_device_id 0x1180`, so the game sees an NVIDIA card. With an
AMD card it asks for shadow textures that Wine's DirectX 9 doesn't have, and maps crash while loading. If you set
`ARRACK_ARGS` yourself, keep these two options in it.

## Mortal Kombat X

If the menu takes seconds to respond, add `WINEMSYNC=0` to `steamapps/compatdata/307780/settings`.
Practice ran at 60 FPS on the RX 6800 XT with this setting at 1280×720 windowed and automatic
graphics configuration off. The same windowed setup stalled with fast sync enabled.
Remove the line to restore the default.

## Steam Cloud

Arrack registers as `arrack_proton` so Valve's Mac client enables its built-in Proton path
resolution for Windows save folders. This takes effect after restarting Steam through Arrack.
On launch, `bin/arrack-run` creates legacy Windows folder symlinks (`My Documents`,
`Application Data`, `Local Settings/Application Data`) pointing to the Wine user's folders, and
links `users/steamuser` to the Wine user when no files conflict. If Steam pre-populated
`users/steamuser`, Arrack merges both legacy and modern save folders (`Documents`,
`AppData/Local`, `AppData/LocalLow`, `AppData/Roaming`, `Saved Games`) in two phases: if any file
conflicts, nothing is moved or overwritten so Steam Cloud never sees missing files on exit.

Run `bin/check-cloud APPID` with a numeric Steam game ID. It counts unresolved downloads and
skipped sync rules in the current Steam Cloud log, including retries. Steam can report a
successful sync after skipping a Windows folder. A warning may refer to an earlier launch.
Check your saves before starting a new game if the slot looks empty. The check never
copies or restores files and cannot confirm that a sync succeeded.

## Logs

In the same folder:

- `arrack.log`: what happened the last time the game ran
- `arrack-fps.log`: one line a second with the time, frame rate, slowest frame in milliseconds, and sound gaps

## GPU resets

Run `bin/check-gpu` after the game closes. It compares macOS Wine GPU reports
with completed sessions in Steam's current process log. Each row includes local
time, Steam app ID, match strength and graphics memory status. A process match
requires the same process ID inside the tracked interval. A time overlap alone
cannot identify the game. RD means read and WR means write. Neither identifies
the graphics command responsible. Missing logs or incomplete sessions limit coverage.
