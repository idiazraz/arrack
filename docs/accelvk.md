# AccelVK (experimental)

**Experimental, and only for one card.** Arrack can use AccelVK on a Radeon RX 6800 XT with macOS build 25G450, if you build
it yourself and choose it for a game. It isn't in Arrack's downloads, and the changes AccelVK needed for this card aren't
published yet. It was tested with recorded World of Tanks battles. Live battles, other games and other graphics cards haven't
been tried.

Arrack normally turns DirectX 11 into Metal with DXMT. In the lab, [DXVK](https://github.com/doitsujin/dxvk) turns it into
Vulkan, and [AccelVK](https://github.com/Tesget512/AccelVK), a Mac version of the RADV driver, sends that to Apple's AMD
driver without Metal.

## World of Tanks

One replay at 2560x1440 borderless, with a different number of processor cores shown to the game (`ARRACK_CPUS`). Frame rates
are for 135 seconds of the battle, one run each:

| Cores the game sees | Average | Slowest 5% of seconds | Slowest second |
|---:|---:|---:|---:|
| 4 | 245 fps | 224 | 207 |
| 12 (Arrack's normal limit) | 164 fps | 119 | 110 |
| 32 (all) | 63 fps | 25 | 18 |

The game starts a busy worker per core, and the extra ones slow down its main thread. The run with 32 cores also had an unused
Wine change in it, switched off.

Four more replays with 4 cores, for about 60 seconds of each battle:

| Map (the game's file name) | Average | Slowest 5% of seconds | Slowest second |
|---|---:|---:|---:|
| `28_desert` | 299 fps | 281 | 259 |
| `36_fishing_bay` | 234 fps | 157 | 143 |
| `105_germany` | 278 fps | 269 | 172 |
| `19_monastery` | 228 fps | 215 | 197 |

The packaged engine, started by `bin/arrack-run` with an ordinary Windows folder, ran the first replay for six minutes at 237 fps
on average. The slowest 5% of seconds were below 213, the slowest second was 143, and the longest single frame took 64 ms.

There was no graphics reset in any of these runs. One screenshot from each of the four showed no visible errors.

DXMT hasn't been measured on the same stretch of the same replay, so these numbers aren't a comparison with the engine you have.

## What the lab changes

- Wine passes Vulkan drawing commands on in batches. With 12 cores this raised the average from 128 to 144 fps.
- The Mac keeps its display mode when a game goes full screen. Otherwise the picture covered only part of the screen.
- A guard compares the graphics card's reset counter and macOS's reset reports before, during and after each run, and refuses
  to start again if a run was cut off.

## Use it

1. Build the lab version of AccelVK, then run `bin/build-accelvk /path/to/accelvk`. It copies `engine/patched` to
   `engine/accelvk` and replaces only the graphics parts.
2. In the launcher, open the game's settings and choose **AccelVK for DirectX 11 (experimental)** under Advanced, or put
   `ARRACK_ENGINE=/path/to/Arrack/engine/accelvk` in its [settings file](settings.md).
3. To go back, choose **Automatic**. The game's Windows folder is the same for both.

Arrack never picks it by itself. Before each start, `bin/arrack-select` checks the card's exact model and revision, its driver
and the macOS build. If anything differs, or a Wine program reset the graphics card since the game first used AccelVK, the
game starts with DXMT and `arrack.log` says why. Saving the game's settings again allows AccelVK after a reset.

What's different while it's on:

- AccelVK uses Apple's graphics driver directly. A mistake there can freeze the picture or the whole Mac.
- The Steam overlay is off, because it draws with Metal.
- `ARRACK_FPS_CAP` and the on-screen counter use DXVK's versions. The launcher's frame log works as usual.
- Only 64-bit DirectX 11 games use it. 32-bit programs, such as some game launchers, keep DXMT.

## Still to do

- live battles, and a start through Steam and the game's own launcher
- other games, other cards and other macOS builds
- publishing the AccelVK changes
