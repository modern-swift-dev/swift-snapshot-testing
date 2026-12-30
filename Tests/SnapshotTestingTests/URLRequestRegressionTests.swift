#if !os(WASI)
    import Foundation
    #if canImport(FoundationNetworking)
        import FoundationNetworking
    #endif
    import SnapshotTesting
    import XCTest

    // SwiftPM's Linux XCTest discovery requires async wrappers for @MainActor test methods.
    // swiftformat:disable redundantAsync

    final class URLRequestRegressionTests: XCTestCase {
        @MainActor func testBinaryBodiesRemainDistinct() async throws {
            var request = URLRequest(url: try XCTUnwrap(URL(string: "https://example.com")))
            request.httpMethod = "POST"
            for pretty in [false, true] {
                request.httpBody = Data([0x80])
                let first = try snapshotText(of: request, as: .raw(pretty: pretty))
                request.httpBody = Data([0x81])
                let second = try snapshotText(of: request, as: .raw(pretty: pretty))
                XCTAssertNotEqual(first, second)
                XCTAssertTrue(first.hasSuffix("\n\n[Base64] gA=="))
                XCTAssertTrue(second.hasSuffix("\n\n[Base64] gQ=="))
                request.httpBody = Data("[Base64] gA==".utf8)
                XCTAssertNotEqual(first, try snapshotText(of: request, as: .raw(pretty: pretty)))
            }
            request.httpBody = Data("Hello 🌍".utf8)
            XCTAssertTrue(try snapshotText(of: request, as: .raw).hasSuffix("\n\nHello 🌍"))
            request.httpBody = Data()
            XCTAssertTrue(try snapshotText(of: request, as: .raw).hasSuffix("\n\n"))
            request.httpBody = nil
            XCTAssertEqual(try snapshotText(of: request, as: .raw), "POST https://example.com")
        }

        @MainActor func testSortedQueryKeepsItsEncoding() async throws {
            let urls = [
                "https://example.com?q=a%2Bb": "https://example.com?q=a%2Bb",
                "https://example.com?q=a+b": "https://example.com?q=a+b",
                "https://example.com?q=%FF&a=%7E": "https://example.com?a=%7E&q=%FF",
                "https://example.com?token=abc%3D%3D&b=c==": "https://example.com?b=c==&token=abc%3D%3D",
                "https://example.com?b&&a=2&a=1&a": "https://example.com?&a=2&a=1&a&b",
                // Names are compared decoded: `%62` is `b`.
                "https://example.com?c=1&%62=2&a=3": "https://example.com?a=3&%62=2&c=1",
                "https://example.com/p?b=/?&a=1#f?z=1&y=2": "https://example.com/p?a=1&b=/?#f?z=1&y=2",
                "https://example.com/p#f?z=1&y=2": "https://example.com/p#f?z=1&y=2",
                "https://example.com?": "https://example.com?"
            ]
            for (url, sorted) in urls {
                let request = URLRequest(url: try XCTUnwrap(URL(string: url)))
                XCTAssertEqual(try snapshotText(of: request, as: .raw), "GET \(sorted)")
                XCTAssertEqual(try snapshotText(of: request, as: .curl), "curl \\\n\t\"\(sorted)\"")
            }
        }

        @MainActor func testBodyStreamFailsWithoutBeingRead() async throws {
            let stream = InputStream(data: Data("body".utf8))
            var request = URLRequest(url: try XCTUnwrap(URL(string: "https://example.com")))
            request.httpMethod = "POST"
            request.httpBodyStream = stream

            for strategy in [.raw, .raw(pretty: true), .curl] as [Snapshotting<URLRequest, String>] {
                XCTAssertEqual(
                    verifySnapshot(of: request, as: strategy, options: .init(record: .never)),
                    "The body of the URLRequest is a stream, which cannot be read without consuming it. "
                        + "Set 'httpBody' to the expected data, or 'httpBodyStream' to nil, before taking the snapshot."
                )
            }

            XCTAssertEqual(stream.streamStatus, .notOpen)
            stream.open()
            defer { stream.close() }
            var bytes = [UInt8](repeating: 0, count: 8)
            XCTAssertEqual(stream.read(&bytes, maxLength: bytes.count), 4)
            XCTAssertEqual(bytes.prefix(4), ArraySlice("body".utf8))
        }

        @MainActor func testByteOrderMarkIsKeptAsBase64() async throws {
            var request = URLRequest(url: try XCTUnwrap(URL(string: "https://example.com")))
            request.httpMethod = "POST"
            request.httpBody = Data([0xEF, 0xBB, 0xBF]) + Data("[1]".utf8)

            XCTAssertEqual(try snapshotText(of: request, as: .raw), "POST https://example.com\n\n[Base64] 77u/WzFd")
            XCTAssertEqual(
                try snapshotText(of: request, as: .raw(pretty: true)),
                "POST https://example.com\n\n[Base64] 77u/WzFd"
            )
            XCTAssertEqual(
                try snapshotText(of: request, as: .curl),
                #"""
                printf %s "77u/WzFd" | base64 --decode | curl \
                \t--request "POST" \
                \t--data-binary @- \
                \t"https://example.com"
                """#.replacingOccurrences(of: #"\t"#, with: "\t")
            )
        }

        #if os(macOS) || os(Linux)
            @MainActor func testCurlArgumentsSurviveShellParsing() async throws {
                let value = #"literal $SNAPSHOT_QUOTING $(printf substitution) `printf backticks` "quotes" 'apostrophes' \path\"#
                let body = value + "\nsecond line"
                var request = URLRequest(url: try XCTUnwrap(URL(string: "https://example.com/$SNAPSHOT_QUOTING?key=$SNAPSHOT_QUOTING")))
                request.httpMethod = "X$SNAPSHOT_QUOTING"
                request.setValue(value, forHTTPHeaderField: "X-Test")
                request.setValue(value, forHTTPHeaderField: "Cookie")
                request.httpBody = Data(body.utf8)
                let command = try snapshotText(of: request, as: .curl)

                // Replace curl with an argument printer: no network request is made.
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/bin/sh")
                process.arguments = ["-c", "curl() { printf '%s\\0' \"$@\"; };\n" + command]
                process.environment = ["SNAPSHOT_QUOTING": "expanded"]
                let output = Pipe()
                process.standardOutput = output
                try process.run()
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                XCTAssertEqual(process.terminationStatus, 0)
                let arguments = try data.split(separator: 0).map { try XCTUnwrap(String(bytes: $0, encoding: .utf8)) }
                XCTAssertEqual(arguments, [
                    "--request", "X$SNAPSHOT_QUOTING",
                    "--header", "X-Test: " + value,
                    "--data", body,
                    "--cookie", value,
                    try XCTUnwrap(request.url).absoluteString
                ])
            }
        #endif

        #if os(macOS) || os(Linux)
            @MainActor func testCurlPreservesBinaryBody() async throws {
                let body = Data([0xFF, 0x00, 0x80, 0x0A])
                var request = URLRequest(url: try XCTUnwrap(URL(string: "https://example.com")))
                request.httpMethod = "POST"
                request.httpBody = body
                let command = try snapshotText(of: request, as: .curl)
                XCTAssertTrue(command.contains("--data-binary @-"))

                // Replace curl with a body printer: no network request is made.
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/bin/sh")
                process.arguments = ["-c", "curl() { cat; };\n" + command]
                let output = Pipe()
                process.standardOutput = output
                try process.run()
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                XCTAssertEqual(process.terminationStatus, 0)
                XCTAssertEqual(data, body)
            }
        #endif
    }
#endif
