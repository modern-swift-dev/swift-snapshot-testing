import IssueReportingTestSupport
import ModernCustomDump
import Testing

#if !os(Android)
    struct ExpectDifferenceClassTests {
        @Test func `an object is not supported`() {
            let counter = Counter(count: 1)
            withKnownIssue {
                expectDifference(counter, "Counting") {
                    $0.count = 999
                }
            } matching: {
                $0.description.contains("Counting - expectDifference does not support classes, but Counter is a class.")
            }
            #expect(counter.count == 1)
        }

        @Test func `an object with an operation is not supported`() {
            let counter = Counter(count: 1)
            withKnownIssue {
                expectDifference(counter) {
                    counter.count += 1
                } changes: {
                    $0.count = 2
                }
            } matching: {
                $0.description.contains("expectDifference does not support classes, but Counter is a class.")
            }
            #expect(counter.count == 1)
        }

        @Test func `an object with an async operation is not supported`() async {
            let counter = Counter(count: 1)
            await withKnownIssue {
                await expectDifference(counter) {
                    await Task.yield()
                    counter.count += 1
                } changes: {
                    $0.count = 2
                }
            } matching: {
                $0.description.contains("expectDifference does not support classes, but Counter is a class.")
            }
            #expect(counter.count == 1)
        }

        @Test func `an optional object is not supported`() {
            let counter: Counter? = Counter(count: 1)
            withKnownIssue {
                expectDifference(counter) {
                    $0?.count = 999
                }
            } matching: {
                $0.description.contains("does not support classes")
            }
            #expect(counter?.count == 1)
        }
    }

    private final class Counter: Equatable {
        var count: Int

        init(count: Int) {
            self.count = count
        }

        static func == (lhs: Counter, rhs: Counter) -> Bool {
            lhs.count == rhs.count
        }
    }
#endif
