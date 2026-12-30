#if canImport(Testing)
    import Foundation
    import SnapshotTesting
    import Testing

    #if os(macOS)
        import AppKit
    #elseif os(iOS) || os(tvOS)
        import SwiftUI
        import UIKit
    #endif

    extension BaseSuite {
        @MainActor struct TextStrategyTests {
            /// Cases whose descriptions need quoting.
            enum Input: String, CaseIterable, CustomStringConvertible {
                case plain
                case quoted = "say \"hi\""
                case separated = "a,b\nc"

                var description: String {
                    rawValue
                }
            }

            @Test func `function values are quoted as CSV`() throws {
                #expect(
                    try csv { "\($0.rawValue.count)\"\u{301}" } == """
                    "plain","5""\u{301}"
                    "say ""hi""\","8""\u{301}"
                    "a,b
                    c","5""\u{301}"
                    """
                )
                #expect(try csv { _ in "" } == "\"plain\",\"\"\n\"say \"\"hi\"\"\",\"\"\n\"a,b\nc\",\"\"")
            }

            @Test func `different functions have different snapshots`() throws {
                // Without quoting, both write the row of `quoted` twice.
                let row = "\"\n\"say \"hi\"\",\""
                let first = try csv { [.plain: "x\(row)y", .quoted: "z"][$0] ?? "" }
                let second = try csv { [.plain: "x", .quoted: "y\(row)z"][$0] ?? "" }
                #expect(first != second)
            }

            @Test func `binary property list names the setting to change`() {
                let failure = verifySnapshot(
                    of: ["key": "value"],
                    as: .plist(PropertyListEncoder()),
                    options: .init(record: .never)
                )
                #expect(
                    failure == """
                    Failed to encode property list: The encoder must produce text. \
                    Set the 'outputFormat' of the PropertyListEncoder to '.xml'.
                    """
                )
            }

            #if os(macOS)
                @Test func `only object addresses are removed from view descriptions`() throws {
                    let view = NSStackView(views: [
                        NSTextField(labelWithString: "0xff"),
                        NSTextField(labelWithString: "at: 0x600002c04000"),
                        NSButton(title: "0xDEADBEEF", target: nil, action: nil),
                        NSImageView(image: NSImage(size: NSSize(width: 5, height: 5))),
                        NSSlider(),
                        NSScrollView()
                    ])
                    view.wantsLayer = true
                    let description = try snapshotText(of: view, as: .recursiveDescription)

                    #expect(description.contains("NSTextField \"0xff\" f="))
                    #expect(description.contains("NSTextField \"at: 0x600002c04000\" f="))
                    #expect(description.contains("NSButton \"0xDEADBEEF\" f="))
                    #expect(description.contains("NSImageView \"<NSImage Size={5, 5} "))
                    #expect(description.contains("=> <NSViewBackingLayer>"))
                    #expect(addresses(in: description) == ["0x600002c04000"])
                }
            #elseif os(iOS) || os(tvOS)
                @Test func `only object addresses are removed from view descriptions`() throws {
                    let view = UIStackView(arrangedSubviews: [
                        label("0xff"),
                        label("at: 0x600002c04000"),
                        UIButton(configuration: .filled()),
                        UIImageView(image: UIImage(systemName: "plus.circle")),
                        UITextField(),
                        UITableView(),
                        UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout()),
                        UIHostingController(rootView: List { Text("0xfe") }).view
                    ])
                    view.frame = CGRect(x: 0, y: 0, width: 300, height: 800)
                    view.addGestureRecognizer(UITapGestureRecognizer())
                    let description = try snapshotText(of: view as UIView, as: .recursiveDescription)

                    #expect(description.contains("<UILabel; frame"))
                    #expect(description.contains("text = '0xff'"))
                    #expect(description.contains("text = 'at: 0x600002c04000'"))
                    #expect(description.contains("layer = <CALayer>"))
                    #expect(addresses(in: description) == ["0x600002c04000"], "\(description)")

                    let controller = UITabBarController()
                    controller.viewControllers = [UINavigationController(rootViewController: UITableViewController())]
                    let hierarchy = try snapshotText(of: controller as UIViewController, as: .hierarchy)
                    #expect(hierarchy.contains("<UITabBarController>, state: "))
                    #expect(addresses(in: hierarchy).isEmpty, "\(hierarchy)")
                }

                private func label(_ text: String) -> UILabel {
                    let label = UILabel()
                    label.text = text
                    return label
                }
            #endif

            /// The numbers that are long enough to be an address on a 64-bit platform.
            private func addresses(in text: String) -> [String] {
                text.matches(of: /0x[0-9a-f]{8,}/).map { String($0.output) }
            }

            private func csv(_ function: @escaping (Input) -> String) throws -> String {
                try snapshotText(of: function, as: Snapshotting<Input, String>.func(into: .lines))
            }
        }
    }
#endif
