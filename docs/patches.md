# The patches

| Patch | For | What it does |
|---|---|---|
| `dxmt-0.81-split-tessellation.patch` | DXMT v0.81 | see below |
| `dxmt-0.81-dx12.patch` | DXMT v0.81, after the one above | [DirectX 12](dx12.md) on AMD cards, experimental |
| `wine-11.23-darwin-msync.patch` | Wine 11.23 | Windows sync objects in shared memory (from Blacksmith) |
| `wine-11.23-display-lock.patch` | Wine 11.23 | fixes a deadlock when a game changes displays |
| `wine-11.23-wow64-ss.patch` | Wine 11.23 | restores the 32-bit stack selector after macOS OpenGL calls (fixes Metal Gear Rising) |
| `wine-11.23-winemac-crossover.patch` | Wine 11.23 | uncaptures fullscreen displays for macOS permission dialogs and adds prefix-scoped external quit (adapted from CrossOver 26.2.0, LGPL-2.1-or-later) |
| `wine-11.23-capture-one-display.patch` | Wine 11.23 | a game that changes the resolution takes over only its own screen, so other monitors stay on |
| `wine-11.23-direct-syscall.patch` | Wine 11.23 | restores the thread register after a game makes a Windows system call directly (upstream Wine has the same line; gets Metal Gear Solid V to its title screen) |

The DXMT patch has grown past its name:

- splits tessellated draws into small parts: AMD cards mix up the pieces, or stop responding, when one draw makes too much
  geometry. On a Radeon RX 6800 XT, 1024 groups at once gave up to 29% wrong pixels, 64 give none. Each part is told where it
  starts, so vertex, patch and instance numbers stay right
- tessellated ground can be split up to 16 times per edge on AMD cards, as in DXMT itself; an earlier version of this patch stopped at 5
- tessellated patches a game hides (a detail of zero, or not a number) stay hidden
- images uploaded when a batch is full are no longer lost
- an image leaves its slot when it becomes the target, even if the slot held a read-only image before
- tessellated and geometry shader draws follow a switch between 16-bit, 32-bit and no indices
- a new input layout gets its own list of vertex buffers; before, a draw could read the wrong buffer
- turning depth or stencil on without a pixel shader works; before, those shadow and mask draws were lost
- empty vertex buffer slots, and offsets past a buffer's end, read as zeros (a safety measure, no game is known to need it)
- `ClearView` stays inside the target; plain `SetConstantBuffers` resets an earlier offset
- a pixel shader that writes decimals into a whole-number target works; Metal refused it and the draw was lost or wrong
- a draw that Metal refuses is left out; before, it ran with the previous draw's shader
- unbound UAV slots are passed on, and runaway shader loops are limited and logged
- debugging aids: a frame recorder (`DXMT_TRACE_PATH`) and names for render passes (`DXMT_LABEL_PASSES=1`)

The slot and index fixes were found through Madeira, which has its own versions. `tests/rebind.c` checks
them, along with input layouts, depth-only draws and empty slots.

## Patched DX11 build

After standard setup, run `bin/build-patched` to create `engine/patched` (pass `--rebuild`
to replace an idle existing build safely). It verifies the Wine and FreeType archives, builds
Wine with Darwin msync, display locking, the WoW64 stack-selector fix (`wow64cpu.dll`), the direct system call fix, and the
CrossOver-derived `winemac.drv` fixes (`winemac.so`),
and applies the DXMT patch to a clean copy of DXMT. See `build/patched-wine.log`
and `build/dx12-build.log` for compiler output. The DXMT build script is shared with DX12.

DXMT has a Windows half and a Mac half (`winemetal.so`). The patch changes both, so both are built and
have to stay together. `bin/build-dxmt-mac` builds the Mac half. The first time it downloads LLVM 15.0.7
(about 700 MB, 190 MB kept in `deps/`). 32-bit games still use DXMT's own Windows half, without this patch.

Known gaps: a tessellated draw whose size only the graphics card knows is left out above 128 groups, and so is
a geometry shader draw above 1024.

Once `engine/patched` is built, `bin/arrack-run` uses it automatically for every game while
leaving `engine/run` untouched. Set `ARRACK_ENGINE` in a game's `settings` file to pick
`engine/run`, `engine/dx12`, or a custom build instead. Keep the matching Wine server and
libraries together (server protocol 989 versus 988). Run `make test-dx11` for pixel checks
(including loop guards and split tessellation) and
`ARRACK_ENGINE="$PWD/engine/patched" make test-play test-audio test-gpu`
for the launcher, playback and rendering checks. These use test programs, not retail games.
The separate `bin/build-dx12` command builds the experimental DirectX 12 engine.

## Metal Gear Rising: Revengeance (Steam 235460)

After [setup](install.md), start Steam through Arrack. When `engine/patched` is built, it
already includes the fix and is used automatically. Otherwise, first launch runs `bin/build-mgrr`
to clone `engine/run` into `engine/mgrr` with only `wow64cpu.dll` replaced.
Arrack's add-on detects obsolete 32-bit Mac ports generically via Steam's `macos64` check (covering Metal Gear Rising, Left 4 Dead 2, and similar titles automatically). Steam may replace an obsolete 32-bit Mac port with Windows files. Explicit compatibility
choices and custom engines still take priority. Keep a backup of saves before switching platforms.

The game uses Direct3D 9 through WineD3D. On the test x86 Mac setup, OpenGL calls
could return with a null stack selector. Wine then reported a stack overflow on the next
32-bit push. `wine-11.23-wow64-ss.patch` restores the selector before returning to
32-bit code. Rebuild `engine/mgrr` after changing `engine/run` if you use the fallback path.

Run `tests/mgrr.sh` to check an existing session or `tests/mgrr.sh --launch` to
request Play from an already running Arrack Steam session. It watches for the title
movie for up to two minutes. Opening that file proves startup progress only.
An earlier manual test reached the tutorial. Combat still needs separate verification.
