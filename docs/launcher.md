# The Arrack app (`v0.4.0-alpha`)

`bin/install-app` builds and installs the native macOS SwiftUI launcher at `~/Applications/Arrack.app` and registers it for `steam://`, `steamlink://` and Nexus Mods (`nxm://`) links.

Opening Arrack takes you to **Library** after setup. Opening a Steam shortcut sends it to Steam with Arrack enabled. The launcher uses a dark appearance in both macOS themes.

## Find and play a game

Arrack reads installed games from the Steam libraries listed in `libraryfolders.vdf`. Switch between a grid and a list, search by name or Steam app ID, filter by test status, or sort by compatibility, name or size. Arrack reads Steam’s cached artwork on this Mac and uses initials when there’s no picture. It downloads no artwork.

Choose **Play** on a game card, or open the artwork or title for details. The game page shows the test result, what it means, frame rate and settings. Use **More** to find game files or request a clean quit. Press **⌘R** to refresh, **⌘[** to go back or **⌘P** to play from game details when Play is available.

- **Compatibility** comes from [Arrack’s test results](compatibility.json). The Playable filter includes games with known issues. Reaching a menu, displaying a picture or starting a launcher does not establish gameplay. Untested games have no recorded result. Unsupported games explain the blocker and require confirmation under **More** to try a launch.
- **Anti-cheat warnings** open in game details before launch. Arrack looks for the file names of Easy Anti-Cheat, BattlEye, nProtect GameGuard, XIGNCODE3, Riot Vanguard and RICOCHET in the game folder and up to three folders below it. No warning does not prove a game has no anti-cheat. Anti-cheat may prevent a game from starting or connecting online. Arrack never bypasses it.
- **Game activity** shows **Running** for as long as Wine is open in the game’s Windows folder, including loading screens. Cards keep the compatibility result after a game closes. If the last run crashed or ended with an error, the game page says so and offers a report. Exit code 1 alone isn’t treated as an error because many games return it after a normal session.
- **Standalone** lets you add a Windows `.exe` with the plus button. Arrack uses `bin/arrack-run --standalone` and a separate Windows folder under `~/Library/Application Support/Arrack/compatdata/`. Removing an entry keeps its files and saves.

## Mods

Drop a mod, mod manager or installer on a game's page, or use **Mods → Add mod…**. The panel also opens installed managers and removes mods. Download links from Nexus Mods go to the game's Vortex. See [mods](mods.md).

## Settings and frame rate

**Settings** includes a frame limit (blank for no limit, otherwise at least 10 FPS), how many processor cores the game sees, the screen size it sees, launch options, Apple’s graphics overlay and microphone access. **Advanced** contains engine, syncing, Alt+Tab, graphics logging and profile options. Changes take effect on the next launch. **Apply profile now** writes the built-in settings immediately.

Steam games use `steamapps/compatdata/<appid>/settings`. Verified defaults from [profiles](../profiles/profiles.json) load before user settings. You can inspect them with `bin/arrack-profile`. The editor supports `ARRACK_ENGINE`, `ARRACK_HUD`, `ARRACK_FPS_CAP`, `WINEMSYNC`, `ARRACK_CPUS`, `ARRACK_SCREEN`, `ARRACK_ARGS`, `ARRACK_ALT_TAB`, `ARRACK_GPU_LOG`, `ARRACK_DISABLE_MIC` and `ARRACK_NO_PROFILE`.

**Last sample** shows the most recent local frames per second (FPS). **Test average** comes from the compatibility record when no sample is available. **Watch FPS** follows that game in a floating panel with worst frame time in milliseconds and audio gaps. **Last** marks stale readings. Toggle the panel in the sidebar. Reduce Motion hides its moving graph and Reduce Transparency makes the backdrop opaque.

## Setup and recovery

- **Guided setup** opens on first launch or when components are missing. Check this Mac, prepare Arrack, choose how shortcuts open, connect Steam and review the results. Link changes and starting Steam are optional. Choose **Finish later** or return to any step. Finishing requires passing the Mac checks and installing the components and an engine. Arrack records completion in `~/Library/Application Support/Arrack/setup-complete.json`.
- **Setup & Repair** lets you repeat setup, recheck the Mac, restart Steam after confirmation, and change shortcut handling. You can also start the wizard with `open -a ~/Applications/Arrack.app --args --wizard`. Repair runs `make all` and registers Steam shortcuts with Arrack. Building the engine runs `bin/build-engine`. Expand **Build details** for the output when the command finishes. Uninstall removes the app and restores Steam links while keeping games, Windows folders and saves.
- **Saves & Files** lets you check Steam Cloud, back up saves and show files in Finder. Close the game before using **Archive and reset** under **More**. It moves the existing Windows folder (Wine prefix) to `pfx.backup-<timestamp>`. The next launch creates a new folder. You may need to restore local saves from the backup.
- **Reports & Logs** uses `bin/arrack-report` for this Mac or a selected game. Review hardware checks, settings, frame summaries, recent logs and suggested fixes. You can also check for graphics resets. The report masks common personal details including usernames, home paths, account IDs, email and local network addresses. Review the text before copying, saving or sharing it. Nothing is sent automatically.

## Build and test

```sh
make app          # compile build/ArrackApp without touching ~/Applications
make test-app     # run self-test + profile/redaction/standalone unit tests
bin/install-app   # build, sign, and install ~/Applications/Arrack.app
```

## Attribution

Several launcher concepts (auto-discovered Steam library, standalone `.exe` runs, anti-cheat warnings, log-to-advice diagnostics, and shareable hardware/log reports) were inspired by [MAC-TONIUM](https://github.com/N1rt0nG1thub/MAC-TONIUM) by N1rt0nG1thub (MIT), as were the deeper anti-cheat search and some of the names it looks for. All Arrack app code is written from scratch.
