#if os(Linux) || os(Android) || os(Windows)
    import Foundation

    public struct XCTAttachment {
        public init(data: Data) {}
        public init(data: Data, uniformTypeIdentifier: String) {}

        /// The file that the attachment was made from, if it comes from a ``DiffAttachment``.
        var file: AttachedFile?

        init(file: AttachedFile) {
            self.file = file
        }
    }
#endif
