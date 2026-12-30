# Tune a game

Each game has a folder, `steamapps/compatdata/<appid>/`, inside your Steam folder. Put `NAME=value` lines in a file called
`settings` there, one per line, then start the game again.

| Setting | What it does |
|---|---|
| `ARRACK_CPUS=0` | shows the game all processor threads (normally at most 12) |
| `ARRACK_ALT_TAB=0` | leaves Alt+Tab to the game |
| `ARRACK_GPU_LOG=1` | writes failed graphics work to the log |
| `WINEMSYNC=0` | turns off fast sync (needs the msync patch to matter) |
| `ARRACK_ENGINE=/path/to/engine` | picks a specific engine (for example `engine/run` or `engine/dx12`) instead of the automatic default |
| `ARRACK_ARGS=-windowed -novid` | adds launch options to the end of the game's command, split at spaces (no quoting); replaces any from the built-in profile |
| `ARRACK_DISABLE_MIC=1` | always blocks Wine audio input (voice chat unavailable); `=0` allows the macOS prompt |

By default (unset), the updated window adapter (`winbridge.dylib`) checks macOS Microphone
permission without blocking and skips audio input if permission is not granted. This prevents
hangs during microphone setup while leaving voice chat working once permission is granted.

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

## World of Tanks freezes

Steam launches of World of Tanks (1407200) keep the last five session logs in
`steamapps/compatdata/1407200/arrack-sessions/`. Set `ARRACK_CRASH_LOG=0` in
the game's settings to disable recording. It runs separately from Wine and
leaves graphics options unchanged.

After a forced restart, copy the newest `wot-*.log` before playing again.
Filenames use UTC. Each line starts with Unix time in seconds.

- `start` records the engine name and requested GPU logging, fast sync and frame cap.
- `heartbeat` means the recorder ran. If these continue after the last `frame`,
  the recorder was still running without new frame samples. Loading screens
  and missing frame logging can also leave gaps.
- `frame` gives the original sample time, FPS, slowest frame in ms and sound gaps.
- `metal_error` gives a numeric error if Metal reported one in the game log.
  Set `ARRACK_GPU_LOG=1` for GPU diagnostics. A lockup may prevent the callback.
- `launcher_gone` means the recorder saw its parent exit, including on a crash.
  A missing marker means recording ended without observing that exit.
  Neither outcome identifies the cause of a freeze.

The recorder requests a disk flush at startup, every five seconds, on a Metal
error and at the end. A forced reset can still lose recent data. Compare
timestamps with any macOS panic or GPU restart reports. Keep the original
game log private. The separate session file excludes arguments, paths and raw
game output.

## GPU resets

Run `bin/check-gpu` after the game closes. It compares macOS Wine GPU reports
with completed sessions in Steam's current process log. Each row includes local
time, Steam app ID, match strength and graphics memory status. A process match
requires the same process ID inside the tracked interval. A time overlap alone
cannot identify the game. RD means read and WR means write. Neither identifies
the graphics command responsible. Missing logs or incomplete sessions limit coverage.
