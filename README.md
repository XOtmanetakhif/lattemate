# Latte

A small menu-bar app for Mac. Turn it on when you leave Claude (or any long job) working: the Mac stays awake and locks, the screen goes off, the sound is muted and Bluetooth is switched off. Your apps keep running and Wi-Fi stays on.

Needs macOS 14 or newer. Works on Apple Silicon and Intel Macs.

## Install

Open Terminal, paste this line and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/XOtmanetakhif/latte/main/install.sh | bash
```

It downloads the latest release, puts `Latte.app` in Applications and opens it. A 🧋 icon appears in the menu bar. Run the same line again to update.

## Use

- Click 🧋 to turn it on (it looks dimmed while off). Click again to turn it off.
- Right-click 🧋 to choose what it does (lock, screen off, mute, Bluetooth off) or to quit.
- Turning it on locks the Mac, so you need your password to get back in. Apps that are running keep working behind the lock screen.
- The first time, macOS asks for permission to use Bluetooth. Click Allow.
- When you wake the screen, Bluetooth comes back on. Sound comes back when you turn Latte off.
- Keep the lid open. Closing the lid puts the Mac to sleep.

## Widget (optional)

Right-click the desktop, choose **Edit Widgets** and search for "Latte". If it is not in the list, use the menu-bar 🧋 instead.

## Uninstall

```bash
open "latte://off"; sleep 2; pkill -x Latte; rm -rf /Applications/Latte.app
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
- Bluetooth is switched with a private macOS call (the same one `blueutil` uses), so a future macOS update could break that part.
