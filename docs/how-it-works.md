# How it works

<img src="assets/how-it-works.svg" alt="Steam, then Arrack, then Wine, then DXMT, then your graphics card" width="100%">

1. **`addon/`** is loaded into Steam and turns on the Steam Play code that the Mac client contains but leaves off. It checks
   Steam's code first and does nothing if an update changed it. It also uses Steam's `macos64` check to fall back to Windows for obsolete 32-bit Mac ports while leaving 64-bit Mac games native.
2. **`addon/tools/arrack/run`** and **`bin/arrack-run`** start the game in its own Windows folder.
   **`bin/arrack-select`** [picks the graphics engine](settings.md#how-the-graphics-engine-is-chosen) when nothing else has.
3. **`winsteam/`** has a small stand-in for Windows Steam, and runs games' install scripts.
4. **`src/`** joins DXMT to Wine's windows, and adds the keyboard, sound and logging parts.
5. **The Steam bridge**, `lsteamclient`, passes the game's Steam calls to the Mac client.
   Games wrapped in Steam's copy protection also check that the `steamclient64.dll` they loaded is Valve's. As in Proton,
   they get Valve's own file, from **`bin/fetch-steamclient`**, and a Wine patch sends its calls to the bridge. None of its
   code runs, and the signed-in Mac client still decides whether you own the game.

## Tests

    make test test-addon test-keys test-bridge test-gpu test-setup test-play

`ARRACK_ENGINE=$PWD/engine/patched make test-play` also covers the patched Wine. `make test-dx12` needs `bin/build-dx12` first. `make test-steam` needs Steam running and signed in. The other files in `tests/` each check one graphics bug and aren't in
the Makefile yet.

The banner is drawn by a program, [assets/banner.m](assets/banner.m).
