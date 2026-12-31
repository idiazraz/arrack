# Mods

Close the game and open its page in Arrack. **Drop the mod anywhere on that page**, or use **Mods → Add mod…**.

| You have | What Arrack does |
| --- | --- |
| A mod manager or installer (`.exe`, `.msi`) | Runs it in that game's own Windows folder. Programs it adds to the Start menu then appear under **Mods** with an **Open** button. |
| A mod (`.zip`, `.7z`, `.rar` or a folder) | Puts it in the game's folder and lists it with a **Remove…** button. |
| A single mod file (`.dll`, `.asi`, `.ini`, `.wotmod`, `.pak`) | Puts it where that kind of file belongs. If Arrack doesn't know the place, it says so and changes nothing. |

You can also place files yourself: **More → Show game files** opens the game's folder in Finder. Arrack doesn't list or remove those.

**Windows mod managers find your Steam games by themselves.** Arrack gives them Steam's list of game folders the way Windows has it. A manager that looks for games another way may ask for the folder: your Mac's files are on drive `Z:`.

**Mod loaders need no launch options.** Files such as `winhttp.dll`, `version.dll` or `dinput8.dll` next to the game are used instead of Wine's own.

## Vortex and Nexus Mods

[Vortex](https://www.nexusmods.com/about/vortex/) replaced Nexus Mod Manager.

1. Drop `vortex-setup-….exe` on the game's page. It installs without questions and opens.
2. Sign in to Nexus Mods in Vortex and add the game.
3. Press **Mod Manager Download** on the Nexus website. Your browser asks to open Arrack, which passes the link to Vortex and opens Vortex if it's closed.

Vortex is installed separately for each game. If more than one could take a link, Arrack asks which game it's for. After Vortex updates itself, close it and open it from **Mods** again, or its window stays blank.

## Mods without a manager

- A folder that only wraps the game's own layout is dropped. Mods for The Witcher 3, Unreal games and World of Tanks go into the folders those games use.
- [Thunderstore](https://thunderstore.io) packages go into the folders BepInEx expects. Install the game's BepInEx package first. Arrack doesn't download the other mods a package needs.
- **Remove** puts back the game files a mod replaced. Files changed since then, such as a mod's settings, are kept.
- Two mods that write the same file are refused, as are mods with links or paths outside the game.
- Mods that ask what to install (FOMOD) need a manager such as Vortex.

Steam's Workshop is handled by Steam and the game.

## World of Tanks

Use [Aslain's](https://aslain.com) **WoT Mod Manager**: drop its setup on the game's page, pick your mods and press **Install**. It finds the Steam version of the game. Open it again from **Mods** after a game update, since World of Tanks uses a new mod folder for every version.

The older all-in-one installer also runs. It clears the game's mod folders when it installs.

## Before you use mods

Mods are programs made by other people, so get them from their official pages. Many online games forbid them, and anti-cheat can block the game or ban your account. Arrack warns when it finds anti-cheat, but it can't tell which mods a game allows.

## From Terminal

```sh
c=~/Library/Application\ Support/Steam/steamapps
bin/arrack-mod --compat "$c/compatdata/1966720" --game "$c/common/Lethal Company" add ~/Downloads/mod.zip
bin/arrack-mod --compat "$c/compatdata/1966720" --game "$c/common/Lethal Company" list
```

`open NAME` starts an installed mod program and `remove NAME` takes a mod out.

## Tested

On a Ryzen 9 5950X with an RX 6800 XT, macOS 26.7.5, using copies of the games:

| | Result |
| --- | --- |
| Aslain's WoT Mod Manager 1.3.71 | Found World of Tanks 2.4.2.2 and installed an icon mod, which showed in a replay on the AccelVK engine |
| BepInEx 5.4.23.6 | Started in Lethal Company |
| Vortex 2.12.0 | Found The Witcher 3, installed a test mod and received a Nexus link. Downloading from Nexus is untested, as it needs an account. It crashed once in testing for an unknown reason. |

The Witcher 3 itself doesn't run on Arrack, so its mod was only checked as files. Other games and managers are untested, and so are graphics mods such as ReShade.
