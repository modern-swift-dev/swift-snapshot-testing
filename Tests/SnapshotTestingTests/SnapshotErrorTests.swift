#if canImport(Testing)
    import Foundation
    @testable import SnapshotTesting
    import Testing

    #if canImport(FoundationNetworking)
        import FoundationNetworking
    #endif

    #if os(macOS)
        import AppKit
        import SpriteKit
    #elseif os(iOS) || os(tvOS)
        import SpriteKit
        import UIKit
    #endif

    extension BaseSuite {
        /// Mistakes that must fail one test instead of stopping the whole test process.
        @MainActor struct SnapshotErrorTests {
            @Test func `unencodable values`() {
                #expect(failure(of: Double.infinity, as: .json)?.hasPrefix("Failed to encode JSON:") == true)
                #expect(failure(of: "fragment", as: .plist)?.hasPrefix("Failed to encode property list:") == true)
                #expect(
                    failure(of: ["date": Date()] as [String: Any], as: .json)
                        == "Could not serialize value of type 'Dictionary<String, Any>' as JSON."
                )
            }

            @Test func `request without URL`() throws {
                var request = URLRequest(url: try #require(URL(string: "https://example.com")))
                request.url = nil

                #expect(failure(of: request, as: .curl) == "URLRequest must have a valid URL.")
            }

            @Test func `failures pass through transformations`() async {
                let failing = Snapshotting<String, String>.lines.throwingPullback { (_: Int) -> String in
                    throw SnapshotError("Failed.")
                }
                let transformed = failing.pullback { (value: String) in value.count }

                #expect(failure(of: "value", as: transformed) == "Failed.")
                #expect(await verifySnapshotAsync(of: "value", as: transformed) == "Failed.")
                #expect(failure(of: "value", as: .wait(for: 0, on: transformed)) == "Failed.")
            }

            #if os(macOS)
                @Test func `empty view`() {
                    #expect(failure(of: NSView(), as: .image)?.hasPrefix("View not renderable to image at size") == true)
                }

                @Test func `view without scene`() {
                    let view = SKView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))

                    #expect(failure(of: view, as: .image)?.hasPrefix("Could not render an SKView.") == true)
                }
            #elseif os(iOS) || os(tvOS)
                @Test func `key window without host application`() {
                    let animationsEnabled = UIView.areAnimationsEnabled
                    let view = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))

                    #expect(
                        failure(of: view, as: .image(drawHierarchyInKeyWindow: true))
                            == "'drawHierarchyInKeyWindow' requires tests to be run in a host application."
                    )
                    #expect(UIView.areAnimationsEnabled == animationsEnabled)
                }

                @Test func viewWithoutScene() {
                    let animationsEnabled = UIView.areAnimationsEnabled
                    let view = SKView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))

                    #expect(failure(of: view, as: .image)?.hasPrefix("Could not render an SKView.") == true)
                    #expect(UIView.areAnimationsEnabled == animationsEnabled)
                }
            #endif

            private func failure<Value>(of value: Value, as strategy: Snapshotting<Value, some Any>) -> String? {
                verifySnapshot(of: value, as: strategy, options: .init(record: .never))
            }
        }
    }
#endif
