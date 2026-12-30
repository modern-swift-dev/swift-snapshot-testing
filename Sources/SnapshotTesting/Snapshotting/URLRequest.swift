#if !os(WASI)
    import Foundation

    #if canImport(FoundationNetworking)
        import FoundationNetworking
    #endif

    public extension Snapshotting where Value == URLRequest, Format == String {
        /// A snapshot strategy for comparing requests based on raw equality.
        ///
        /// ``` swift
        /// assertSnapshot(of: request, as: .raw)
        /// ```
        ///
        /// Records:
        ///
        /// ```
        /// POST http://localhost:8080/account
        /// Cookie: pf_session={"userId":"1"}
        ///
        /// email=blob%40pointfree.co&name=Blob
        /// ```
        static let raw = Snapshotting.raw(pretty: false)

        /// A snapshot strategy for comparing requests based on raw equality.
        ///
        /// Non-UTF-8 bodies and text beginning with `[Base64] ` are represented as Base64
        /// with a `[Base64]` prefix, keeping the representation unambiguous.
        ///
        /// Like all text strategies, it treats LF, CRLF, and CR line endings as equivalent, so requests
        /// match if only the line endings of their bodies differ. Use ``curl`` to tell these apart.
        ///
        /// A request whose body is a stream cannot be snapshotted, because reading the stream would
        /// consume it. Set `httpBody` instead.
        ///
        /// - Parameter pretty: Attempts to pretty print the body of the request (supports JSON).
        static func raw(pretty: Bool) -> Snapshotting {
            SimplySnapshotting.lines.throwingPullback { (request: URLRequest) in
                try request.requireNoBodyStream()

                let method =
                    "\(request.httpMethod ?? "GET") \(request.url?.absoluteStringSortingQueryItems ?? "(null)")"

                let headers = (request.allHTTPHeaderFields ?? [:])
                    .map { key, value in "\(key): \(value)" }
                    .sorted()

                let body: [String] = request.httpBody.map { data in
                    guard let text = data.losslessText, !text.hasPrefix("[Base64] ") else {
                        return ["\n[Base64] \(data.base64EncodedString())"]
                    }
                    if pretty,
                       let object = try? JSONSerialization.jsonObject(with: data, options: []),
                       let prettyData = try? JSONSerialization.data(
                           withJSONObject: object, options: [.prettyPrinted, .sortedKeys]
                       ),
                       let prettyText = prettyData.losslessText {
                        return ["\n\(prettyText)"]
                    }
                    return ["\n\(text)"]
                } ?? []

                return ([method] + headers + body).joined(separator: "\n")
            }
        }

        /// A snapshot strategy for comparing requests based on a cURL representation.
        ///
        /// ``` swift
        /// assertSnapshot(of: request, as: .curl)
        /// ```
        ///
        /// Records:
        ///
        /// ```
        /// curl \
        ///   --request "POST" \
        ///   --header "Accept: text/html" \
        ///   --data "pricing[billing]=monthly&pricing[lane]=individual" \
        ///   "https://www.pointfree.co/subscribe"
        /// ```
        ///
        /// The command can be run in a script, or pasted into bash or zsh, to send the same request.
        /// Bodies that cannot be passed as an argument, like binary data, are represented as Base64
        /// text that is decoded and piped to cURL. A request that cURL cannot send fails.
        ///
        /// A request whose body is a stream cannot be snapshotted, because reading the stream would
        /// consume it. Set `httpBody` instead.
        static let curl = SimplySnapshotting.lines.throwingPullback { (request: URLRequest) in
            try request.requireNoBodyStream()

            var components = ["curl"]

            // HTTP Method
            guard let httpMethod = request.httpMethod else {
                throw SnapshotError("URLRequest must have an HTTP method.")
            }
            guard httpMethod.isHTTPToken else {
                throw SnapshotError("cURL cannot send the HTTP method \"\(httpMethod)\", because it is not a valid token.")
            }
            // NB: URLSession sends nothing for an empty body of these methods.
            let body = request.httpBody.flatMap { $0.isEmpty && ["GET", "HEAD"].contains(httpMethod) ? nil : $0 }
            switch httpMethod {
                // NB: A body turns GET into POST, and `--head` refuses one.
                case "GET" where body == nil: break
                case "HEAD" where body == nil: components.append("--head")
                default: components.append("--request \(shellQuoted(httpMethod))")
            }

            // Headers
            if let headers = request.allHTTPHeaderFields {
                for field in headers.keys.sorted() where field != "Cookie" {
                    guard let value = headers[field] else {
                        throw SnapshotError("URLRequest header missing value.")
                    }
                    components.append(try curlHeader(field, value))
                }
            }

            // Body
            if let httpBodyData = body {
                // NB: cURL calls every body a form, URLSession only that of a POST request.
                if request.value(forHTTPHeaderField: "Content-Type") == nil, httpMethod != "POST" || httpBodyData.isEmpty {
                    components.append("--header \(shellQuoted("Content-Type:"))")
                }
                // NB: Linux limits an argument to 128 KiB, including the NUL at its end.
                if let httpBody = httpBodyData.losslessText, !httpBodyData.contains(0), httpBodyData.count < 131_072 {
                    // NB: `--data` reads a file if its value starts with `@`.
                    components.append("\(httpBody.utf8.first == UInt8(ascii: "@") ? "--data-raw" : "--data") \(shellQuoted(httpBody))")
                } else {
                    // NB: Shell arguments cannot hold arbitrary bytes, so read the body from standard input.
                    components[0] = "printf %s \(shellQuoted(httpBodyData.base64EncodedString())) | base64 --decode | curl"
                    components.append("--data-binary @-")
                }
            }

            // Cookies
            if let cookie = request.allHTTPHeaderFields?["Cookie"] {
                let header = try curlHeader("Cookie", cookie)
                // NB: `--cookie` reads a file if its value starts with `@` or has no `=`.
                let isFileName = cookie.utf8.first == UInt8(ascii: "@") || !cookie.utf8.contains(UInt8(ascii: "="))
                components.append(isFileName ? header : "--cookie \(shellQuoted(cookie))")
            }

            // URL
            guard let url = request.url else {
                throw SnapshotError("URLRequest must have a valid URL.")
            }
            guard ["http", "https", "ws", "wss"].contains(url.scheme?.lowercased()), url.host?.isEmpty == false else {
                throw SnapshotError(
                    "cURL can only send a URLRequest with an absolute HTTP, HTTPS, WS or WSS URL, not \"\(url.absoluteString)\"."
                )
            }
            if url.hasDotSegments {
                components.append("--path-as-is")
            }
            components.append(shellQuoted(url.absoluteStringSortingQueryItems))

            return components.joined(separator: " \\\n\t")
        }
    }

    private func curlHeader(_ field: String, _ value: String) throws -> String {
        guard field.isHTTPToken else {
            throw SnapshotError("cURL cannot send the HTTP header \"\(field)\", because its name is not a valid token.")
        }
        guard !value.utf8.contains(where: { [0, UInt8(ascii: "\n"), UInt8(ascii: "\r")].contains($0) }) else {
            throw SnapshotError(
                "cURL cannot send the HTTP header \"\(field)\", because its value contains a NUL or a line break."
            )
        }
        // NB: `Field:` removes a header, `Field;` sends it without a value.
        let isBlank = value.allSatisfy { $0 == " " || $0 == "\t" }
        return "--header \(shellQuoted(isBlank ? "\(field);" : "\(field): \(value)"))"
    }

    /// The quotes around an argument of a shell command.
    private enum ShellQuotes: String {
        case single = "'"
        case double = "\""

        /// Quotes that sh, bash and zsh don't look into, both in scripts and in interactive shells.
        init(for value: String) {
            // NB: Interactive shells expand `!`, and `^` at the start of a line, inside double quotes.
            let isExpanded = value.unicodeScalars.contains("!")
                || value.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).contains { $0.first == "^" }
            self = isExpanded ? .single : .double
        }

        func escape(_ scalar: Unicode.Scalar) -> String {
            switch self {
                case .single: scalar == "'" ? #"'\''"# : String(scalar)
                case .double: ["\\", "\"", "$", "`"].contains(scalar) ? "\\\(scalar)" : String(scalar)
            }
        }

        func substitute(_ command: String) -> String {
            switch self {
                case .single: "'\"$(\(command))\"'"
                case .double: "$(\(command))"
            }
        }
    }

    private func shellQuoted(_ value: String) -> String {
        let quotes = ShellQuotes(for: value)
        var quoted = quotes.rawValue
        var controlCharacters = ""

        func appendControlCharacters() {
            if !controlCharacters.isEmpty {
                quoted += quotes.substitute("printf '\(controlCharacters)'")
                controlCharacters = ""
            }
        }

        // NB: Shells don't combine characters, so escape a quote even if an accent follows it.
        for scalar in value.unicodeScalars {
            if let escape = printfEscape(scalar) {
                controlCharacters += escape
            } else {
                appendControlCharacters()
                quoted += quotes.escape(scalar)
            }
        }
        appendControlCharacters()
        return quoted + quotes.rawValue
    }

    /// The escape sequence of a control character, which interactive shells take for a key press, like
    /// Tab for completion.
    private func printfEscape(_ scalar: Unicode.Scalar) -> String? {
        switch scalar {
            case "\n": return nil
            case "\t": return #"\t"#
            case "\r": return #"\r"#
            case "\0" ..< " ",
                 "\u{7F}":
                let octal = String(scalar.value, radix: 8)
                return "\\" + String(repeating: "0", count: 3 - octal.count) + octal
            default: return nil
        }
    }

    private extension String {
        /// Whether the text is a token as defined by RFC 9110, like a method or the name of a header.
        var isHTTPToken: Bool {
            !isEmpty && utf8.allSatisfy { byte in
                switch byte {
                    case UInt8(ascii: "0") ... UInt8(ascii: "9"),
                         UInt8(ascii: "A") ... UInt8(ascii: "Z"),
                         UInt8(ascii: "a") ... UInt8(ascii: "z"):
                        true
                    default:
                        "!#$%&'*+-.^_`|~".utf8.contains(byte)
                }
            }
        }
    }

    private extension URLRequest {
        func requireNoBodyStream() throws {
            guard httpBodyStream == nil else {
                throw SnapshotError(
                    "The body of the URLRequest is a stream, which cannot be read without consuming it. "
                        + "Set 'httpBody' to the expected data, or 'httpBodyStream' to nil, before taking the snapshot."
                )
            }
        }
    }

    private extension Data {
        /// The UTF-8 text with exactly these bytes, or `nil` if there is none.
        var losslessText: String? {
            // NB: Decoding drops a byte order mark.
            guard let text = String(data: self, encoding: .utf8), text.utf8.elementsEqual(self) else {
                return nil
            }
            return text
        }
    }

    private extension URL {
        /// Whether the path has `.` or `..` segments, which cURL resolves unless told otherwise.
        var hasDotSegments: Bool {
            path(percentEncoded: true).split(separator: "/").contains { segment in
                [".", ".."].contains(segment.removingPercentEncoding)
            }
        }

        /// The absolute string with the query items sorted by their decoded names.
        ///
        /// Rearranges the original text: `URLComponents` would encode the values anew, and lose those
        /// that aren't UTF-8.
        var absoluteStringSortingQueryItems: String {
            let string = absoluteString
            let queryAndPrefix = string.prefix { $0 != "#" }
            guard let questionMark = queryAndPrefix.firstIndex(of: "?") else {
                return string
            }
            let queryStart = string.index(after: questionMark)
            let query = queryAndPrefix[queryStart...]
                .split(separator: "&", omittingEmptySubsequences: false)
                .map { item in
                    let name = item.prefix { $0 != "=" }
                    return (name: name.removingPercentEncoding ?? String(name), item: item)
                }
                .sorted { $0.name < $1.name }
                .map(\.item)
                .joined(separator: "&")
            return string[..<queryStart] + query + string[queryAndPrefix.endIndex...]
        }
    }
#endif
