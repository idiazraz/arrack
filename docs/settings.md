# Tune a game

Each game has a folder, `steamapps/compatdata/<appid>/`, inside your Steam folder. Put `NAME=value` lines in a file called
`settings` there, one per line, then start the game again.

| Setting | What it does |
|---|---|
| `ARRACK_CPUS=0` | shows the game all processor threads (normally at most 12) |
| `ARRACK_ALT_TAB=0` | leaves Alt+Tab to the game |
| `ARRACK_GPU_LOG=1` | writes failed graphics work to the log |
| `WINEMSYNC=0` | turns off fast sync (needs the msync patch to matter) |

## Logs

In the same folder:

- `arrack.log`: what happened the last time the game ran
- `arrack-fps.log`: one line a second with the time, frame rate, slowest frame in milliseconds, and sound gaps
