import AppKit
import IOKit.ps
import IOKit.pwr_mgt
import ServiceManagement
import WidgetKit
import notify

let stateName = "local.lattemate.state"
let osascript = "/usr/bin/osascript"

@discardableResult
func run(_ path: String, _ args: String...) -> String {
    let p = Process()
    let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return "" }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let defaults = UserDefaults.standard
    // Two ways to switch on. "away": lock and keep working, doing whatever is ticked under Advanced.
    // "awake": keep the Mac and its screen awake and touch nothing else.
    // The first five options are what Away does; the last sits under "Turn off automatically".
    let options = [("lock", "Lock the Mac"), ("lidClosed", "Stay awake with the lid closed"), ("displayOff", "Turn display off"),
                   ("mute", "Mute sound"), ("lowPower", "Battery saving mode"), ("claudeStop", "When Claude finishes")]
    var token: Int32 = 0
    var assertion: IOPMAssertionID = 0
    var isOn = false
    var didMute = false
    var isAsking = false
    var didDisableLidSleep = false
    var onSince: Date?
    var guardTimer: Timer?
    var stopNote: String?   // why LatteMate last turned itself off, shown in the menu
    // Written by claude-hook.sh: one file per working Claude Code session, plus the time of the last finish.
    let claudeDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/LatteMate/claude")
    // For automated checks only: started with LATTEMATE_TEST set, switching on skips the Yes/No question.
    let testMode = ProcessInfo.processInfo.environment["LATTEMATE_TEST"] != nil
    let sigterm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)

    func applicationWillFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: [
            "lock": true, "lidClosed": true, "displayOff": true, "mute": true, "lowPower": false,
            "batteryStopPercent": 20, "offAfterHours": 0.0, "lastMode": "away",
            "claudeStop": false, "claudeStopGraceSeconds": 300.0,
        ])
        // Before the two modes, ticking one option silently unticked others, so saved values from
        // then are not real choices: start Away from its defaults once.
        if defaults.integer(forKey: "settingsVersion") < 2 {
            ["lock", "lidClosed", "displayOff", "mute", "keepScreenOn", "batteryStop", "heatStop"].forEach { defaults.removeObject(forKey: $0) }
            defaults.set(2, forKey: "settingsVersion")
        }
        notify_register_check(stateName, &token)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        // Being asked to stop (kill, installer) goes through the normal quit, which switches everything back.
        signal(SIGTERM, SIG_IGN)
        sigterm.setEventHandler { NSApp.terminate(nil) }
        sigterm.resume()
        // Safety net: if LatteMate died while on, don't leave the Mac unable to sleep with the lid
        // closed, or stuck in battery saving mode.
        setPower("disablesleep", false)
        restoreLowPower()
        refresh()
    }

    // Two settings only root can change: "disablesleep" (closing the lid normally sleeps the Mac
    // no matter what) and "lowpowermode" (battery saving). Works without a password once the
    // rule below is installed.
    @discardableResult
    func setPower(_ setting: String, _ on: Bool) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        p.arguments = ["-n", "/usr/bin/pmset", "-a", setting, on ? "1" : "0"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    // One-time setup, asks for the admin password: lets this user run exactly those four
    // pmset commands (and nothing else) as root. The rule is syntax-checked before it is installed.
    func installRule() -> Bool {
        // The user name goes into a command that runs as root: refuse anything but a plain account name.
        guard NSUserName().range(of: "^[A-Za-z0-9_][A-Za-z0-9._-]*$", options: .regularExpression) != nil else { return false }
        let rule = "\(NSUserName()) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a lowpowermode 0, /usr/bin/pmset -a lowpowermode 1"
        let shell = "T=$(mktemp) && echo '\(rule)' > $T && /usr/sbin/visudo -cf $T && /usr/bin/install -m 440 -o root -g wheel $T /etc/sudoers.d/lattemate; S=$?; rm -f $T; exit $S"
        let source = "do shell script \"\(shell)\" with prompt \"LatteMate needs your password once so it can keep the Mac awake with the lid closed and switch battery saving mode.\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        return error == nil
    }

    func restoreLowPower() {
        guard defaults.bool(forKey: "restoreLowPower") else { return }
        setPower("lowpowermode", false)
        defaults.set(false, forKey: "restoreLowPower")
    }

    func batteryStatus() -> (percent: Int, onBattery: Bool)? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let list = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return (current * 100 / max, d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue)
        }
        return nil
    }

    var batteryIsLow: Bool {
        guard let battery = batteryStatus() else { return false }
        return battery.onBattery && battery.percent < defaults.integer(forKey: "batteryStopPercent")
    }

    // While on, checked every 30 seconds. The battery and heat stops are not options: nobody
    // wants a dead or overheated Mac.
    func checkGuards() {
        guard isOn, let onSince else { return }
        let hours = defaults.double(forKey: "offAfterHours")
        if hours > 0, Date().timeIntervalSince(onSince) >= hours * 3600 {
            stop("the timer ran out")
        } else if batteryIsLow {
            stop("the battery was low")
        } else if ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue {
            stop("the Mac got too hot")
        } else if defaults.bool(forKey: "claudeStop"), claudeFinished(since: onSince) {
            stop("Claude finished")
        }
    }

    // True when no Claude Code session is working, at least one finished after LatteMate was
    // turned on, and the last finish is older than the grace period (5 minutes).
    func claudeFinished(since start: Date) -> Bool {
        let fm = FileManager.default
        let markers = (try? fm.contentsOfDirectory(at: claudeDir.appendingPathComponent("busy"), includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        // A marker older than a day is a session that died without saying so.
        let working = markers.filter {
            guard let touched = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { return false }
            return Date().timeIntervalSince(touched) < 24 * 3600
        }
        guard working.isEmpty,
              let lastStop = (try? fm.attributesOfItem(atPath: claudeDir.appendingPathComponent("last-stop").path))?[.modificationDate] as? Date
        else { return false }
        return lastStop >= start && Date().timeIntervalSince(lastStop) >= defaults.double(forKey: "claudeStopGraceSeconds")
    }

    // Ticking "Turn off when Claude finishes" adds LatteMate's hooks to Claude Code's settings; unticking removes them.
    func setClaudeStop(_ enable: Bool) {
        if enable {
            let alert = NSAlert()
            alert.messageText = "Let LatteMate know when Claude is working?"
            alert.informativeText = "This adds three hooks to Claude Code's settings (~/.claude/settings.json). A backup of the file is saved next to it. It applies to Claude Code sessions you start from now on."
            alert.addButton(withTitle: "Add")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        do {
            let settings = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
            try ClaudeHooks.update(settings: settings, install: enable)
            defaults.set(enable, forKey: "claudeStop")
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "LatteMate could not change Claude Code's settings"
            alert.informativeText = "~/.claude/settings.json could not be read, so nothing was changed."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    func stop(_ reason: String) {
        let time = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .short)
        setOn(false)
        stopNote = "Turned itself off at \(time): \(reason)"
    }

    // Locks the screen (password needed to get back in); running apps and Wi-Fi are not affected.
    // Private macOS call, the same one the Apple menu's "Lock Screen" uses.
    func lockScreen() {
        typealias LockFunction = @convention(c) () -> Int32
        guard let login = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
              let symbol = dlsym(login, "SACLockScreenImmediate") else { return }
        _ = unsafeBitCast(symbol, to: LockFunction.self)()
    }

    func isScreenLocked() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    // The lock uses a private macOS call that an update could remove. Never leave the user
    // believing an unlocked, awake Mac is locked.
    func warnNotLocked() {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "LatteMate could not lock your Mac"
        alert.informativeText = "Your Mac is still unlocked. Lock it yourself with Control-Command-Q before you leave."
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    // An update asked for from outside the app (a link, another program): ask before installing anything.
    func confirmUpdate() {
        let alert = NSAlert()
        alert.messageText = "Update LatteMate?"
        alert.informativeText = "This downloads and installs the latest version from GitHub."
        alert.addButton(withTitle: "Update")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { update() }
    }

    // Switching on asks Yes/No when the Mac is about to lock, and always when the request comes
    // from outside the menu (widget, link), so nothing else can switch it on silently.
    // Switching off never asks.
    func requestOn(_ mode: String, fromMenu: Bool) {
        guard !isOn, !isAsking else { return }
        defaults.set(mode, forKey: "lastMode")
        if testMode { setOn(true); return }
        isAsking = true
        defer { isAsking = false }
        if batteryIsLow {   // it would switch itself off within 30 seconds, after locking the Mac
            let alert = NSAlert()
            alert.messageText = "The battery is too low"
            alert.informativeText = "LatteMate turns itself off below \(defaults.integer(forKey: "batteryStopPercent"))% battery. Plug the Mac in first."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            return
        }
        let away = mode == "away"
        if fromMenu && !(away && defaults.bool(forKey: "lock")) { setOn(true); return }
        var actions: [String] = []
        if away && defaults.bool(forKey: "lock") { actions.append("lock") }
        if away && defaults.bool(forKey: "displayOff") { actions.append("turn the screen off") }
        if away && defaults.bool(forKey: "mute") { actions.append("mute the sound") }
        if away && defaults.bool(forKey: "lowPower") { actions.append("use battery saving mode") }
        if !away { actions.append("keep the screen on") }
        let alert = NSAlert()
        alert.messageText = "Turn LatteMate on?"
        alert.informativeText = actions.isEmpty
            ? "Your Mac will stay awake."
            : "Your Mac will stay awake and " + ListFormatter.localizedString(byJoining: actions) + ". Your apps keep running."
        alert.addButton(withTitle: "Yes")
        alert.addButton(withTitle: "No")
        NSApp.activate(ignoringOtherApps: true)   // only now: switching on without a question must not steal focus
        if alert.runModal() == .alertFirstButtonReturn { setOn(true) }
    }

    @objc func turnOnAway() { requestOn("away", fromMenu: true) }
    @objc func turnOnAwake() { requestOn("awake", fromMenu: true) }
    @objc func turnOff() { setOn(false) }

    // One line for the top of the menu: what LatteMate is doing, or why it last stopped.
    var statusLine: String {
        guard isOn, let onSince else { return stopNote ?? "Off" }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute]
        formatter.unitsStyle = .abbreviated
        var line = "On · \(defaults.string(forKey: "lastMode") == "awake" ? "Stay awake" : "Away") · \(formatter.string(from: Date().timeIntervalSince(onSince)) ?? "")"
        let hours = defaults.double(forKey: "offAfterHours")
        if hours > 0 {
            line += " · turns off at " + DateFormatter.localizedString(from: onSince.addingTimeInterval(hours * 3600), dateStyle: .none, timeStyle: .short)
        }
        return line
    }

    // "Start at login" in the menu: off until the user ticks it.
    @objc func toggleLoginItem(_ sender: NSButton) {
        if sender.state == .on {
            try? SMAppService.mainApp.register()
        } else {
            try? SMAppService.mainApp.unregister()
        }
        sender.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    // Runs the public installer: it switches LatteMate off, replaces the app with the latest
    // release and reopens it. The installer outlives this process.
    @objc func update() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = ["-c", "curl -fsSL https://raw.githubusercontent.com/XOtmanetakhif/lattemate/main/install.sh | bash"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }

    // Widget tap and Terminal: lattemate://toggle | on | off | update. Switching on this way
    // uses the mode used last and always asks first.
    func application(_ application: NSApplication, open urls: [URL]) {
        let lastMode = defaults.string(forKey: "lastMode") ?? "away"
        switch urls.first?.host {
        case "on": requestOn(lastMode, fromMenu: false)
        case "off": setOn(false)
        case "update": confirmUpdate()
        default: if isOn { setOn(false) } else { requestOn(lastMode, fromMenu: false) }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        setOn(false)
    }

    // Any click on the icon only opens the menu; switching on is a deliberate choice inside it.
    @objc func clicked() {
        showMenu()
    }

    // An option row drawn as a checkbox: ticking it does not close the menu, unlike a normal item.
    func checkboxItem(_ title: String, on: Bool, action: Selector, tag: Int = 0) -> NSMenuItem {
        let box = NSButton(checkboxWithTitle: title, target: self, action: action)
        box.state = on ? .on : .off
        box.tag = tag
        box.font = NSFont.menuFont(ofSize: 0)
        box.sizeToFit()
        let row = NSView(frame: NSRect(x: 0, y: 0, width: box.frame.width + 28, height: 24))
        row.autoresizingMask = [.width]
        box.setFrameOrigin(NSPoint(x: 14, y: (24 - box.frame.height) / 2))
        row.addSubview(box)
        let entry = NSMenuItem()
        entry.view = row
        return entry
    }

    func showMenu() {
        let menu = NSMenu()
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        menu.addItem(NSMenuItem(title: "LatteMate \(version) · by the GridMate team", action: nil, keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: statusLine, action: nil, keyEquivalent: ""))
        menu.addItem(.separator())
        let choices: [(String, Selector)] = isOn
            ? [("Turn Off", #selector(turnOff))]
            : [("Away: lock and keep working", #selector(turnOnAway)), ("Stay awake: keep the screen on", #selector(turnOnAwake))]
        for (title, action) in choices {
            let choice = NSMenuItem(title: title, action: action, keyEquivalent: "")
            choice.target = self
            menu.addItem(choice)
        }
        menu.addItem(.separator())
        let autoOff = NSMenu()    // when LatteMate turns itself off
        let advanced = NSMenu()   // what Away mode does
        advanced.addItem(NSMenuItem(title: "Away mode does:", action: nil, keyEquivalent: ""))
        for (index, option) in options.enumerated() {
            let target = option.0 == "claudeStop" ? autoOff : advanced
            target.addItem(checkboxItem(option.1, on: defaults.bool(forKey: option.0), action: #selector(toggleOption(_:)), tag: index))
        }
        autoOff.addItem(NSMenuItem(title: "Always: below \(defaults.integer(forKey: "batteryStopPercent"))% battery, or if the Mac gets too hot", action: nil, keyEquivalent: ""))
        autoOff.addItem(.separator())
        autoOff.addItem(NSMenuItem(title: "After a set time:", action: nil, keyEquivalent: ""))
        for hours in [0, 1, 2, 4, 8] {
            let choice = NSMenuItem(title: hours == 0 ? "Never" : "\(hours) hour\(hours == 1 ? "" : "s")", action: #selector(setTimer(_:)), keyEquivalent: "")
            choice.target = self
            choice.tag = hours
            choice.state = defaults.double(forKey: "offAfterHours") == Double(hours) ? .on : .off
            autoOff.addItem(choice)
        }
        let autoOffItem = NSMenuItem(title: "Turn off automatically", action: nil, keyEquivalent: "")
        autoOffItem.submenu = autoOff
        menu.addItem(autoOffItem)
        let advancedItem = NSMenuItem(title: "Advanced", action: nil, keyEquivalent: "")
        advancedItem.submenu = advanced
        menu.addItem(advancedItem)
        menu.addItem(.separator())
        menu.addItem(checkboxItem("Start at login", on: SMAppService.mainApp.status == .enabled, action: #selector(toggleLoginItem(_:))))
        let updateItem = NSMenuItem(title: "Update LatteMate", action: #selector(update), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit LatteMate", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc func toggleOption(_ sender: NSButton) {
        let key = options[sender.tag].0
        if key == "claudeStop" {
            // This one changes another program's settings: close the menu and ask first.
            let enable = sender.state == .on
            sender.enclosingMenuItem?.menu?.cancelTracking()
            DispatchQueue.main.async { self.setClaudeStop(enable) }
        } else {
            defaults.set(sender.state == .on, forKey: key)
        }
    }

    @objc func setTimer(_ sender: NSMenuItem) {
        defaults.set(Double(sender.tag), forKey: "offAfterHours")
    }

    func setOn(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        if on {
            // Both modes keep the Mac (and Claude) running. Stay awake also holds the screen on and
            // stops there; only Away applies the options below.
            let away = defaults.string(forKey: "lastMode") != "awake"
            let kind = away ? kIOPMAssertionTypePreventUserIdleSystemSleep : kIOPMAssertionTypePreventUserIdleDisplaySleep
            IOPMAssertionCreateWithName(
                kind as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "LatteMate" as CFString,
                &assertion)
            if away && defaults.bool(forKey: "lidClosed") {
                if setPower("disablesleep", true) || (installRule() && setPower("disablesleep", true)) {
                    didDisableLidSleep = true
                } else {
                    defaults.set(false, forKey: "lidClosed")   // password declined: don't ask again
                }
            }
            if away && defaults.bool(forKey: "lowPower"), !ProcessInfo.processInfo.isLowPowerModeEnabled {
                if setPower("lowpowermode", true) || (installRule() && setPower("lowpowermode", true)) {
                    defaults.set(true, forKey: "restoreLowPower")   // remembered on disk so a crash can't leave it on
                } else {
                    defaults.set(false, forKey: "lowPower")   // password declined: don't ask again
                }
            }
            onSince = Date()
            stopNote = nil
            let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.checkGuards() }
            RunLoop.main.add(timer, forMode: .common)
            guardTimer = timer
            if away && defaults.bool(forKey: "mute"), run(osascript, "-e", "output muted of (get volume settings)") != "true" {
                run(osascript, "-e", "set volume with output muted")
                didMute = true
            }
            let wantsLock = away && defaults.bool(forKey: "lock")
            let wantsDisplayOff = away && defaults.bool(forKey: "displayOff")
            if wantsLock { lockScreen() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                guard self.isOn else { return }
                if wantsLock && !self.isScreenLocked() {
                    self.warnNotLocked()   // display stays on so the warning is seen
                } else if wantsDisplayOff {
                    run("/usr/bin/pmset", "displaysleepnow")
                }
            }
        } else {
            IOPMAssertionRelease(assertion)
            if didMute { run(osascript, "-e", "set volume without output muted") }
            if didDisableLidSleep { setPower("disablesleep", false) }
            restoreLowPower()
            guardTimer?.invalidate()
            guardTimer = nil
            onSince = nil
            didMute = false
            didDisableLidSleep = false
        }
        refresh()
    }

    func refresh() {
        item.button?.title = "🧋"
        item.button?.alphaValue = isOn ? 1 : 0.45   // dimmed while off
        item.button?.toolTip = isOn ? "LatteMate: on" : "LatteMate: off"
        notify_set_state(token, isOn ? 1 : 0)
        notify_post(stateName)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

@main
enum Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
