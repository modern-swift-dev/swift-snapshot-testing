import Foundation

/// The snapshots that a test process recorded in one source file.
@_spi(Internals) public struct InlineSnapshotRecordings: Sendable {
    public var path: String

    /// When the test was built, or `nil` if that is unknown.
    public var buildDate: Date?

    public var recordings: [InlineSnapshot]

    public init(path: String, buildDate: Date?, recordings: [InlineSnapshot]) {
        self.path = path
        self.buildDate = buildDate
        self.recordings = recordings
    }
}

/// Writes everything this process recorded, and prints an error for each snapshot that is not written.
///
/// The tests have ended when this runs, so it can't record an issue for them.
func writeInlineSnapshots() {
    let files = inlineSnapshotState.withLock { state in
        defer { state.removeAll() }
        return state
    }
    let errors = writeInlineSnapshots(files.map { file, log in
        InlineSnapshotRecordings(path: "\(file.path)", buildDate: buildDate(of: file), recordings: log.recordings)
    })
    for error in errors {
        FileHandle.standardError.write(Data("\(error)\n".utf8))
    }
}

/// Writes recordings into their source files.
///
/// - Returns: An error for each snapshot that was not written, in the format of compiler errors.
@_spi(Internals) public func writeInlineSnapshots(_ files: [InlineSnapshotRecordings]) -> [String] {
    var errors: [String] = []
    for file in files where file.recordings.contains(where: { !$0.isUnchanged }) {
        for unplaced in writeInlineSnapshots(file.recordings, toFile: file.path, builtAt: file.buildDate) {
            let recording = unplaced.recording
            let error = """
            \(file.path):\(recording.line):\(recording.column): error: The inline snapshot recorded by \
            "\(recording.function)" was not written. \(unplaced.reason)
            """
            // NB: An assertion that ran with several values is reported once.
            if !errors.contains(error) {
                errors.append(error)
            }
        }
    }
    return errors
}

/// Writes recordings into a source file.
///
/// The file is locked while it is read and written, so that test processes that record into the same
/// file take turns. A symbolic link is followed, and the file keeps its permissions.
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

        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        // NB: The root user can open a read-only file for writing.
        if let permissions = attributes[.posixPermissions] as? Int, permissions & 0o222 == 0 {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: url.path])
        }
        let changeDate = attributes[.modificationDate] as? Date
        let data = try file.readToEnd() ?? Data()
        let byteOrderMark = data.prefix(data.starts(with: [0xEF, 0xBB, 0xBF]) ? 3 : 0)
        guard let source = String(bytes: data.dropFirst(byteOrderMark.count), encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        let rewrite = rewriteInlineSnapshots(
            in: source,
            recordings: recordings,
            sourceChangedSinceBuild: buildDate.map { changeDate ?? .distantFuture > $0 } ?? true
        )
        let newData = byteOrderMark + Data(rewrite.source.utf8)
        if newData != data {
            do {
                try file.replaceContents(with: newData)
            } catch {
                // NB: For example, the disk is full.
                try? file.replaceContents(with: data)
                throw error
            }
        }
        return rewrite.unplaced
    } catch {
        return recordings.unplaced(.fileError(error.localizedDescription))
    }
}

private extension FileHandle {
    /// Writes into the same file instead of a new one, because other processes wait for its lock.
    func replaceContents(with data: Data) throws {
        try seek(toOffset: 0)
        try write(contentsOf: data)
        try truncate(atOffset: UInt64(data.count))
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
