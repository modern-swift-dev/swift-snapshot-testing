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
        ///   --request POST \
        ///   --header "Accept: text/html" \
        ///   --data 'pricing[billing]=monthly&pricing[lane]=individual' \
        ///   "https://www.pointfree.co/subscribe"
        /// ```
        ///
        /// Non-UTF-8 bodies are represented as Base64 text that is decoded and piped to cURL.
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
            switch httpMethod {
                case "GET": break
                case "HEAD": components.append("--head")
                default: components.append("--request \(shellQuoted(httpMethod))")
            }

            // Headers
            if let headers = request.allHTTPHeaderFields {
                for field in headers.keys.sorted() where field != "Cookie" {
                    guard let value = headers[field] else {
                        throw SnapshotError("URLRequest header missing value.")
                    }
                    components.append("--header \(shellQuoted("\(field): \(value)"))")
                }
            }

            // Body
            if let httpBodyData = request.httpBody {
                if let httpBody = httpBodyData.losslessText {
                    components.append("--data \(shellQuoted(httpBody))")
                } else {
                    // NB: Shell arguments cannot hold arbitrary bytes, so read the body from standard input.
                    components[0] = "printf %s \(shellQuoted(httpBodyData.base64EncodedString())) | base64 --decode | curl"
                    components.append("--data-binary @-")
                }
            }

            // Cookies
            if let cookie = request.allHTTPHeaderFields?["Cookie"] {
                components.append("--cookie \(shellQuoted(cookie))")
            }

            // URL
            guard let url = request.url else {
                throw SnapshotError("URLRequest must have a valid URL.")
            }
            components.append(shellQuoted(url.absoluteStringSortingQueryItems))

            return components.joined(separator: " \\\n\t")
        }
    }

    private func shellQuoted(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "$", with: "\\$")
            .replacingOccurrences(of: "`", with: "\\`")
        return "\"\(escaped)\""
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
