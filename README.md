<p align="center">
  <img src="docs/assets/banner.png" alt="Arrack: Windows games, straight from Steam on your Mac." width="100%">
</p>

<p align="center">
  <a href="docs/install.md"><img src="docs/assets/badge-install.svg" alt="Install guide"></a>
  &nbsp;
  <img src="docs/assets/badge-macos.svg" alt="macOS 15 or later, x86 Macs">
  &nbsp;
  <img src="docs/assets/badge-status.svg" alt="Status: early alpha">
  &nbsp;
  <a href="LICENSE"><img src="docs/assets/badge-licence.svg" alt="Licence: GPL-3.0"></a>
</p>

# Arrack · Windows games in Steam on x86 Macs

I just wanted to click **Play** without rebooting. Arrack brings **Install** and **Play** to Windows games in the regular Mac Steam client using Wine and DXMT. Free and open source. No CrossOver required.

**Tested on one x86 Mac.** Ori and the Will of the Wisps averaged **63 fps** during 30 seconds of opening gameplay in DirectX 11. World of Tanks is playable, with uneven frame rates and occasional freezes. The Shadow of the Tomb Raider demo finished its benchmark at **about 60 fps** at 1920×1080 windowed on a Radeon RX 6800 XT. That took a [separate experimental DirectX 12 build](docs/dx12.md).

