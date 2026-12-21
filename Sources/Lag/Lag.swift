import ArgumentParser
import Foundation
import Darwin

struct Agent: Equatable {
    let label: String
    let path: URL

    var filename: String { path.deletingPathExtension().lastPathComponent }
}

struct LagError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

struct Result {
    let code: Int32
    let output: String
}

struct Controller {
    let domain = "gui/\(getuid())"
    let directory: URL

    init(directory: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/LaunchAgents", isDirectory: true)) {
        self.directory = directory
    }

    func agents() throws -> [Agent] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        let files = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        )
        return files.filter { $0.pathExtension == "plist" }.compactMap { file in
            do {
                let data = try Data(contentsOf: file)
                guard let plist = try PropertyListSerialization.propertyList(
                    from: data, options: [], format: nil
                ) as? [String: Any], let label = plist["Label"] as? String,
                      !label.isEmpty, !label.contains("/") else {
                    throw LagError("Missing or invalid Label")
                }
                return Agent(label: label, path: file)
            } catch {
                writeError("Skipping \(file.lastPathComponent): \(error)")
                return nil
            }
        }.sorted {
            ($0.label, $0.path.path) < ($1.label, $1.path.path)
        }
    }

    static func resolve(_ name: String, from agents: [Agent]) throws -> Agent {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw LagError("Specify a service name.")
        }
        let exact = agents.filter { $0.label == name || $0.filename == name }
        let matches = exact.isEmpty
            ? agents.filter { $0.label.localizedCaseInsensitiveContains(name)
                           || $0.filename.localizedCaseInsensitiveContains(name) }
            : exact
        guard matches.count == 1, let agent = matches.first else {
            if matches.isEmpty { throw LagError("No matching agent: \(name)") }
            throw LagError("Ambiguous agent: \(name)\n" + matches.map {
                "  \($0.label) (\($0.path.lastPathComponent))"
            }.joined(separator: "\n"))
        }
        guard agents.filter({ $0.label == agent.label }).count == 1 else {
            throw LagError("Duplicate Label: \(agent.label). Resolve duplicate plists first.")
        }
        return agent
    }

    func target(_ agent: Agent) -> String { "\(domain)/\(agent.label)" }

    func launchctl(_ arguments: [String]) throws -> Result {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        task.arguments = arguments
        task.standardOutput = pipe
        task.standardError = pipe
        try task.run()
        pipe.fileHandleForWriting.closeFile()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return Result(code: task.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }

    @discardableResult
    func checked(_ arguments: [String]) throws -> Result {
        let result = try launchctl(arguments)
        guard result.code == 0 else {
            throw LagError("launchctl \(arguments.joined(separator: " ")) failed (\(result.code)):\n\(result.output)")
        }
        return result
    }

    func checkDomain() throws { try checked(["print", domain]) }

    func registered(_ agent: Agent) throws -> Bool {
        let result = try launchctl(["print", target(agent)])
        if result.code == 0 { return true }
        // launchctl uses exit status 113 for a missing service on modern macOS.
        // Fail closed for other errors rather than assuming the service is absent.
        if result.code == 113 { return false }
        throw LagError("Could not inspect \(agent.label) (\(result.code)):\n\(result.output)")
    }

    func start(_ agent: Agent, restart: Bool = false) throws {
        if try !registered(agent) {
            try checked(["bootstrap", domain, agent.path.path])
            try checked(["kickstart", target(agent)])
        } else {
            try checked(["kickstart"] + (restart ? ["-k"] : []) + [target(agent)])
        }
    }

    func stop(_ agent: Agent) throws {
        if try registered(agent) {
            try checked(["bootout", target(agent)])
        }
    }
}

func writeError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

@main
struct Lag: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "A simpler CLI for your macOS LaunchAgents.",
        version: "0.2.0",
        subcommands: [List.self, Status.self, Start.self, Stop.self, Restart.self],
        defaultSubcommand: List.self
    )
}

struct List: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List agents in ~/Library/LaunchAgents.")
    func run() throws {
        let controller = Controller()
        let agents = try controller.agents()
        guard !agents.isEmpty else { print("No LaunchAgents found."); return }
        try controller.checkDomain()
        for agent in agents {
            let state: String
            do { state = try controller.registered(agent) ? "loaded" : "unloaded" }
            catch { state = "unknown"; writeError(String(describing: error)) }
            print("\(state)\t\(agent.label)")
        }
    }
}

struct Status: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show a concise agent status.")
    @Argument(help: "Exact label, plist filename without extension, or unique substring.")
    var name: String
    @Flag(help: "Show the original launchctl print output for debugging.")
    var raw = false
    func run() throws {
        let c = Controller()
        let agent = try Controller.resolve(name, from: c.agents())
        try c.checkDomain()
        let result = try c.launchctl(["print", c.target(agent)])
        let output: String?
        switch result.code {
        case 0: output = result.output
        case 113: output = nil
        default:
            throw LagError("Could not inspect \(agent.label) (\(result.code)):\n\(result.output)")
        }
        if raw {
            if let output {
                print(output, terminator: "")
            } else {
                print("\(agent.label): unloaded")
            }
            return
        }
        let environment = ProcessInfo.processInfo.environment
        let color = isatty(STDOUT_FILENO) == 1
            && environment["NO_COLOR"] == nil && environment["TERM"] != "dumb"
        print(StatusSummary(agent: agent, output: output).rendered(color: color))
    }
}

struct Start: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Load if necessary, then start.")
    @Argument var name: String
    func run() throws {
        let c = Controller()
        let agent = try Controller.resolve(name, from: c.agents())
        try c.checkDomain()
        try c.start(agent)
        print("Start requested: \(agent.label)")
    }
}

struct Stop: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Unload the agent for the current session.")
    @Argument var name: String
    func run() throws {
        let c = Controller()
        let agent = try Controller.resolve(name, from: c.agents())
        try c.checkDomain()
        try c.stop(agent)
        print("Unloaded: \(agent.label)")
    }
}

struct Restart: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Restart, or load and start if unloaded.")
    @Argument var name: String
    func run() throws {
        let c = Controller()
        let agent = try Controller.resolve(name, from: c.agents())
        try c.checkDomain()
        try c.start(agent, restart: true)
        print("Restart requested: \(agent.label)")
    }
}

