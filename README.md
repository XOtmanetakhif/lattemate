# LatteMate

*By the GridMate team.*

A small menu-bar app for Mac. Turn it on when you leave Claude (or any long job) working: the Mac stays awake and locks, the screen goes off, the sound is muted and Bluetooth is switched off. Your apps keep running and Wi-Fi stays on.

Needs macOS 14 or newer. Works on Apple Silicon and Intel Macs.

## Install

Open Terminal, paste this line and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/XOtmanetakhif/lattemate/main/install.sh | bash
```

It downloads the latest release, puts `LatteMate.app` in Applications and opens it. A 🧋 icon appears in the menu bar.

## Update

Right-click 🧋 and choose **Update LatteMate**, or run this in Terminal and confirm:

```bash
open lattemate://update
```

LatteMate restarts on the latest version. Updates are never automatic: nothing is downloaded until you ask.

Coming from the old **Latte** app (1.3 or older)? Run the install line above once; it replaces Latte with LatteMate.

## Use

- Click 🧋 to turn it on (it looks dimmed while off). Click again to turn it off.
- Right-click 🧋 to choose what it does (lock, lid closed, screen off, mute, Bluetooth off) or to quit.
- To have LatteMate open by itself when you log in, right-click 🧋 and tick **Start at login**.
- Turning it on locks the Mac, so you need your password to get back in. Apps that are running keep working behind the lock screen.
- The first time, macOS asks for permission to use Bluetooth. Click Allow.
- When you wake the screen, Bluetooth comes back on. Sound comes back when you turn LatteMate off.
- You can close the lid: the Mac keeps working. The first time you turn LatteMate on it asks for your Mac password once to allow this. If you cancel, LatteMate still works but the Mac sleeps when the lid closes.
- With the lid closed the Mac cannot cool as well. Don't put it in a bag or on a bed while LatteMate is on.

## Widget (optional)

Right-click the desktop, choose **Edit Widgets** and search for "LatteMate". If it is not in the list, use the menu-bar 🧋 instead.

## Uninstall

```bash
pkill -x LatteMate; rm -rf /Applications/LatteMate.app
sudo rm -f /etc/sudoers.d/lattemate /etc/sudoers.d/latte   # only if you allowed the lid-closed mode
```

## Build from source

Needs only the Xcode Command Line Tools (`xcode-select --install`), not Xcode.

```bash
git clone https://github.com/XOtmanetakhif/lattemate.git
cd lattemate
./build.sh install
```

## Security

- **No data leaves your Mac.** LatteMate collects nothing. Its only network use is downloading an update when you ask for one.
- **Updates are manual and checked.** The installer downloads only over HTTPS from this repository's releases, compares the download with the checksum published next to it, and checks the app is intact before replacing anything. If a check fails, nothing is installed.
- **You are trusting this repository.** The app is not signed or notarized by Apple, so the checks above cannot protect you if this GitHub account were taken over. The full source is here if you prefer to read it and build it yourself.
- **If the lock fails, you are told.** Should macOS ever refuse to lock, LatteMate shows a warning and leaves the screen on instead of letting you walk away from an unlocked Mac.
- **Links.** Other apps and web pages can open `lattemate://on`, `off` and `toggle` (browsers ask first). The worst they can do is switch LatteMate on, which locks your Mac, or off. `lattemate://update` always asks before installing.

## Good to know

- This is a homemade app. It is not signed with an Apple developer account; installing with the line above avoids the macOS "unverified developer" block.
- Lid-closed mode needs root, so the one-time password installs a small rule in `/etc/sudoers.d/lattemate`. It lets your user run exactly two commands without a password, `pmset -a disablesleep 1` and `pmset -a disablesleep 0`, and nothing else.
- Bluetooth is switched with a private macOS call (the same one `blueutil` uses), so a future macOS update could break that part.
