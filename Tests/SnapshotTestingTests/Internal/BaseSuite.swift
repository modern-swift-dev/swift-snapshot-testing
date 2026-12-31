#if canImport(Testing)
    import SnapshotTesting
    import Testing

    // NB: Snapshots share UIKit's animation setting, which some tests check, and synchronous tests block the
    //     main queue, which the views of other tests need.
    @MainActor
    @Suite(.serialized, .snapshots(record: .failed, diffTool: .ksdiff)) struct BaseSuite {}
#endif
