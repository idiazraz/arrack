# Install Arrack

You need:

- an x86 Mac, on macOS 15 or later
- Xcode's Command Line Tools (`xcode-select --install`)
- Steam, opened at least once
- about 10 GB of free space

## Get the source

Arrack changes Steam in memory. This can put your account at risk, and graphics freezes have occurred. Read the [project warning](../README.md) before going further.

If you already have the source, skip to setup. Otherwise, open Terminal and run these commands in a folder where you want to keep Arrack.

```sh
git clone https://github.com/idiazraz/arrack.git
cd arrack
```

## Set it up

Run these in the project folder, in this order:

| | Command | What it does |
|---|---|---|
| 1 | `make doctor` | checks this Mac |
| 2 | `make` | builds Arrack's own parts |
| 3 | `bin/build-engine` | downloads and checks Wine, DXMT and the Windows compiler |
| 4 | `bin/setup-bridge-deps` | downloads the Steam bridge's source |
| 5 | `bin/build-bridge` | builds the bridge |
| 6 | `bin/build-engine` | runs again, to put the bridge in |
| 7 | `bin/install-app` | puts Arrack in `~/Applications` and lets it open `steam://` and Nexus Mods links |

This gives you the original Wine and DXMT. Run `bin/build-patched` to build `engine/patched`, which Arrack uses automatically once present (leaving `engine/run` untouched). See [the patches](patches.md) for tests and limitations.

## Play

Quit Steam, open **Arrack** from `~/Applications`, and press Install or Play on a Windows game.
`bin/arrack-steam` does the same without the app.

## Go back

Quit Steam and open Valve's app: Arrack never changes Steam's files. `bin/install-app --remove` takes the app out
and gives `steam://` links back to Steam.
