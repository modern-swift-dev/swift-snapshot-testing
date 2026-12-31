---
title: "Test JSON, requests, and other text"
description: "Compare encoded values, URL requests, function results, and plain text line by line."
group: Guides
order: 5
---

# Test JSON, requests, and other text

A text snapshot works on every platform, including Linux, and it doesn't depend on a simulator. A failure shows the lines that changed.

```swift
import Foundation
import SnapshotTesting
import Testing

struct User: Encodable {
    var id = 1
    var name = "Blob"
    var tags = ["admin"]
}
```

## Encode a value

Any `Encodable` value has the strategies `.json` and `.plist`:

```swift
@MainActor
struct UserTests {
    @Test func user() {
        assertSnapshot(of: User(), as: .json)
        assertSnapshot(of: User(), as: .plist)
    }
}
```

The first reference is `user.1.json`:

```json
{
  "id" : 1,
  "name" : "Blob",
  "tags" : [
    "admin"
  ]
}
```

This checks what your code sends or saves, including the names of the keys. Pass your own encoder to test its settings. Sort the keys, because their order is different in every run otherwise:

```swift
@MainActor
struct EncoderTests {
    @Test func compact() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.keyEncodingStrategy = .convertToSnakeCase

        assertSnapshot(of: User(), as: .json(encoder))
    }
}
```

An encoder for `.plist` needs the output format `.xml`, which isn't its default.

> Swift gives sets, and some dictionaries, another order in every run. [Values without an order](/docs/swift-snapshot-testing/api/snapshottesting/documentation/snapshottesting/snapshotting/#Values-without-an-order) lists the strategies that this affects, and what to use for them.

## Test a URL request

`.raw` writes the method, the address, the headers, and the body. `.curl` writes a command that sends the same request:

```swift
@MainActor
struct RequestTests {
    @Test func createAccount() throws {
        var request = URLRequest(url: try #require(URL(string: "https://example.com/accounts")))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(#"{"name":"Blob"}"#.utf8)

        assertSnapshot(of: request, as: .raw)
        assertSnapshot(of: request, as: .curl)
    }
}
```

The two references are:

```text
POST https://example.com/accounts
Content-Type: application/json

{"name":"Blob"}
```

```sh
curl \
	--request "POST" \
	--header "Content-Type: application/json" \
	--data "{\"name\":\"Blob\"}" \
	"https://example.com/accounts"
```

- `.raw(pretty: true)` formats a JSON body on several lines.
- You can paste the `.curl` text into a terminal, to see what the server answers.
- A body that isn't text is written as Base64.
- A request with an `httpBodyStream` fails, because reading the stream would empty it. Set `httpBody` in the test.
- On Linux, `URLRequest` is in `FoundationNetworking`. Import that module too.

## Test a function for every input

`.func(into:)` calls a function with every case of an enum, and writes a table of the inputs and results:

```swift
enum Direction: String, CaseIterable {
    case up, down, left, right

    var opposite: Direction {
        switch self {
            case .up: .down
            case .down: .up
            case .left: .right
            case .right: .left
        }
    }
}

@MainActor
struct DirectionTests {
    @Test func opposite() {
        assertSnapshot(of: { $0.opposite }, as: Snapshotting<Direction, String>.func(into: .description))
    }
}
```

The reference is a CSV file, which you can open as a spreadsheet:

```text
"up","down"
"down","up"
"left","right"
"right","left"
```

## Compare text and data

Use `.lines` for a string that your code creates, such as a report or a source file, and `.data` for bytes:

```swift
@MainActor
struct ReportTests {
    @Test func report() {
        let report = "Name: Blob\nTotal: 42\n"

        assertSnapshot(of: report, as: .lines)
        assertSnapshot(of: Data(report.utf8), as: .data)
    }
}
```

`.description` writes any value as `print` does. For anything with more than a few fields, the [custom dump](/docs/swift-snapshot-testing/documentation/custom-dumps/) is easier to read, and has a stable order.

If the text is short, you can [keep it in the test](/docs/swift-snapshot-testing/documentation/inline-snapshots/) instead of a file.
