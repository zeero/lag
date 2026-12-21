import Foundation

/// Best-effort summary of the human-readable launchctl print format.
/// Only direct service fields are considered; nested dictionaries may contain
/// unrelated state, PID or environment values.
struct StatusSummary {
    let fields: [String: String]?
    let agent: Agent

    init(agent: Agent, output: String?) {
        self.agent = agent
        fields = output.map(Self.parse)
    }

    static func parse(_ output: String) -> [String: String] {
        let lines = output.components(separatedBy: .newlines)
        guard let root = lines.firstIndex(where: {
            !$0.hasPrefix(" ") && !$0.hasPrefix("\t") && $0.hasSuffix(" = {")
        }) else { return [:] }

        let body = lines.dropFirst(root + 1).prefix(while: { $0 != "}" })
        // launchctl uses tabs, but also accept space-indented output.
        let entries = body.compactMap { line -> (Int, String)? in
            let indent = line.prefix(while: { $0 == " " || $0 == "\t" }).count
            let content = line.trimmingCharacters(in: .whitespaces)
            return indent > 0 && !content.isEmpty ? (indent, content) : nil
        }
        guard let depth = entries.map({ $0.0 }).min() else { return [:] }
        let keys: Set<String> = [
            "state", "pid", "runs", "last exit code", "last terminating signal",
            "successive crashes", "program", "path", "stdout path", "stderr path"
        ]
        var fields: [String: String] = [:]
        for (indent, line) in entries where indent == depth {
            guard let separator = line.range(of: " = ") else { continue }
            let key = String(line[..<separator.lowerBound])
            let value = String(line[separator.upperBound...])
            guard keys.contains(key), !value.isEmpty, value != "{" else { continue }
            fields[key] = value
        }
        return fields
    }

    func rendered(color: Bool = false) -> String {
        func paint(_ value: String, _ code: Int) -> String {
            color ? "\u{001B}[\(code)m\(value)\u{001B}[0m" : value
        }
        func row(_ label: String, _ value: String) -> String {
            "  " + label.padding(toLength: 13, withPad: " ", startingAt: 0) + value
        }
        let state = fields?["state"]
        let title: String
        if fields == nil {
            title = paint("○ Unloaded", 90)
        } else {
            switch state {
            case "running": title = paint("● Running", 32)
            case "waiting": title = paint("○ Waiting", 33)
            case "not running": title = paint("○ Not running", 33)
            case .some(let value): title = paint("○ \(value)", 33)
            case nil: title = paint("○ Unknown", 33)
            }
        }

        var lines = [title + "  " + agent.label,
                     row("Registration", fields == nil ? "Unloaded" : "Loaded")]
        if let fields {
            lines.append(row("PID", fields["pid"] ?? "—"))
            lines.append(row("Runs", fields["runs"] ?? "—"))
            let exit = fields["last exit code"] ?? fields["last terminating signal"] ?? "—"
            let failed = Int(exit).map { $0 != 0 } ?? (fields["last terminating signal"] != nil)
            lines.append(row("Last exit", failed ? paint(exit, 31) : exit))
            if let crashes = fields["successive crashes"], crashes != "0" {
                lines.append(row("Crashes", crashes))
            }
            if let program = fields["program"] {
                lines.append(row("Program", program))
            }
        }
        lines.append(row("Plist", fields?["path"] ?? agent.path.path))
        if let stdout = fields?["stdout path"] { lines.append(row("Stdout", stdout)) }
        if let stderr = fields?["stderr path"] { lines.append(row("Stderr", stderr)) }
        return lines.joined(separator: "\n")
    }
}