[What works](#what-works) · [Screenshots](#screenshots) · [Check compatibility](docs/compatibility.md) · [Install](#install) · [Report a game result](https://github.com/idiazraz/arrack/issues/new?template=game-report.md)

<p align="center">
  <img src="docs/assets/how-it-works.svg" alt="Steam, then Arrack, then Wine, then DXMT, then your graphics card" width="100%">
</p>

> [!WARNING]
> **Early, unofficial hobby project. Not made, supported or approved by Valve.**
> - **Your account:** Arrack changes the Steam client's code in memory while it runs. That could break Valve's rules, and
>   online games can ban accounts for running in unusual ways. Use it at your own risk.
>
>   However, Valve is quite cool, and our lord Gaben at gaben@valvesoftware.com surely would love this shit, I hope. 1 billion yachts for Gaben 🛥️
> - **Freezes:** the graphics driver has frozen and reset during long sessions, and the cause isn't known yet. Save your work first.

## Guides

<table>
<tr>
<td align="center" width="25%"><a href="docs/install.md"><b>Install Arrack</b></a><br><br>Set it up, start Steam,<br>or take it out again</td>
<td align="center" width="25%"><a href="docs/settings.md"><b>Tune a game</b></a><br><br>Settings and logs<br>for each game</td>
<td align="center" width="25%"><a href="docs/how-it-works.md"><b>How it works</b></a><br><br>What each part does,<br>and the tests</td>
<td align="center" width="25%"><a href="docs/patches.md"><b>The patches</b></a><br><br>Our fixes to<br>Wine and DXMT</td>
</tr>
</table>

## Install

Read the warning above first. Then open Terminal, paste this and press Return:

```sh
curl -fsSL https://raw.githubusercontent.com/idiazraz/arrack/main/install.sh | bash
```

It downloads the newest release, builds it and puts Arrack in `~/Applications`. Run it again to update. [More about installing](docs/install.md)

## What works

| | |
|---|---|
| 🟢 **Install and Play buttons** | for Windows games in Mac Steam |
| 🟢 **Steam features in games** | 64-bit and 32-bit |
| 🟢 **Settings for each game** | [in the Arrack app](docs/launcher.md): frame limit, processor cores, screen size and launch options |
| 🧪 **Mods** | [new](docs/mods.md): drop a mod, an installer or Vortex on the game's page. Tried on copies of three games so far |
| 🟡 **DirectX 11** | several games play well; World of Tanks is playable, with uneven frame rates and occasional freezes |
| 🟠 **DirectX 12** | [experimental](docs/dx12.md): the Shadow of the Tomb Raider demo runs at about 60 fps on an RX 6800 XT, no other games tried yet |
| 🧪 **AccelVK (Vulkan)** | [experimental, RX 6800 XT only](docs/accelvk.md), not in the downloads and not tested in live battles: five World of Tanks replays averaged 228 to 299 fps at 2560×1440 on an RX 6800 XT |
| 🔴 **Kernel anti-cheat** | not working, and Arrack will never try to get around it |
| ⚪ **Apple Silicon** | not supported, use [NotProton](https://github.com/NotProtonNot/NotProton) |

Tested on one machine so far: an x86 system with an AMD Radeon RX 6800 XT, on macOS 26. [All 20 games and their results](docs/compatibility.md).

**Slow on a Mac with many cores?** Some games start a worker for every core they see and get in their own way. Open the game's
**Settings** in Arrack and try 4 to 8 under **Processor cores the game sees**.

## Screenshots

**Ori and the Will of the Wisps** · DirectX 11 on a Radeon RX 6800 XT. The opening scene responded to keyboard input, including jumps. The short test above covers this scene only.

[![Ori jumping on a branch at sunset](docs/assets/screenshots/ori.png)](docs/assets/screenshots/ori.png)

**World of Tanks** · The garage running in DirectX 11 on the same Radeon RX 6800 XT. Account details are blurred.

[![EBR Hotchkiss in the snowy World of Tanks garage](docs/assets/screenshots/world-of-tanks.png)](docs/assets/screenshots/world-of-tanks.png)

| Metal Gear Rising: Revengeance | Lethal Company |
| --- | --- |
| [![Raiden in the VR movement tutorial](docs/assets/screenshots/mgrr.png)](docs/assets/screenshots/mgrr.png) | [![Brightness setup with the Confirm button](docs/assets/screenshots/lethal-company.png)](docs/assets/screenshots/lethal-company.png) |
| Reached the title movie through Steam on the patched engine (earlier manual run reached the tutorial; combat unverified). | Held 180 fps on startup through Steam with the microphone guard active (multiplayer and voice chat unverified). |

## Tried a game?

[Find your game in the reports](https://github.com/idiazraz/arrack/issues?q=is%3Aissue+%22%5BGame%5D%22) or [share a result](https://github.com/idiazraz/arrack/issues/new?template=game-report.md). A black screen is useful data too. Tell us your GPU, macOS version, which build you used and how far you got. Please leave account details out.

## why

ok so x86 Macs have been around for like 20 years and somehow you still can't just press play on a windows game in steam. how

people have reverse engineered wifi drivers for this. there are guides for getting sleep to work that are longer than my thesis would've been. but ask about games and it's always "just dual boot bro". i KNOW i can dual boot. i don't want to reboot my pc to play one match of world of tanks

linux has had proton since 2018. there's an app that runs pc games on an iphone now. apple made their own thing for running windows games and it's apple silicon only so that's us fucked, thanks

and then it turns out the steam play stuff is already IN mac steam. it's just turned off. it's been sitting there the whole time

anyway i got annoyed enough to do something about it. it's buggy, it hard froze my pc once and i was not calm about it. but the play button works

it's called arrack because arrack is a southeast asian spirit and this runs on wine. if you have a real mac with an M chip go use [NotProton](https://github.com/NotProtonNot/NotProton), this isn't for you

## Similar projects

- **Apple Silicon, inside Mac Steam:** [NotProton](https://github.com/NotProtonNot/NotProton), [Bridgeplay](https://github.com/raymondchins/Bridgeplay),
  [macos-steam](https://github.com/Superd22/macos-steam) and [hadron](https://github.com/Broyojo/hadron)
- **x86 Macs, with its own launcher:** [MAC-TONIUM](https://github.com/N1rt0nG1thub/MAC-TONIUM)

## Credits

**Arrack is built on top of many stolen codes.**

- **[Wine](https://www.winehq.org)**, in [Gcenx's Mac build](https://github.com/Gcenx/macOS_Wine_builds) (LGPL-2.1 or later)
- **[DXMT](https://github.com/3Shain/dxmt)** by Feifan He (LGPL-2.1 or later)
- **[NotProton](https://github.com/NotProtonNot/NotProton)**, for the idea behind the add-on and the Mac version of the Steam bridge
- **[Valve's Proton](https://github.com/ValveSoftware/Proton)**, for the Steam bridge itself, `lsteamclient`
- **[Blacksmith](https://github.com/frumplethrall/Blacksmith.vineyard)**, for fast sync (LGPL-2.1)
- **[AccelVK](https://github.com/Tesget512/AccelVK)** and **[DXVK](https://github.com/doitsujin/dxvk)**, for the [experimental Vulkan engine](docs/accelvk.md)
- **[llvm-mingw](https://github.com/mstorsjo/llvm-mingw)**, the Windows compiler
- **[Madeira](https://github.com/willfaust/Madeira)**, for the inspiration, and for pointing us to two DXMT bugs
- **[MAC-TONIUM](https://github.com/N1rt0nG1thub/MAC-TONIUM)** by N1rt0nG1thub (MIT), for the [launcher ideas](docs/launcher.md) we plan to use: the game
  library, the anti-cheat warning, the log reader and the hardware check

**Licences:** our own code is under [GPL-3.0](LICENSE). The patches to Wine and DXMT are under
[LGPL-2.1 or later](LICENSES/LGPL-2.1.txt). `lsteamclient` is under Valve's Steamworks SDK licence, so it isn't in this
repository: setup downloads it from Valve and NotProton. Read that licence before publishing a build that contains it.

Steam and Proton are trademarks of Valve Corporation. World of Tanks is a trademark of Wargaming, which has nothing to do with
this project. Other names belong to their owners.
