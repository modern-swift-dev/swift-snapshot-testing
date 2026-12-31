#if os(iOS) || os(tvOS)
    import SnapshotTesting
    import UIKit
    import XCTest

    /// The tests run in the order of their names.
    @MainActor final class ExceptionTests: XCTestCase {
        func test1ExceptionDuringSnapshot() {
            XCTExpectFailure()

            assertSnapshot(of: RaisingView(frame: CGRect(x: 0, y: 0, width: 10, height: 10)), as: .image)
        }

        func test2AnimationsAreEnabledAfterException() {
            XCTAssert(UIView.areAnimationsEnabled)
        }
    }

    /// Raises an exception when it moves to a window for the first time, like UIKit does for a view in the
    /// wrong place.
    private final class RaisingView: UIView {
        private var hasRaised = false

        override func willMove(toWindow window: UIWindow?) {
            guard !hasRaised else {
                return
            }
            hasRaised = true
            NSException(name: .genericException, reason: "Raised on purpose").raise()
        }
    }
#endif
