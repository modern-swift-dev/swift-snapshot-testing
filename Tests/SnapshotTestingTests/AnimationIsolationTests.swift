#if os(iOS) || os(tvOS)
    import SnapshotTesting
    import Testing
    import UIKit

    extension BaseSuite {
        @MainActor struct AnimationIsolationTests {
            @Test func `overlapping snapshots keep their animation setting`() async {
                var isEnabledDuringSecond = false
                var isFirstFinished = false
                withSnapshotTesting(animations: .disabled) {
                    Snapshotting<UIViewController, UIImage>.image(settlingDelay: 0.05)
                        .snapshot(UIViewController())
                        .run { _ in isFirstFinished = true }
                }
                #expect(!UIView.areAnimationsEnabled)

                withSnapshotTesting(animations: .enabled) {
                    let second = Snapshotting<UIViewController, UIImage>.image {
                        isEnabledDuringSecond = UIView.areAnimationsEnabled
                    }
                    second.snapshot(UIViewController()).run { _ in }
                }
                #expect(isEnabledDuringSecond)
                #expect(!UIView.areAnimationsEnabled)

                while !isFirstFinished {
                    try? await Task.sleep(for: .milliseconds(10))
                }
                #expect(UIView.areAnimationsEnabled)
            }
        }
    }
#endif
