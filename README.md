# Latte

*By the GridMate team.*

A small menu-bar app for Mac. Turn it on when you leave Claude (or any long job) working: the Mac stays awake and locks, the screen goes off, the sound is muted and Bluetooth is switched off. Your apps keep running and Wi-Fi stays on.

Needs macOS 14 or newer. Works on Apple Silicon and Intel Macs.

## Install

Open Terminal, paste this line and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/XOtmanetakhif/latte/main/install.sh | bash
```

It downloads the latest release, puts `Latte.app` in Applications and opens it. A 🧋 icon appears in the menu bar.

## Update

Right-click 🧋 and choose **Update Latte**, or run this in Terminal:

```bash
open latte://update
```

Latte restarts on the latest version. (On version 1.2 or older, run the install line again instead.)

## Use

- Click 🧋 to turn it on (it looks dimmed while off). Click again to turn it off.
- Right-click 🧋 to choose what it does (lock, lid closed, screen off, mute, Bluetooth off) or to quit.
- To have Latte open by itself when you log in, right-click 🧋 and tick **Start at login**.
- Turning it on locks the Mac, so you need your password to get back in. Apps that are running keep working behind the lock screen.
- The first time, macOS asks for permission to use Bluetooth. Click Allow.
- When you wake the screen, Bluetooth comes back on. Sound comes back when you turn Latte off.
- You can close the lid: the Mac keeps working. The first time you turn Latte on it asks for your Mac password once to allow this. If you cancel, Latte still works but the Mac sleeps when the lid closes.
- With the lid closed the Mac cannot cool as well. Don't put it in a bag or on a bed while Latte is on.

## Widget (optional)

Right-click the desktop, choose **Edit Widgets** and search for "Latte". If it is not in the list, use the menu-bar 🧋 instead.

## Uninstall

```bash
open "latte://off"; sleep 2; pkill -x Latte; rm -rf /Applications/Latte.app
sudo rm -f /etc/sudoers.d/latte   # only if you allowed the lid-closed mode
```

## Build from source

Needs only the Xcode Command Line Tools (`xcode-select --install`), not Xcode.

```bash
git clone https://github.com/XOtmanetakhif/latte.git
cd latte
./build.sh install
```

## Good to know

- This is a homemade app. It is not signed with an Apple developer account; installing with the line above avoids the macOS "unverified developer" block.
- Lid-closed mode needs root, so the one-time password installs a small rule in `/etc/sudoers.d/latte`. It lets your user run exactly two commands without a password, `pmset -a disablesleep 1` and `pmset -a disablesleep 0`, and nothing else.
- Bluetooth is switched with a private macOS call (the same one `blueutil` uses), so a future macOS update could break that part.
