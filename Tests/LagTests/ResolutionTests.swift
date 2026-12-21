import Foundation
import XCTest
@testable import Lag

final class ResolutionTests: XCTestCase {
    private let first = Agent(label: "com.example.n8n", path: URL(fileURLWithPath: "/tmp/n8n.plist"))
    private let second = Agent(label: "com.example.n8n.backup", path: URL(fileURLWithPath: "/tmp/backup.plist"))

    func testExactLabelWins() throws {
        XCTAssertEqual(try Controller.resolve(first.label, from: [first, second]), first)
    }
    func testExactFilenameWins() throws {
        XCTAssertEqual(try Controller.resolve("n8n", from: [first, second]), first)
    }
    func testUniquePartialMatch() throws {
        XCTAssertEqual(try Controller.resolve("BACK", from: [first, second]), second)
    }
    func testAmbiguousNameFails() {
        XCTAssertThrowsError(try Controller.resolve("example", from: [first, second]))
    }
    func testMissingNameFails() {
        XCTAssertThrowsError(try Controller.resolve("ollama", from: [first, second]))
    }
    func testDuplicateLabelFails() {
        let duplicate = Agent(label: first.label, path: URL(fileURLWithPath: "/tmp/copy.plist"))
        XCTAssertThrowsError(try Controller.resolve("n8n", from: [first, duplicate]))
    }
}
