#if canImport(Testing) && (os(macOS) || os(Linux))
    import Foundation
    @testable import SnapshotTesting
    import Testing

    #if canImport(FoundationNetworking)
        import FoundationNetworking
    #endif

    extension BaseSuite {
        /// Runs the commands of the `curl` strategy in real shells.
        @MainActor struct CurlCommandTests {
            @Test(arguments: Shell.allCases) func `text reaches curl unchanged`(shell: Shell) throws {
                let texts = [
                    "\"\u{301}; touch injected; \"",
                    "$HOME `touch injected` $(touch injected) \\",
                    "\\\u{301} $\u{301}HOME `\u{301}touch injected` '\u{301}!",
                    "it's \"quoted\"",
                    "it's \"quoted\"!",
                    "!! !$ !x !\" '!'",
                    "\\! \\' \\\" !\\",
                    "^a^b",
                    "a\tb\t\t!\tc",
                    "\u{1}\u{3}\u{4}\u{7}\u{8}\u{B}\u{C}\u{1A}\u{1B}[201~; touch injected\u{7F}7",
                    "~ * ? [a] {a,b} # & ; | > injected < %s %d",
                    "é e\u{301} 🌍 \u{85} \u{9B} \u{200B} \u{2028} \u{FEFF}"
                ]
                let commands = try texts.map { text in
                    var request = try request("https://example.com")
                    request.setValue(text, forHTTPHeaderField: "X-Test")
                    request.setValue("name=\(text)", forHTTPHeaderField: "Cookie")
                    request.httpBody = Data(text.utf8)
                    return try snapshotText(of: request, as: .curl)
                }
                let calls = try shell.run(commands)
                #expect(calls.count == texts.count)
                for (text, call) in zip(texts, calls) {
                    #expect(
                        call.arguments == [
                            "--request", "GET",
                            "--header", "X-Test: \(text)",
                            "--header", "Content-Type:",
                            "--data", text,
                            "--cookie", "name=\(text)",
                            "https://example.com"
                        ]
                    )
                }
            }

            @Test(arguments: Shell.allCases) func `method and URL reach curl unchanged`(shell: Shell) throws {
                let url = "https://example.com/$HOME/!'a'?key=$HOME&other='!!'"
                var request = try request(url)
                request.httpMethod = "X$HOME`!'"
                #expect(
                    try shell.run([snapshotText(of: request, as: .curl)])
                        == [.init(arguments: ["--request", "X$HOME`!'", url], standardInput: nil)]
                )
            }

            @Test(arguments: Shell.allCases) func `body reaches curl unchanged`(shell: Shell) throws {
                let argumentBodies = [
                    "\n",
                    "\n\none\n\n",
                    "one\n^two^three\n",
                    "one!\n^two^three\n'four'\n",
                    "one\r\n\ttwo\r\n\r\n!three\r\n",
                    "one\r",
                    "-d",
                    "/@"
                ]
                let pipedBodies = [Data("one\0two".utf8), Data([0xFF, 0x00, 0x80, 0x0A])]
                let calls = try shell.run(
                    argumentBodies.map { try snapshotText(of: post(Data($0.utf8)), as: .curl) }
                        + pipedBodies.map { try snapshotText(of: post($0), as: .curl) }
                )
                #expect(calls == argumentBodies.map(argumentCall) + pipedBodies.map(pipedCall))
            }

            /// Linux limits an argument to 128 KiB.
            @Test func `body too long for an argument reaches curl unchanged`() throws {
                let longest = String(repeating: "x", count: 131_071)
                let tooLong = Data((longest + "x").utf8)
                let calls = try Shell.sh.run([snapshotText(of: post(Data(longest.utf8)), as: .curl), snapshotText(of: post(tooLong), as: .curl)])
                #expect(calls == [argumentCall(longest), pipedCall(tooLong)])
            }

            @Test func `quotes change only where needed`() throws {
                func data(_ body: String) throws -> String {
                    let command = try snapshotText(of: post(Data(body.utf8)), as: .curl)
                    let start = try #require(command.range(of: "\t--data"))
                    let end = try #require(command.range(of: " \\\n\t\"https://example.com\"", options: .backwards))
                    return String(command[start.lowerBound ..< end.lowerBound].dropFirst())
                }

                #expect(try data(#"{"it's": "$1"}"#) == #"--data "{\"it's\": \"\$1\"}""#)
                #expect(try data("Hello!") == "--data 'Hello!'")
                #expect(try data("It's!") == #"--data 'It'\''s!'"#)
                #expect(try data("a\r\n\t\tb") == #"--data "a$(printf '\r')"# + "\n" + #"$(printf '\t\t')b""#)
                #expect(try data("a\u{1B}!") == #"--data 'a'"$(printf '\033')"'!'"#)
                #expect(try data("@file") == #"--data-raw "@file""#)
            }

            @Test func `requests that curl cannot send`() throws {
                var badMethod = try request("https://example.com")
                badMethod.httpMethod = "BAD METHOD"
                #expect(failure(of: badMethod) == "cURL cannot send the HTTP method \"BAD METHOD\", because it is not a valid token.")

                for name in ["@file", "two words", "colon:"] {
                    var badHeader = try request("https://example.com")
                    badHeader.setValue("value", forHTTPHeaderField: name)
                    // NB: Foundation changes the case of header names on Linux.
                    let name = try #require(badHeader.allHTTPHeaderFields?.keys.first)
                    #expect(failure(of: badHeader) == "cURL cannot send the HTTP header \"\(name)\", because its name is not a valid token.")
                }

                #if os(Linux)
                    let badCharacters = ["\0", "\n", "\r"]
                #else
                    // NB: Foundation drops headers with line breaks.
                    let badCharacters = ["\0"]
                #endif
                for character in badCharacters {
                    for (name, value) in ["X-Test": "a\(character)b", "Cookie": "a=\(character)b"] {
                        var badValue = try request("https://example.com")
                        badValue.allHTTPHeaderFields = [name: value]
                        #expect(
                            failure(of: badValue)
                                == "cURL cannot send the HTTP header \"\(name)\", because its value contains a NUL or a line break."
                        )
                    }
                }

                for url in ["users?id=1", "//example.com", "file:///etc/hosts", "mailto:blob@example.com", "https:///path"] {
                    #expect(try failure(of: request(url)) == "cURL can only send a URLRequest with an absolute HTTP, HTTPS, WS or WSS URL, not \"\(url)\".")
                }
            }

            @Test func `WebSocket requests`() throws {
                for url in ["ws://example.com/chat", "wss://example.com/chat"] {
                    #expect(try snapshotText(of: request(url), as: .curl) == "curl \\\n\t\"\(url)\"")
                }
            }

            #if os(macOS)
                @Test(arguments: [Shell.sh, .interactiveBash, .interactiveZsh]) func `server receives the request`(
                    shell: Shell
                ) throws {
                    let server = try LocalServer()
                    var requests: [URLRequest] = []
                    func add(
                        _ method: String = "GET",
                        path: String = "/",
                        headers: [String: String] = [:],
                        body: Data? = nil
                    ) throws {
                        var request = try request("http://127.0.0.1:\(server.port)\(path)")
                        request.httpMethod = method
                        for (name, value) in headers {
                            request.setValue(value, forHTTPHeaderField: name)
                        }
                        request.httpBody = body
                        requests.append(request)
                    }

                    try add()
                    try add("HEAD")
                    try add("POST")
                    for method in ["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE"] {
                        try add(method, body: Data("name=value".utf8))
                        try add(method, body: Data())
                        try add(method, body: Data([0xFF, 0x00, 0x80, 0x0A]))
                        try add(method, headers: ["Content-Type": "application/json"], body: Data("{}".utf8))
                        try add(method, headers: ["Content-Type": ""], body: Data("{}".utf8))
                    }
                    try add("POST", body: Data("@/etc/hosts".utf8))
                    try add("POST", body: Data("one\0two".utf8))
                    try add("POST", headers: ["X-Test": "\"\u{301} !\t$HOME"], body: Data("\"\u{301} !\r\n\t$HOME\n".utf8))
                    try add(headers: ["X-Empty": "", "X-Blank": "  ", "Accept": "", "User-Agent": ""])
                    try add(headers: ["Cookie": "a=1; b=2!"])
                    try add(headers: ["Cookie": ""])
                    try add(headers: ["Cookie": "/etc/hosts"])
                    try add(headers: ["Cookie": "@/etc/hosts; a=1"])
                    try add(path: "/a/../b/./c/%2E%2e/d?a=/../$HOME!&b='%5B1-3%5D'&c=%7Bd,e%7D")

                    let commands = try requests.map { try snapshotText(of: $0, as: .curl) }
                    let receivedRequests = try server.receive(requests.count) {
                        _ = try shell.run(commands, usingRealCurl: true)
                    }
                    try #require(receivedRequests.count == requests.count)
                    for (index, request) in requests.enumerated() {
                        let command = commands[index]
                        let received = receivedRequests[index]
                        let url = try #require(request.url).absoluteString
                        let target = url.dropFirst("http://127.0.0.1:\(server.port)".count)
                        #expect(received.requestLine == "\(try #require(request.httpMethod)) \(target) HTTP/1.1", "\(command)")
                        for (name, value) in request.allHTTPHeaderFields ?? [:] {
                            #expect(
                                received.headers[name.lowercased()] == [value.trimmingCharacters(in: .whitespaces)],
                                "\(command)"
                            )
                        }
                        // URLSession also sends these. It adds the content type to no other method.
                        var expectedNames: Set = ["host", "user-agent", "accept"]
                        expectedNames.formUnion((request.allHTTPHeaderFields ?? [:]).keys.map { $0.lowercased() })
                        if let body = request.httpBody {
                            if !body.isEmpty || !["GET", "HEAD"].contains(request.httpMethod) {
                                expectedNames.insert("content-length")
                            }
                            if !body.isEmpty, request.httpMethod == "POST" {
                                expectedNames.insert("content-type")
                            }
                        }
                        #expect(Set(received.headers.keys) == expectedNames, "\(command)")
                        #expect(received.body == request.httpBody ?? Data(), "\(command)")
                    }
                }
            #endif

            private func request(_ url: String) throws -> URLRequest {
                URLRequest(url: try #require(URL(string: url)))
            }

            private func post(_ body: Data) throws -> URLRequest {
                var request = try request("https://example.com")
                request.httpMethod = "POST"
                request.httpBody = body
                return request
            }

            private func argumentCall(_ body: String) -> Shell.Call {
                .init(arguments: ["--request", "POST", "--data", body, "https://example.com"], standardInput: nil)
            }

            private func pipedCall(_ body: Data) -> Shell.Call {
                .init(
                    arguments: ["--request", "POST", "--data-binary", "@-", "https://example.com"],
                    standardInput: body
                )
            }

            private func failure(of request: URLRequest) -> String? {
                verifySnapshot(of: request, as: .curl, options: .init(record: .never))
            }
        }
    }

    /// A shell that reads its commands from standard input.
    enum Shell: String, CaseIterable {
        case sh
        case bash
        case interactiveBash
        #if os(macOS)
            case interactiveZsh
        #endif

        /// The arguments and standard input that a stand-in for `curl` was called with.
        struct Call: Equatable {
            let arguments: [String]
            let standardInput: Data?
        }

        private var commandLine: [String] {
            switch self {
                case .sh: ["/bin/sh"]
                case .bash: ["/bin/bash"]
                case .interactiveBash: ["/bin/bash", "--norc", "--noprofile", "-i"]
                #if os(macOS)
                    case .interactiveZsh: ["/bin/zsh", "-f", "-i"]
                #endif
            }
        }

        /// Runs commands, checks that they create no files in the working directory, and returns the
        /// calls of `curl` unless they use the real one.
        func run(_ commands: [String], usingRealCurl: Bool = false) throws -> [Call] {
            let fileManager = FileManager.default
            let home = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let workingDirectory = home.appendingPathComponent("work", isDirectory: true)
            let bin = home.appendingPathComponent("bin", isDirectory: true)
            try fileManager.createDirectory(at: workingDirectory, withIntermediateDirectories: true)
            try fileManager.createDirectory(at: bin, withIntermediateDirectories: true)
            let calls = home.appendingPathComponent("calls", isDirectory: true)
            try fileManager.createDirectory(at: calls, withIntermediateDirectories: true)
            defer { try? fileManager.removeItem(at: home) }

            if !usingRealCurl {
                let curl = bin.appendingPathComponent("curl")
                try Data(
                    #"""
                    #!/bin/sh
                    call="$HOME/calls/$(($(ls "$HOME/calls" | wc -l)))"
                    mkdir "$call"
                    printf '%s\0' "$@" > "$call/arguments"
                    case "$*" in *"--data-binary @-"*) cat > "$call/input" ;; esac
                    """#.utf8
                ).write(to: curl)
                try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: curl.path)
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: commandLine[0])
            process.arguments = Array(commandLine.dropFirst())
            process.currentDirectoryURL = workingDirectory
            process.environment = [
                "HOME": home.path,
                "PATH": "\(bin.path):/usr/bin:/bin",
                "LC_ALL": "C.UTF-8",
                "TERM": "dumb"
            ]
            let input = Pipe()
            process.standardInput = input
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            try input.fileHandleForWriting.write(contentsOf: Data((commands + ["exit\n"]).joined(separator: "\n").utf8))
            try input.fileHandleForWriting.close()
            process.waitUntilExit()

            #expect(try fileManager.contentsOfDirectory(atPath: workingDirectory.path).isEmpty)
            return try (0 ..< fileManager.contentsOfDirectory(atPath: calls.path).count).map { index in
                let call = calls.appendingPathComponent("\(index)", isDirectory: true)
                let arguments = try Data(contentsOf: call.appendingPathComponent("arguments"))
                return Call(
                    arguments: arguments.split(separator: 0, omittingEmptySubsequences: false).dropLast()
                        // swiftlint:disable:next optional_data_string_conversion
                        .map { String(decoding: $0, as: UTF8.self) },
                    standardInput: try? Data(contentsOf: call.appendingPathComponent("input"))
                )
            }
        }
    }

    #if os(macOS)
        /// An HTTP server on 127.0.0.1 that receives one request per connection.
        private final class LocalServer: Sendable {
            struct Request {
                var requestLine = ""
                var headers: [String: [String]] = [:]
                var body = Data()
            }

            let port: UInt16
            private let listener: Int32

            init() throws {
                listener = socket(AF_INET, SOCK_STREAM, 0)
                var address = sockaddr_in()
                address.sin_family = sa_family_t(AF_INET)
                address.sin_addr.s_addr = inet_addr("127.0.0.1")
                var length = socklen_t(MemoryLayout<sockaddr_in>.size)
                let isListening = withUnsafeMutablePointer(to: &address) { [listener] address in
                    address.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        bind(listener, $0, length) == 0 && listen(listener, 1) == 0
                            && getsockname(listener, $0, &length) == 0
                    }
                }
                port = UInt16(bigEndian: address.sin_port)
                try #require(isListening)
            }

            deinit {
                close(listener)
            }

            /// Returns the first requests that arrive while `send` runs.
            func receive(_ count: Int, whileRunning send: () throws -> Void) throws -> [Request] {
                let requests = LockIsolated<[Request]>([])
                let group = DispatchGroup()
                DispatchQueue.global().async(group: group) { [self] in
                    for _ in 0 ..< count {
                        guard let request = receive() else {
                            return
                        }
                        requests.withLock { $0.append(request) }
                    }
                }
                defer { group.wait() }
                try send()
                group.wait()
                return requests.withLock { $0 }
            }

            private func receive() -> Request? {
                var connections = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
                guard poll(&connections, 1, 10000) == 1 else {
                    return nil
                }
                let connection = accept(listener, nil, nil)
                defer { close(connection) }
                var timeout = timeval(tv_sec: 5, tv_usec: 0)
                setsockopt(connection, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

                var data = Data()
                func readMore() -> Bool {
                    var buffer = [UInt8](repeating: 0, count: 65536)
                    let count = read(connection, &buffer, buffer.count)
                    data.append(contentsOf: buffer.prefix(max(count, 0)))
                    return count > 0
                }
                var head = data.range(of: Data("\r\n\r\n".utf8))
                while head == nil {
                    guard readMore() else {
                        return nil
                    }
                    head = data.range(of: Data("\r\n\r\n".utf8))
                }
                guard let head else {
                    return nil
                }

                var request = Request()
                // swiftlint:disable:next optional_data_string_conversion
                let lines = String(decoding: data[..<head.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
                request.requestLine = lines[0]
                for line in lines.dropFirst() {
                    let field = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
                    request.headers[field[0].lowercased(), default: []]
                        .append(field[1].trimmingCharacters(in: .whitespaces))
                }
                let bodyLength = request.headers["content-length"].flatMap { Int($0[0]) } ?? 0
                while data.count - head.upperBound < bodyLength {
                    guard readMore() else {
                        break
                    }
                }
                request.body = Data(data[head.upperBound...])

                let response = Data("HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8)
                _ = response.withUnsafeBytes { write(connection, $0.baseAddress, $0.count) }
                return request
            }
        }
    #endif
#endif
