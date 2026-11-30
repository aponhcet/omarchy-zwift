# Zwift on Omarchy

Unofficial installer for [Zwift](https://www.zwift.com/) on [Omarchy](https://omarchy.org/). Zwift publishes no Linux build. This installs the Windows game from Zwift's CDN and runs it with Wine.

It is not made or supported by Zwift or Omarchy.

## Install

Open a terminal and run:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/aponhcet/omarchy-zwift/main/install.sh)
```

The command asks for your password when it installs packages. The first run downloads about 5 GB. When it finishes, Zwift is in the app launcher.

To read the script before it runs, clone the repo and start `install.sh` yourself. That is the same installer.

## Play

Open **Zwift** in the app launcher, or run `zwift-start`.

Sign in inside the game. Each later start checks for a game update first. A progress window appears only when there is something to download. Cancel leaves the old version unstarted.

Pair a Wi-Fi trainer on the same network, then choose Power Source. Bluetooth sensors and controllers pair through the Zwift Companion app. ANT+ is not set up.

Leave the in-game movie button off. Wine cannot encode those clips, and the game can crash while it finishes one. The launcher turns that saved setting off before each start.

## If something looks wrong

- The picture stays tiny. Wine does not report a real GPU name, so Zwift may pick the basic profile. Run `zwift-bootstrap graphics ultra`, then start the game again. `basic`, `medium`, and `high` work the same way. `zwift-bootstrap graphics auto` returns to the automatic choice.
- The window disappears after you unplug a monitor, and the game is still running. Run `zwift-show`.
- A dialog says "Could not run Update process". Start the game with `zwift-start`, then press Enter to dismiss the dialog.
- An external screen on a hybrid NVIDIA laptop flickers under load. That is Hyprland copying frames from the Intel GPU onto the NVIDIA output. This installer does not change which GPU the desktop uses.

## What it installs

- `wine-staging`, `winetricks`, and `cabextract` from Arch
- `zwift-bootstrap-bin` from the AUR, which downloads and updates the game
- DXVK 3.1.1 in the Wine prefix, so the game renders with Vulkan
- A native `d3dcompiler_47`, so the pairing screen can draw
- A Hyprland rule that keeps Zwift opaque and tiled, and leaves Super shortcuts to the desktop

The game files live in `~/.local/share/zwift`. The Wine prefix lives in `~/.local/share/zwift-wine`.

## Uninstall

Quit Zwift, then run:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/aponhcet/omarchy-zwift/main/uninstall.sh)
```

It asks before removing anything. It deletes the game files, the Wine prefix, the launchers, the menu entry, and the Hyprland rule. It also removes the `zwift-bootstrap-bin` package when that package is installed.

Wine stays installed. Rides and settings in `~/Documents/Zwift` stay unless you answer yes to the second question.
