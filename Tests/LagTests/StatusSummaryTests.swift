import Foundation
import XCTest
@testable import Lag

final class StatusSummaryTests: XCTestCase {
    private let agent = Agent(label: "com.example.n8n", path: URL(fileURLWithPath: "/tmp/n8n.plist"))

    func testRunningSummaryUsesTopLevelFieldsOnly() {
        let output = """
        gui/501/com.example.n8n = {
            state = running
            program = /opt/homebrew/bin/n8n
            pid = 1234
            environment = {
                state = waiting
                pid = 9999
                SECRET => hidden
            }
            runs = 3
            last exit code = 0
            stdout path = /tmp/n8n output.log
            stderr path = /tmp/n8n error.log
        }
        """
        let summary = StatusSummary(agent: agent, output: output)
        XCTAssertEqual(summary.fields?["state"], "running")
        XCTAssertEqual(summary.fields?["pid"], "1234")
        XCTAssertEqual(summary.rendered(), """
        ● Running  com.example.n8n
          Registration Loaded
          PID          1234
          Runs         3
          Last exit    0
          Program      /opt/homebrew/bin/n8n
          Plist        /tmp/n8n.plist
          Stdout       /tmp/n8n output.log
          Stderr       /tmp/n8n error.log
        """)
        XCTAssertFalse(summary.rendered().contains("SECRET"))
    }

    func testWaitingIsLoadedWithoutPID() {
        let output = "service = {\n\tstate = waiting\n\tlast exit code = (never exited)\n}"
        let rendered = StatusSummary(agent: agent, output: output).rendered()
        XCTAssertTrue(rendered.hasPrefix("○ Waiting"))
        XCTAssertTrue(rendered.contains("Registration Loaded"))
        XCTAssertTrue(rendered.contains("PID          —"))
        XCTAssertTrue(rendered.contains("(never exited)"))
    }

    func testUnloadedIsDistinctFromUnknownState() {
        let unloaded = StatusSummary(agent: agent, output: nil).rendered()
        XCTAssertTrue(unloaded.hasPrefix("○ Unloaded"))
        XCTAssertFalse(unloaded.contains("PID"))
        let unknown = StatusSummary(agent: agent, output: "unexpected format").rendered()
        XCTAssertTrue(unknown.hasPrefix("○ Unknown"))
        XCTAssertTrue(unknown.contains("Registration Loaded"))
    }

    func testNotRunningAndNonzeroExitAreColoredOnlyWhenRequested() {
        let output = "service = {\n\tstate = not running\n\tsuccessive crashes = 2\n\tlast exit code = 78\n}"
        let summary = StatusSummary(agent: agent, output: output)
        XCTAssertTrue(summary.rendered().hasPrefix("○ Not running"))
        XCTAssertTrue(summary.rendered().contains("Last exit    78"))
        XCTAssertTrue(summary.rendered().contains("Crashes      2"))
        XCTAssertFalse(summary.rendered().contains("\u{001B}"))
        XCTAssertTrue(summary.rendered(color: true).contains("\u{001B}[31m78\u{001B}[0m"))
    }

    func testSignalAndRuntimePlistPath() {
        let output = "service = {\n\tstate = waiting\n\tlast terminating signal = Terminated: 15\n\tpath = /tmp/loaded.plist\n}"
        let rendered = StatusSummary(agent: agent, output: output).rendered()
        XCTAssertTrue(rendered.contains("Last exit    Terminated: 15"))
        XCTAssertTrue(rendered.contains("Plist        /tmp/loaded.plist"))
    }

    func testNestedStateDoesNotBecomeServiceState() {
        let output = "service = {\n\tendpoints = {\n\t\tstate = running\n\t}\n}"
        XCTAssertTrue(StatusSummary(agent: agent, output: output).rendered().hasPrefix("○ Unknown"))
    }
}
