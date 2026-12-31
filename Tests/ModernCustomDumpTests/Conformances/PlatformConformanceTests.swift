import Foundation
import ModernCustomDump
import Testing

#if canImport(CoreImage)
    import CoreImage
#endif
#if canImport(CoreLocation)
    import CoreLocation
#endif
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif
#if canImport(UIKit) && !os(watchOS)
    import UIKit
#endif
#if canImport(UserNotifications)
    import UserNotifications
#endif

/// Types that were missing or incomplete on some platforms.
struct PlatformConformanceTests {
    #if canImport(ObjectiveC) || FoundationNetworking && canImport(FoundationNetworking)
        @Test func `a request shows what it sends`() throws {
            let url = try #require(URL(string: "https://example.com/users"))
            let request = NSMutableURLRequest(url: url)
            request.httpMethod = "DELETE"
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.httpBody = Data("{}".utf8)
            request.networkServiceType = .background

            let dump = String(customDumping: request as NSURLRequest)
            #expect(dump.hasPrefix("URLRequest(\n"))
            #expect(dump.contains("\n  url: URL(https://example.com/users),\n"))
            #expect(dump.contains("\n  httpMethod: \"DELETE\",\n"))
            #expect(dump.contains("\n  allHTTPHeaderFields: [\n    \"Accept\": \"application/json\"\n  ],\n"))
            #expect(dump.contains("\n  httpBody: Data(2 bytes, 0x7b7d),\n"))
            #expect(dump.contains("\n  networkServiceType: URLRequest.NetworkServiceType.background,\n"))
            #expect(diff(request, NSURLRequest(url: url)) != nil)
        }
    #endif

    @Test func `an attributed string shows its characters`() {
        var string = AttributedString("Hello, ")
        string.append(AttributedString("Blob"))
        #expect(String(customDumping: string) == #""Hello, Blob""#)
    }

    @Test func `a duration shows its units`() {
        #expect(String(customDumping: Duration.seconds(5) + .milliseconds(123)) == "5 seconds, 123 milliseconds")
    }

    #if canImport(ObjectiveC)
        @Test func `an exception shows its name and reason`() {
            #expect(
                String(customDumping: NSException(name: .genericException, reason: "Oops!")) == """
                NSException(
                  name: NSGenericException,
                  reason: "Oops!",
                  userInfo: nil
                )
                """
            )
        }

        @Test func `an expression shows its format`() {
            #expect(String(customDumping: NSExpression(format: "1 + 1")) == "1 + 1")
        }

        @Test func `an object for a time zone is a time zone`() throws {
            let timeZone = try #require(NSTimeZone(name: "Asia/Tokyo"))
            #expect(String(customDumping: timeZone) == "TimeZone(identifier: \"Asia/Tokyo\")")
        }
    #endif

    #if canImport(CoreImage)
        @Test func `an unknown alpha mode has balanced parentheses`() throws {
            // The initializer of an imported enum accepts every raw value.
            let mode = try #require(CIRenderDestinationAlphaMode(rawValue: 99))
            #expect(String(customDumping: mode) == "CIRenderDestinationAlphaMode.(@unknown default, rawValue: 99)")
        }
    #endif

    #if canImport(CoreLocation)
        @Test func `the maritime activity has a name`() throws {
            // The case is newer than the oldest supported systems, its raw value is not.
            let type = try #require(CLActivityType(rawValue: 6))
            #expect(String(customDumping: type) == "CLActivityType.maritime")
        }
    #endif

    #if canImport(UIKit) && !os(watchOS)
        @Test func `unknown control states appear once`() {
            #expect(
                String(customDumping: UIControl.State(rawValue: 1 << 10)) == """
                Set([
                  UIControl.State.normal,
                  UIControl.State(rawValue: 1024)
                ])
                """
            )
        }
    #endif

    #if canImport(UserNotifications)
        @Test func `notification options have names, and unknown bits appear once`() {
            #expect(
                String(customDumping: UNAuthorizationOptions(rawValue: 1 << 8 | 1 << 20)) == """
                Set([
                  UNAuthorizationOptions.timeSensitive,
                  UNAuthorizationOptions(rawValue: 1048576)
                ])
                """
            )
            #expect(
                String(customDumping: [.sound, .init(rawValue: 1 << 20)] as UNNotificationPresentationOptions) == """
                Set([
                  UNNotificationPresentationOptions.sound,
                  UNNotificationPresentationOptions(rawValue: 1048576)
                ])
                """
            )
        }

        @Test func `an interruption level has a name`() {
            #expect(
                String(customDumping: UNNotificationInterruptionLevel.timeSensitive)
                    == "UNNotificationInterruptionLevel.timeSensitive"
            )
        }
    #endif
}
