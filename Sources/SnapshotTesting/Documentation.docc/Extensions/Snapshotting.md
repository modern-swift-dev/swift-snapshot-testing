# ``SnapshotTesting/Snapshotting``

## Overview

### Values without an order

Swift sets and dictionaries have a different order in every run of the tests, so a strategy that
prints them as they are fails at random. These strategies depend on the order:

| Strategy | Depends on | Use instead |
| --- | --- | --- |
| `description` | The order of sets and dictionaries, and the addresses of `NSObject` subclasses that don't override `description` | The `customDump` strategy of the SnapshotTestingCustomDump module, which sorts sets and dictionaries and prints no addresses |
| `json`, `plist` | The order of sets, and of dictionaries whose keys are neither strings nor integers, such as enums. They are encoded as arrays | `customDump`, or encode a sorted array. The keys of a dictionary can also conform to `CodingKeyRepresentable` |
| `json(_:)` | The same, and the order of all keys unless the encoder's `outputFormatting` contains `.sortedKeys` | An encoder with `.sortedKeys` |
| `func(into:)` | The order that the strategy for the output depends on | `.func(into: .customDump)` |
| `lines` | The order in which you create the text | A text created from sorted values |

## Topics

### Strategies

- ``curl``
- ``data``
- ``description``
- ``elementsDescription-20h0f``
- ``elementsDescription-90719``
- ``elementsDescription(numberFormatter:)-1g0wq``
- ``elementsDescription(numberFormatter:)-8g5ik``
- ``func(into:)``
- ``image-3qu9``
- ``image-4k9c6``
- ``image-4nvp5``
- ``image-5ftbk``
- ``image-6dlw3``
- ``image-8awwl``
- ``image-8eey6``
- ``json-745rx``
- ``json-9cu20``
- ``json(_:)``
- ``lines``
- ``plist``
- ``plist(_:)``
- ``raw``
- ``raw(pretty:)``
- ``recursiveDescription-4yeu9``
- ``recursiveDescription-9o7``

### Defining a strategy

- ``init(pathExtension:diffing:snapshot:)``
- ``init(pathExtension:diffing:asyncSnapshot:)``
- ``init(pathExtension:diffing:)``

### Transforming strategies

- ``pullback(_:)``
- ``asyncPullback(_:)``
- ``wait(for:on:)``

### Properties

- ``snapshot``
- ``diffing``
- ``pathExtension``

### Supporting types

- ``SimplySnapshotting``
- ``ImageSnapshotOptions``
- ``SwiftUISnapshotLayout``
