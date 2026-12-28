<p align="center">
  <img src="docs/assets/banner.png" alt="Arrack: Windows games, straight from Steam on your Mac." width="100%">
</p>

<p align="center">
  <a href="docs/install.md"><img src="docs/assets/badge-install.svg" alt="Install guide"></a>
  &nbsp;
  <img src="docs/assets/badge-macos.svg" alt="macOS 15 or later, Intel and AMD">
  &nbsp;
  <img src="docs/assets/badge-status.svg" alt="Status: early alpha">
  &nbsp;
  <a href="LICENSE"><img src="docs/assets/badge-licence.svg" alt="Licence: GPL-3.0"></a>
</p>

**Arrack puts Install and Play buttons on Windows games in the normal Mac Steam client.** For Intel and AMD Macs,
Hackintoshes included. No CrossOver, free and open source.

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

## What works

| | |
|---|---|
| 🟢 **Install and Play buttons** | for Windows games in Mac Steam |
| 🟢 **Steam features in games** | 64-bit and 32-bit |
| 🟡 **DirectX 11** | World of Tanks is playable, with menu glitches and rare freezes |
| 🟠 **DirectX 12** | [experimental](docs/dx12.md): the Shadow of the Tomb Raider demo runs at about 60 fps on an RX 6800 XT, no other games tried yet |
| 🔴 **Kernel anti-cheat** | not working, and Arrack will never try to get around it |
| ⚪ **Apple Silicon** | not supported, use [NotProton](https://github.com/NotProtonNot/NotProton) |

Tested on one machine so far: a Hackintosh with an AMD Radeon RX 6000-series card, on macOS 26.

## why

ok so hackintosh has been a thing for like 20 years and somehow you still can't just press play on a windows game in steam. how

people have reverse engineered wifi drivers for this. there are guides for getting sleep to work that are longer than my thesis would've been. but ask about games and it's always "just dual boot bro". i KNOW i can dual boot. i don't want to reboot my pc to play one match of world of tanks

linux has had proton since 2018. there's an app that runs pc games on an iphone now. apple made their own thing for running windows games and it's apple silicon only so that's us fucked, thanks

and then it turns out the steam play stuff is already IN mac steam. it's just turned off. it's been sitting there the whole time

anyway i got annoyed enough to do something about it. it's buggy, it hard froze my pc once and i was not calm about it. but the play button works

it's called arrack because arrack is a southeast asian spirit and this runs on wine. if you have a real mac with an M chip go use [NotProton](https://github.com/NotProtonNot/NotProton), this isn't for you

## Similar projects

- **Apple Silicon, inside Mac Steam:** [NotProton](https://github.com/NotProtonNot/NotProton), [Bridgeplay](https://github.com/raymondchins/Bridgeplay),
  [macos-steam](https://github.com/Superd22/macos-steam) and [hadron](https://github.com/Broyojo/hadron)
- **Intel Macs and Hackintoshes, with its own launcher:** [MAC-TONIUM](https://github.com/N1rt0nG1thub/MAC-TONIUM)

## Credits

**Arrack is built on top of many stolen codes.**

- **[Wine](https://www.winehq.org)**, in [Gcenx's Mac build](https://github.com/Gcenx/macOS_Wine_builds) (LGPL-2.1 or later)
- **[DXMT](https://github.com/3Shain/dxmt)** by Feifan He (LGPL-2.1 or later)
- **[NotProton](https://github.com/NotProtonNot/NotProton)**, for the idea behind the add-on and the Mac version of the Steam bridge
- **[Valve's Proton](https://github.com/ValveSoftware/Proton)**, for the Steam bridge itself, `lsteamclient`
- **[Blacksmith](https://github.com/frumplethrall/Blacksmith.vineyard)**, for fast sync (LGPL-2.1)
- **[llvm-mingw](https://github.com/mstorsjo/llvm-mingw)**, the Windows compiler
- **[Madeira](https://github.com/willfaust/Madeira)**, for the inspiration, and for pointing us to two DXMT bugs
- **[MAC-TONIUM](https://github.com/N1rt0nG1thub/MAC-TONIUM)** by N1rt0nG1thub (MIT), for the [launcher ideas](docs/launcher.md) we plan to use: the game
  library, the anti-cheat warning, the log reader and the Hackintosh check

**Licences:** our own code is under [GPL-3.0](LICENSE). The patches to Wine and DXMT are under
[LGPL-2.1 or later](LICENSES/LGPL-2.1.txt). `lsteamclient` is under Valve's Steamworks SDK licence, so it isn't in this
repository: setup downloads it from Valve and NotProton. Read that licence before publishing a build that contains it.

Steam and Proton are trademarks of Valve Corporation. World of Tanks is a trademark of Wargaming, which has nothing to do with
this project. Other names belong to their owners.
