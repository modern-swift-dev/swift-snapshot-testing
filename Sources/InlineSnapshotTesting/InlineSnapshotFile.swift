import Foundation

/// Writes the recordings of all files, and prints an error for each one that is not written.
///
/// The tests have ended when this runs, so it can't record an issue for them.
func writeInlineSnapshots() {
    let recordings = inlineSnapshotState.withLock { state in
        defer { state.removeAll() }
        return state
    }
    for (file, recordings) in recordings {
        let path = "\(file.path)"
        for unplaced in writeInlineSnapshots(recordings, toFile: path, builtAt: buildDate(of: file)) {
            let recording = unplaced.recording
            FileHandle.standardError.write(
                Data(
                    """
                    \(path):\(recording.line):\(recording.column): error: \
                    The inline snapshot recorded by "\(recording.function)" was not written. \
                    \(unplaced.reason)

                    """.utf8
                )
            )
        }
    }
}

/// Writes recordings into a source file.
///
/// The file is locked while it is read and written, so that test processes that record into the same
/// file take turns.
///
/// - Parameters:
///   - recordings: The snapshots recorded in the file.
///   - path: The path of the file.
///   - buildDate: When the test was built, or `nil` if that is unknown.
/// - Returns: The recordings that were not written.
@_spi(Internals) public func writeInlineSnapshots(
    _ recordings: [InlineSnapshot],
    toFile path: String,
    builtAt buildDate: Date?
) -> [UnplacedInlineSnapshot] {
    do {
        let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        let file = try FileHandle(forUpdating: url)
        defer { try? file.close() }
        // NB: Closing the file unlocks it. If the file system can't lock, write without a lock.
        while flock(file.fileDescriptor, LOCK_EX) != 0, errno == EINTR {}

        let changeDate = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
        let data = try file.readToEnd() ?? Data()
        guard let source = String(bytes: data, encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        let rewrite = rewriteInlineSnapshots(
            in: source,
            recordings: recordings,
            sourceChangedSinceBuild: buildDate.map { changeDate ?? .distantFuture > $0 } ?? true
        )
        if !rewrite.source.utf8.elementsEqual(source.utf8) {
            // NB: Keep the file instead of replacing it, because other processes wait for its lock.
            try file.seek(toOffset: 0)
            try file.write(contentsOf: Data(rewrite.source.utf8))
            try file.truncate(atOffset: file.offset())
        }
        return rewrite.unplaced
    } catch {
        return recordings.map {
            UnplacedInlineSnapshot(recording: $0, reason: .fileError(error.localizedDescription))
        }
    }
}

/// When the binary that contains a test file was built.
///
/// A file that changed later doesn't have the lines and columns that its tests report.
private func buildDate(of file: File) -> Date? {
    guard let path = imagePath(of: file) else {
        return nil
    }
    let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    return try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
}

/// The path of the binary that contains a test file.
private func imagePath(of file: File) -> String? {
    #if canImport(Darwin)
        // NB: The path literal is in the binary that the file was compiled into.
        var image = Dl_info()
        guard file.path.hasPointerRepresentation,
              dladdr(file.path.utf8Start, &image) != 0 else {
            return nil
        }
        return image.dli_fname.map { String(cString: $0) }
    #elseif os(Linux) || os(Android)
        // NB: Swift can't call 'dladdr' here, but the package manager links tests into the executable.
        return "/proc/self/exe"
    #else
        return nil
    #endif
}
