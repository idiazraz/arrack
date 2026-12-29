# The Arrack app (`v0.3.0-alpha`)

`bin/install-app` builds and installs the native macOS SwiftUI launcher at `~/Applications/Arrack.app` and registers it for `steam://` and `steamlink://` links.

Opening `Arrack.app` directly opens the native window; opening a `steam://` shortcut forwards straight to Steam with Arrack enabled.

## What it includes

- **Steam library:** Discovers installed Steam games across all `libraryfolders.vdf` libraries, shows verified compatibility badges and FPS from `docs/compatibility.json`, warns when anti-cheat folders are detected (never bypassing them), and launches games with one click.
- **Per-game graphics and runtime settings:** Edits `steamapps/compatdata/<appid>/settings` safely (`ARRACK_ENGINE`, `ARRACK_HUD=1`, `ARRACK_FPS_CAP`, `WINEMSYNC=0`, `ARRACK_CPUS=0`, `ARRACK_ALT_TAB=0`, `ARRACK_GPU_LOG=1`, `ARRACK_DISABLE_MIC`, `ARRACK_NO_PROFILE=1`).
- **FPS and frame-time overlay:** Toggle the floating native HUD in the sidebar to watch live FPS, worst frame time (ms), audio gaps, and a sparkline from `arrack-fps.log`, or turn on Apple's Metal HUD per game (`ARRACK_HUD=1`).
- **Compatibility profiles (`profiles/profiles.json`):** Verified per-game defaults (only for tested games) apply automatically before user `settings`, and can be inspected with `bin/arrack-profile` or applied inside Settings.
- **Standalone `.exe` launcher:** Add any compatible Windows `.exe` and launch it independently via `bin/arrack-run --standalone` in its own prefix under `~/Library/Application Support/Arrack/compatdata/`.
- **Wine environment management:** Check Steam Cloud health (`bin/check-cloud`), back up saves, reveal prefixes in Finder, or archive an existing prefix (`pfx.backup-<timestamp>`) before rebuilding so saves are never deleted.
- **Privacy-safe crash reports (`bin/arrack-report`):** Collects hardware checks (`build/doctor`), game settings, FPS summaries, automatic error advice for common Wine/DXMT/SteamAPI/GPU/audio failures, and recent logs while stripping usernames, `$HOME`, Steam64 IDs, `userdata` account IDs, emails, and LAN IPs.
- **First-run step-by-step install wizard:** Automatically opens on first launch (or whenever core libraries or engines are missing) and walks through 5 steps — Mac Check (`doctor`), Core & Engine (`make all` / `bin/build-engine` with live output), Steam Links (`steam://`), Start Steam with Arrack, and Ready — saving completion to `~/Library/Application Support/Arrack/setup-complete.json`. Replay it anytime from **Setup & Repair** or with `open -a ~/Applications/Arrack.app --args --wizard`.
- **Repair and safe uninstall:** Rebuilds core libraries (`make all`), registers or restores `steam://` links, and uninstalls `Arrack.app` without touching Steam games, prefixes, or saves.

## Build and test

```sh
make app          # compile build/ArrackApp without touching ~/Applications
make test-app     # run self-test + profile/redaction/standalone unit tests
bin/install-app   # build, sign, and install ~/Applications/Arrack.app
```

## Attribution

Several launcher concepts (auto-discovered Steam library, standalone `.exe` runs, anti-cheat warnings, log-to-advice diagnostics, and shareable hardware/log reports) were inspired by [MAC-TONIUM](https://github.com/N1rt0nG1thub/MAC-TONIUM) by N1rt0nG1thub (MIT). All Arrack app code is written from scratch.
