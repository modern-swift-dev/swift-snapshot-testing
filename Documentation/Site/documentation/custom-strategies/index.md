---
title: "Write a strategy for your own type"
description: "Build a snapshot strategy from an existing one, compare a format of your own, and write an assertion helper."
group: Guides
order: 11
---

# Write a strategy for your own type

If a type has no strategy that fits, write one. Most strategies need a few lines, because they turn the value into something that already has one.

```swift
import Foundation
import SnapshotTesting
import Testing

struct Invoice {
    var customer: String
    var lines: [(name: String, cents: Int)]
}
```

## Turn the value into text

`pullback` takes a strategy and a function to its input. This one writes an invoice as lines of text, and compares them with `.lines`:

```swift
extension Snapshotting where Value == Invoice, Format == String {
    static var receipt: Snapshotting {
        SimplySnapshotting.lines.pullback { invoice in
            let lines = invoice.lines.map { "\($0.name): \($0.cents)" }
            return ([invoice.customer] + lines).joined(separator: "\n")
        }
    }
}

@MainActor
struct InvoiceTests {
    @Test func invoice() {
        let invoice = Invoice(customer: "Blob", lines: [("Tea", 300), ("Cake", 450)])
        assertSnapshot(of: invoice, as: .receipt)
    }
}
```

The reference is:

```text
Blob
Tea: 300
Cake: 450
```

The function goes from the new type to the old one: here from `Invoice` to `String`. `SimplySnapshotting<String>` is a strategy whose value is already text.

## Choose the file extension

The new strategy keeps the extension of the old one, `txt` for `.lines`. Change it so that editors know the format:

```swift
extension Snapshotting where Value == Invoice, Format == String {
    static var markdown: Snapshotting {
        var strategy = SimplySnapshotting.lines.pullback { (invoice: Invoice) in
            "# \(invoice.customer)"
        }
        strategy.pathExtension = "md"
        return strategy
    }
}
```

## Compare a format of your own

`Diffing` says how a format is written to a file, read again, and compared. Write one if text and images don't fit. This one compares measurements, and accepts a small difference:

```swift
struct Measurements: Codable {
    var values: [Double]
}

extension Snapshotting where Value == Measurements, Format == Measurements {
    static func measurements(tolerance: Double) -> Snapshotting {
        Snapshotting(
            pathExtension: "json",
            diffing: Diffing.diff(
                toData: { (try? JSONEncoder().encode($0)) ?? Data() },
                fromData: { (try? JSONDecoder().decode(Measurements.self, from: $0)) ?? Measurements(values: []) }
            ) { reference, new in
                let isEqual = reference.values.count == new.values.count
                    && zip(reference.values, new.values).allSatisfy { abs($0 - $1) <= tolerance }
                return isEqual ? nil : ("Expected \(reference.values), but got \(new.values)", [])
            }
        )
    }
}

@MainActor
struct SensorTests {
    @Test func sensor() {
        assertSnapshot(of: Measurements(values: [0.1, 0.2]), as: .measurements(tolerance: 0.01))
    }
}
```

The comparison returns `nil` if the values match. Otherwise it returns a message, and files to attach to the test result. Create these with `DiffAttachment.data(_:name:)`.

<!-- separate example -->

## Turn the value into an image

Pull back an image strategy in the same way. Isolate the new strategy to the main actor, because views belong to it:

```swift
import SnapshotTesting
import UIKit

struct Badge {
    var text: String
}

extension Snapshotting where Value == Badge, Format == UIImage {
    @MainActor static var image: Snapshotting {
        Snapshotting<UIView, UIImage>.image.pullback { badge in
            let label = UILabel()
            label.text = badge.text
            label.sizeToFit()
            return label
        }
    }
}
```

If the value is only ready after a callback, use `asyncPullback`. [Defining custom snapshot strategies](/docs/swift-snapshot-testing/api/snapshottesting/documentation/snapshottesting/customstrategies/#Asynchronous-Strategies) shows this for a web view.

<!-- separate example -->

## Write your own assertion

A function can combine a strategy with your settings. Pass on the location of the caller, so that a failure appears at the right line, and the numbers and file names belong to the right test:

```swift
import SnapshotTesting
import Testing

@MainActor
func assertText(
    _ text: String,
    named name: String? = nil,
    fileID: StaticString = #fileID,
    file: StaticString = #filePath,
    testName: String = #function,
    line: UInt = #line,
    column: UInt = #column
) {
    assertSnapshot(
        of: text,
        as: .lines,
        named: name,
        options: SnapshotAssertionOptions(timeout: 10),
        fileID: fileID,
        file: file,
        testName: testName,
        line: line,
        column: column
    )
}

@MainActor
struct TextTests {
    @Test func text() {
        assertText("Hello")
    }
}
```

If your function has to decide what to do with a failure, call `verifySnapshot`. It takes the same arguments, and returns the message of the failure, or `nil`.
