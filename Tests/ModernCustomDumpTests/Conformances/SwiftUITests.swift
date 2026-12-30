#if canImport(SwiftUI)
    import ModernCustomDump
    import SwiftUI
    import Testing

    struct SwiftUITests {
        private func dump(_ key: LocalizedStringKey) -> String {
            String(customDumping: key)
        }

        @Test func `percent signs are unchanged`() {
            #expect(dump("100% sure") == #""100% sure""#)
            #expect(dump("%d %@ %") == #""%d %@ %""#)
            #expect(dump("\(100)% sure") == #""100% sure""#)
        }

        @Test func `arguments of every kind are shown in their place`() {
            #expect(dump("\(Text("Blob")) is \(42)") == #""Blob is 42""#)
            #expect(dump("\(Text("\(Text(verbatim: "50%")) of \(8)")) \(1.5, specifier: "%.2f")") == #""50% of 8 1.50""#)
            #expect(dump("\("Blob") \(AttributedString("Jr."))") == #""Blob Jr.""#)
            #expect(dump("\(LocalizedStringResource("\(3) users")) online") == #""3 users online""#)
            #expect(dump("\(NSNumber(value: 3), formatter: NumberFormatter()) users") == #""3 users""#)
        }

        @Test func `a placeholder stands for what cannot be shown`() {
            #expect(dump("\(Image(systemName: "star")) \(5)") == #""(Image) 5""#)
            #expect(dump("At \(Date(timeIntervalSince1970: 0), style: .timer): \(5)") == #""At (Text): 5""#)
        }
    }
#endif
