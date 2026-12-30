import SnapshotTesting
import XCTest

// SwiftPM's Linux XCTest discovery requires async wrappers for @MainActor test methods.
// swiftformat:disable redundantAsync

@MainActor final class DeprecationTests: XCTestCase {
    @available(*, deprecated) func testIsRecordingProxy() async {
        SnapshotTesting.record = true
        XCTAssertEqual(isRecording, true)

        SnapshotTesting.record = false
        XCTAssertEqual(isRecording, false)
    }

    @available(*, deprecated) func testDiffKeepsAttachments() async throws {
        let lines = Diffing<String>.lines
        let expected = try XCTUnwrap(lines.diffV2("A", "B"))

        let (message, attachments) = try XCTUnwrap(lines.diff("A", "B"))
        XCTAssertEqual(message, expected.0)
        XCTAssertEqual(attachments.count, 1)

        var reassigned = lines
        reassigned.diff = lines.diff
        let rebuilt = Diffing(toData: lines.toData, fromData: lines.fromData, diff: lines.diff)
        for diffing in [reassigned, rebuilt] {
            let (message, attachments) = try XCTUnwrap(diffing.diffV2("A", "B"))
            XCTAssertEqual(message, expected.0)
            guard case let .data(data, name)? = attachments.first else {
                return XCTFail("Expected the original data, which Swift Testing can attach")
            }
            XCTAssertEqual(name, "difference.patch")
            XCTAssertTrue(String(bytes: data, encoding: .utf8)?.contains("+B") == true)
        }
    }

    @available(*, deprecated) func testGlobalSettingsApplyInsideScopes() async throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        defer {
            isRecording = false
            diffTool = .default
        }
        try directory.write("A", to: "t.a.txt")
        let options = SnapshotAssertionOptions(snapshotDirectory: directory.url.path)
        func verify() -> String? {
            verifySnapshot(of: "B", as: .lines, named: "a", options: options, testName: "t")
        }

        withSnapshotTesting(snapshotNaming: .numbered) {
            isRecording = false
            diffTool = "global"
            XCTAssertEqual(verify()?.contains("global /"), true)

            isRecording = true
            XCTAssertTrue(isRecording)
            withSnapshotTesting(record: .never, diffTool: "scoped") {
                XCTAssertFalse(isRecording)
                XCTAssertEqual(verify()?.contains("scoped /"), true)
            }
            XCTAssertEqual(verify()?.hasPrefix("Record mode is on."), true)
        }
        XCTAssertEqual(try directory.files(), ["t.a.txt": "B"])
    }
}
