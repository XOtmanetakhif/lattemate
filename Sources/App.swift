import AppKit
import IOKit.pwr_mgt
import ServiceManagement
import WidgetKit
import notify

let stateName = "local.latte.state"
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
    let options = [("lock", "Lock the Mac"), ("lidClosed", "Stay awake with the lid closed"), ("displayOff", "Turn display off"), ("mute", "Mute sound"), ("bluetoothOff", "Bluetooth off (keep Wi-Fi)")]
    var token: Int32 = 0
    var assertion: IOPMAssertionID = 0
    var isOn = false
    var didMute = false
    var didBluetoothOff = false
    var didDisableLidSleep = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["lock": true, "lidClosed": true, "displayOff": true, "mute": true, "bluetoothOff": true])
        notify_register_check(stateName, &token)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        // Back at the laptop (screen or Mac wakes): Bluetooth comes back on.
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(restoreBluetooth), name: name, object: nil)
        }
        // Safety net: if Latte died while on, don't leave the Mac unable to sleep with the lid closed.
        setLidSleepDisabled(false)
        refresh()
    }

    // Closing the lid normally sleeps the Mac no matter what; only root can switch that off
    // (pmset disablesleep). Works without a password once the rule below is installed.
    @discardableResult
    func setLidSleepDisabled(_ disabled: Bool) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        p.arguments = ["-n", "/usr/bin/pmset", "-a", "disablesleep", disabled ? "1" : "0"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    // One-time setup, asks for the admin password: lets this user run exactly those two
    // pmset commands (and nothing else) as root. The rule is syntax-checked before it is installed.
    func installLidRule() -> Bool {
        let rule = "\(NSUserName()) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"
        let shell = "T=$(mktemp) && echo '\(rule)' > $T && /usr/sbin/visudo -cf $T && /usr/bin/install -m 440 -o root -g wheel $T /etc/sudoers.d/latte; S=$?; rm -f $T; exit $S"
        let source = "do shell script \"\(shell)\" with prompt \"Latte needs your password once so it can keep the Mac awake with the lid closed.\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        return error == nil
    }

    @objc func restoreBluetooth() {
        guard didBluetoothOff else { return }
        IOBluetoothPreferenceSetControllerPowerState(1)
        didBluetoothOff = false
    }

    // Locks the screen (password needed to get back in); running apps and Wi-Fi are not affected.
    // Private macOS call, the same one the Apple menu's "Lock Screen" uses.
    func lockScreen() {
        typealias LockFunction = @convention(c) () -> Int32
        guard let login = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
              let symbol = dlsym(login, "SACLockScreenImmediate") else { return }
        _ = unsafeBitCast(symbol, to: LockFunction.self)()
    }

    // "Start at login" in the menu: off until the user ticks it.
    @objc func toggleLoginItem() {
        if SMAppService.mainApp.status == .enabled {
            try? SMAppService.mainApp.unregister()
        } else {
            try? SMAppService.mainApp.register()
        }
    }

    // Runs the public installer: it switches Latte off, replaces the app with the latest
    // release and reopens it. The installer outlives this process.
    @objc func update() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = ["-c", "curl -fsSL https://raw.githubusercontent.com/XOtmanetakhif/latte/main/install.sh | bash"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }

    // Widget tap and Terminal: latte://toggle | on | off | update
    func application(_ application: NSApplication, open urls: [URL]) {
        switch urls.first?.host {
        case "on": setOn(true)
        case "off": setOn(false)
        case "update": update()
        default: setOn(!isOn)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        setOn(false)
    }

    @objc func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            setOn(!isOn)
        }
    }

    func showMenu() {
        let menu = NSMenu()
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        menu.addItem(NSMenuItem(title: "Latte \(version) · by the GridMate team", action: nil, keyEquivalent: ""))
        let toggle = NSMenuItem(title: isOn ? "Turn Off" : "Turn On", action: #selector(toggleFromMenu), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)
        menu.addItem(.separator())
        for (index, option) in options.enumerated() {
            let entry = NSMenuItem(title: option.1, action: #selector(toggleOption(_:)), keyEquivalent: "")
            entry.target = self
            entry.tag = index
            entry.state = defaults.bool(forKey: option.0) ? .on : .off
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        let login = NSMenuItem(title: "Start at login", action: #selector(toggleLoginItem), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        let updateItem = NSMenuItem(title: "Update Latte", action: #selector(update), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Latte", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc func toggleFromMenu() { setOn(!isOn) }

    @objc func toggleOption(_ sender: NSMenuItem) {
        let key = options[sender.tag].0
        defaults.set(!defaults.bool(forKey: key), forKey: key)
    }

    func setOn(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        if on {
            // Keeps the Mac (and Claude) running; the display is still allowed to sleep.
            IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Latte" as CFString,
                &assertion)
            if defaults.bool(forKey: "lidClosed") {
                if setLidSleepDisabled(true) || (installLidRule() && setLidSleepDisabled(true)) {
                    didDisableLidSleep = true
                } else {
                    defaults.set(false, forKey: "lidClosed")   // password declined: don't ask again
                }
            }
            if defaults.bool(forKey: "mute"), run(osascript, "-e", "output muted of (get volume settings)") != "true" {
                run(osascript, "-e", "set volume with output muted")
                didMute = true
            }
            if defaults.bool(forKey: "bluetoothOff"), IOBluetoothPreferenceGetControllerPowerState() == 1 {
                IOBluetoothPreferenceSetControllerPowerState(0)
                didBluetoothOff = true
            }
            if defaults.bool(forKey: "lock") { lockScreen() }
            if defaults.bool(forKey: "displayOff") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    if self.isOn { run("/usr/bin/pmset", "displaysleepnow") }
                }
            }
        } else {
            IOPMAssertionRelease(assertion)
            if didMute { run(osascript, "-e", "set volume without output muted") }
            restoreBluetooth()
            if didDisableLidSleep { setLidSleepDisabled(false) }
            didMute = false
            didDisableLidSleep = false
        }
        refresh()
    }

    func refresh() {
        item.button?.title = "🧋"
        item.button?.alphaValue = isOn ? 1 : 0.45   // dimmed while off
        item.button?.toolTip = isOn ? "Latte: on" : "Latte: off"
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
