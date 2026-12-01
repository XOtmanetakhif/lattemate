import Foundation

// Adds or removes LatteMate's three hooks in Claude Code's settings file
// (~/.claude/settings.json). Everything else in the file is kept (keys end up sorted), a
// backup of the previous version is written first, and anything unexpected aborts with
// the file untouched.
enum ClaudeHooks {
    static let script = "/Applications/LatteMate.app/Contents/Resources/claude-hook.sh"
    // Claude Code event -> what the hook script records.
    static let events = ["UserPromptSubmit": "busy", "Stop": "idle", "SessionEnd": "end"]

    // Does nothing, quietly, if LatteMate has been removed.
    static func command(_ mode: String) -> String {
        "[ -x '\(script)' ] && '\(script)' \(mode); true"
    }

    static func update(settings: URL, install: Bool) throws {
        let url = settings.resolvingSymlinksInPath()
        var root: [String: Any] = [:]
        if FileManager.default.fileExists(atPath: url.path) {
            let data = try Data(contentsOf: url)
            guard let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw CocoaError(.fileReadCorruptFile)
            }
            root = parsed
            try data.write(to: url.appendingPathExtension("lattemate-backup"), options: .atomic)
        } else if !install {
            return
        }

        var hooks: [String: Any] = [:]
        if let existing = root["hooks"] {
            guard let dictionary = existing as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
            hooks = dictionary
        }
        for (event, mode) in events {
            var groups: [[String: Any]] = []
            if let existing = hooks[event] {
                guard let array = existing as? [[String: Any]] else { throw CocoaError(.fileReadCorruptFile) }
                // Drop our own entry (so installing twice never duplicates it); keep everyone else's.
                groups = array.filter { group in
                    !((group["hooks"] as? [[String: Any]] ?? []).contains { ($0["command"] as? String ?? "").contains(script) })
                }
            }
            if install {
                groups.append(["hooks": [["type": "command", "command": command(mode), "timeout": 5]]])
            }
            if groups.isEmpty { hooks.removeValue(forKey: event) } else { hooks[event] = groups }
        }
        if hooks.isEmpty { root.removeValue(forKey: "hooks") } else { root["hooks"] = hooks }

        let output = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try output.write(to: url, options: .atomic)
    }
}
