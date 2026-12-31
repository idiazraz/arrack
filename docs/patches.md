# The patches

| Patch | For | What it does |
|---|---|---|
| `dxmt-0.81-split-tessellation.patch` | DXMT v0.81 | see below |
| `dxmt-0.81-empty-slots.patch` | DXMT v0.81 | a shader that reads a texture or buffer the game never set gets zeros instead of a bad address, which could reset the graphics card |
| `dxmt-0.81-object-buffers.patch` | DXMT v0.81 | hands tessellation and geometry shaders all their data in one buffer: AMD's driver loses parts of the picture when a Metal object shader uses more than four (fixes the missing ground in World of Tanks) |
| `dxmt-0.81-missing-outputs.patch` | DXMT v0.81 | draws shapes whose pixel shader reads a value the vertex shader never wrote (fixes holes in the World of Tanks menu) |
| `dxmt-0.81-depth-bias.patch` | DXMT v0.81 | gives a depth offset its real size on 24-bit depth buffers, where it came out up to a thousand times too small (fixes the grey outlines around tanks in World of Tanks) |
| `dxmt-0.81-shared-edges.patch` | DXMT v0.81 | keeps adjacent terrain patches aligned and limits mesh work per direct draw on AMD to prevent missing triangles |
| `dxmt-0.81-terrain-batches.patch` | DXMT v0.81 | batches more World of Tanks terrain per draw when the matching shaders and their shared dynamic buffer confirm a detail factor of 1 to 5. For the known 25 m grid, batches grow from 52 groups near the camera to 96 or 128 farther away. This changes only draw boundaries. Unrecognized shaders keep the conservative limit. |
| `dxmt-0.81-flat-terrain.patch` | DXMT v0.81 | draws World of Tanks terrain tiles whose detail factor is exactly 1 (from about 48 m away) as ordinary triangles instead of through mesh shaders, and gives nearer tiles a smaller mesh output. Only shaders recognised as the game's terrain take this path. Both halves of DXMT must come from the same build |
| `dxmt-0.81-freeze-switches.patch` | DXMT v0.81 | two switches, both off, for [comparing GPU freezes](freeze-test.md): `DXMT_ENCODER_STATUS=1` and `DXMT_SERIAL_COMPUTE=1`. The idea comes from [NotProton-Intel](https://github.com/DavidEscalante/NotProton-Intel)'s MoltenVK patches 0003 and 0004; no code is shared |
| `dxmt-0.81-split-command-buffers.patch` | DXMT v0.81 | sends heavily tessellated scenes to AMD cards in several smaller command buffers. With hundreds of tessellated draws in one, the Radeon RX 6800 XT could hang until macOS restarted it |
| `dxmt-0.81-dx12.patch` | DXMT v0.81, after the ones above | [DirectX 12](dx12.md) on AMD cards, experimental |
| `wine-11.23-darwin-msync.patch` | Wine 11.23 | Windows sync objects in shared memory (from Blacksmith) |
| `wine-11.23-display-lock.patch` | Wine 11.23 | fixes a deadlock when a game changes displays |
| `wine-11.23-wow64-ss.patch` | Wine 11.23 | restores the 32-bit stack selector on both ways back into 32-bit code: after macOS library calls such as OpenGL (fixes Metal Gear Rising) and after Windows system calls. The second place was pointed out by [NotProton-Intel](https://github.com/DavidEscalante/NotProton-Intel)'s `patch-wow64cpu.py`, which found it on AMD processors; no code is shared |
| `wine-11.23-winemac-crossover.patch` | Wine 11.23 | uncaptures fullscreen displays for macOS permission dialogs and adds prefix-scoped external quit (adapted from CrossOver 26.2.0, LGPL-2.1-or-later) |
| `wine-11.23-capture-one-display.patch` | Wine 11.23 | a game that changes the resolution takes over only its own screen, so other monitors stay on |
| `wine-11.23-direct-syscall.patch` | Wine 11.23 | restores the thread register after a game makes a Windows system call directly (upstream Wine has the same line; gets Metal Gear Solid V to its title screen) |
| `wine-11.23-winemac-lock-order.patch` | Wine 11.23 | fixes a deadlock between the window and display locks |
| `wine-11.23-winemac-alt-tab.patch` | Wine 11.23 | a full-screen game comes back after switching to another app instead of freezing |
| `wine-11.23-winemac-screen-size.patch` | Wine 11.23 | `ARRACK_SCREEN=2560x1440`: the game sees a screen of that size and macOS fits the picture, so the display keeps its own scaling and no monitor goes black |
| `wine-11.23-winemac-pointer.patch` | Wine 11.23, after the one above | aiming stays straight on scaled screens. Games that keep putting the mouse back on one spot saw it creep up and left, even from clicks (found in World of Tanks) |

The DXMT patch has grown past its name:

- splits tessellated draws into small parts: AMD cards mix up the pieces, or stop responding, when one draw makes too much
  geometry. On the Radeon RX 6800 XT, the default limit budgets 1024 mesh groups per direct draw. Each part is told where it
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
