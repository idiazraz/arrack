# Install Arrack

You need:

- an x86 Mac, on macOS 15 or later
- Apple's Command Line Tools. The installer asks for them if they're missing
- Steam, opened at least once
- about 10 GB of free space

Arrack changes Steam in memory. This can put your account at risk, and graphics freezes have occurred. Read the [project warning](../README.md) before going further.

## Install

Open Terminal, paste this and press Return:

```sh
curl -fsSL https://raw.githubusercontent.com/idiazraz/arrack/main/install.sh | bash
```

It downloads the newest release into `~/Arrack`, builds it and puts the app in `~/Applications`. It never asks for your
password, and leaves Steam, games and saves alone. The first time it downloads about 1.1 GB and took a little over 2 minutes
on a 16-core machine with a fast connection. Expect longer on others. It keeps 3.3 GB.

- **Update:** close your games, quit Arrack and run the same command again. Only what changed is built again.
- **It stopped halfway:** run it again, it keeps the parts that were finished.
- **Another folder:** put `ARRACK_DIR=/full/path` before `bash`. The path can't have a space in it.

There's no `.dmg`, because the Steam bridge contains code from Valve's Steamworks SDK, which we may not hand out ready-made. Your
Mac builds it instead.

## From a copy of the source

`bin/setup` does the same in a copy you made with `git clone`, and also keeps what the tests and other builds need. These are its
steps, if you want to run them yourself:

| | Command | What it does |
|---|---|---|
| 1 | `make doctor` | checks this Mac |
| 2 | `make` | builds Arrack's own parts |
| 3 | `bin/build-engine` | downloads and checks Wine, DXMT and the Windows compiler |
| 4 | `bin/setup-bridge-deps` | downloads the Steam bridge's source |
| 5 | `bin/build-bridge` | builds the bridge |
| 6 | `bin/build-engine` | runs again, to put the bridge in |
| 7 | `bin/build-patched` | builds `engine/patched`, with [our fixes](patches.md) to Wine and DXMT |
| 8 | `bin/install-app` | puts Arrack in `~/Applications` and lets it open `steam://` and Nexus Mods links |

Without step 7, games use the original Wine and DXMT in `engine/run`.

## Play

Quit Steam, open **Arrack** from `~/Applications`, and press Install or Play on a Windows game.
`bin/arrack-steam` does the same without the app.

## Go back

Quit Steam and open Valve's app: Arrack never changes Steam's files. `bin/install-app --remove` takes the app out
and gives `steam://` links back to Steam.
