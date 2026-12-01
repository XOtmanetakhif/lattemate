# LatteMate

*By the GridMate team.*

A small menu-bar app for Mac. Turn it on when you leave Claude (or any long job) working: the Mac stays awake and locks, the screen goes off, and the sound is muted. Your apps keep running, and Wi-Fi and Bluetooth stay on.

Needs macOS 14 or newer. Works on Apple Silicon and Intel Macs.

## Install

Open Terminal, paste this line and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/XOtmanetakhif/lattemate/main/install.sh | bash
```

It downloads the latest release, puts `LatteMate.app` in Applications and opens it. A 🧋 icon appears in the menu bar.

## Update

Click 🧋 and choose **Update LatteMate**, or run this in Terminal and confirm:

```bash
open lattemate://update
```

LatteMate restarts on the latest version. Updates are never automatic: nothing is downloaded until you ask.

Coming from the old **Latte** app (1.3 or older)? Run the install line above once; it replaces Latte with LatteMate.

## Use

- Click 🧋 to open the menu. Choose **Turn On** and answer **Yes**; choose **Turn Off** to stop. The icon looks dimmed while LatteMate is off.
- In the same menu, choose what it does (lock, lid closed, screen off, mute, battery saving mode) or quit. The menu stays open while you tick options.
- To have LatteMate open by itself when you log in, tick **Start at login** in the menu.
- Turning it on locks the Mac, so you need your password to get back in. Apps that are running keep working behind the lock screen.
- Sound comes back when you turn LatteMate off.
- You can close the lid: the Mac keeps working. The first time you turn LatteMate on it asks for your Mac password once to allow this. If you cancel, LatteMate still works but the Mac sleeps when the lid closes.
- With the lid closed the Mac cannot cool as well. Don't put it in a bag or on a bed while LatteMate is on.
- **Battery saving mode** switches macOS Low Power Mode on while LatteMate is on and back when you turn it off. The battery lasts longer, but work runs slower. It needs the same one-time password as the lid.
- LatteMate turns itself off, so the Mac can sleep, when the battery drops below 20% or the Mac gets too hot. You can also pick **Turn off after** 1, 2, 4 or 8 hours. The menu then shows when and why it stopped.
- **Turn off when Claude finishes** (for Claude Code, in the terminal or VS Code). LatteMate turns itself off 5 minutes after the last working Claude Code session has finished its reply. Ticking it adds three hooks to Claude Code's settings and asks you first. Good to know:
  - It only sees Claude Code sessions started after you ticked it.
  - "Finished" means Claude stopped and is waiting for you, also when it stops to ask a question.
  - A job Claude left running in the background after replying is not seen. Use the timer for those.

## Widget (optional)

Right-click the desktop, choose **Edit Widgets** and search for "LatteMate". If it is not in the list, use the menu-bar 🧋 instead.

## Uninstall

If "Turn off when Claude finishes" is ticked, untick it first so the hooks are removed from Claude Code's settings (left in place they do nothing once the app is gone).

```bash
pkill -x LatteMate; rm -rf /Applications/LatteMate.app
sudo rm -f /etc/sudoers.d/lattemate /etc/sudoers.d/latte   # only if you gave your password for the lid or battery saving mode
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
- **Claude Code settings.** Only if you tick "Turn off when Claude finishes", LatteMate adds three hooks to `~/.claude/settings.json`, after saving a backup next to it (`settings.json.lattemate-backup`). The hooks run a small script inside the app that records which sessions are working; it reads nothing else and sends nothing anywhere. Unticking the option removes them.
- **Links.** Other apps and web pages can open `lattemate://` links (browsers ask first). Switching on and updating always ask you first; the only thing a link can do without asking is switch LatteMate off.

## Good to know

- This is a homemade app. It is not signed with an Apple developer account; installing with the line above avoids the macOS "unverified developer" block.
- The lid-closed and battery saving modes need root, so the one-time password installs a small rule in `/etc/sudoers.d/lattemate`. It lets your user run exactly four commands without a password, `pmset -a disablesleep 0` or `1` and `pmset -a lowpowermode 0` or `1`, and nothing else.
