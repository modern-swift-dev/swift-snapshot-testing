import Foundation
import InlineSnapshotTesting
import SnapshotPreviews
import SnapshotTesting

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif
#if canImport(SwiftUI)
    import SwiftUI
    import WebKit
#endif

// MARK: - Values

struct User: Codable, Equatable {
    var bio = "Blobbed around the world."
    var favoriteNumbers: [Int] = []
    var id = 1
    var name = "Blobby"
}

let user = User()
let value = user
let other = User(name: "Blob")
let user1 = User(id: 42, name: "Blob")
let user2 = User(id: 42, name: "Blob, Esq.")

struct Counter: Equatable {
    var count = 0
    var isOdd = false
    mutating func increment() {
        count += 1
        isOdd.toggle()
    }
}

@MainActor var counter = Counter()

struct Todo {}

let request = URLRequest(url: URL(fileURLWithPath: "/"))

enum Theme: String, CaseIterable {
    case light
    case dark
}

// MARK: - Snapshots

@MainActor func customInlineSnapshot(
    of value: some Encodable,
    _ message: String,
    matches expected: () -> String
) {}

@MainActor func customInlineSnapshot(
    _ message: String,
    parameter: () -> Void,
    matches expected: () -> String
) {}

#if canImport(SwiftUI)
    // MARK: - SwiftUI

    struct MyView: View {
        var body: some View {
            Text("")
        }
    }

    struct ProfileView: View {
        var theme = Theme.light

        var body: some View {
            Text("")
        }
    }

    typealias ProfileCard = MyView

    struct MyView_Previews: PreviewProvider, SnapshotProvider {
        @SnapshotBuilder static var snapshots: [PreviewSnapshot] {
            PreviewSnapshot("Default") { MyView() }
        }
    }

    // MARK: - UIKit and AppKit

    @MainActor let layer = CALayer()
    @MainActor let webView = WKWebView()

    #if canImport(UIKit)
        import UIKit

        final class MyViewController: UIViewController {}

        @MainActor let vc = MyViewController()
        @MainActor let view = UIView()
        @MainActor let path = CGPath(rect: .zero, transform: nil)

        typealias MyImage = UIImage
        @MainActor let diffing = Diffing<UIImage>.image
        let expected = UIImage()
        let actual = UIImage()
    #else
        import AppKit

        @MainActor let path = NSBezierPath()
        @MainActor let view = NSView()
    #endif
#endif
