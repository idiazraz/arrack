# AccelVK lab results

**Arrack doesn't include this and can't turn it on.** It was tested on one Radeon RX 6800 XT, with macOS build 25G450, using
recorded World of Tanks battles. Live battles, other games and other graphics cards haven't been tried.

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

There was no graphics reset in any of these runs. One screenshot from each of the four showed no visible errors.

DXMT hasn't been measured on the same stretch of the same replay, so these numbers aren't a comparison with the engine you have.

## What the lab changes

- Wine passes Vulkan drawing commands on in batches. With 12 cores this raised the average from 128 to 144 fps.
- The Mac keeps its display mode when a game goes full screen. Otherwise the picture covered only part of the screen.
- A guard compares the graphics card's reset counter and macOS's reset reports before, during and after each run, and refuses
  to start again if a run was cut off.

## Before it could be an option

- longer sessions and live battles without a graphics reset
- a packaged engine, and a way to choose it in the app
- a check that lets it run only on a card and macOS build that were tested. Every other card stays on DXMT
