import Foundation

/// A new, empty directory for the references or artifacts of one test.
struct TemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }

    func write(_ contents: String, to name: String) throws {
        try Data(contents.utf8).write(to: url.appendingPathComponent(name))
    }

    /// Whether the directory can't hold two files whose names differ only in case.
    func ignoresCase() throws -> Bool {
        // NB: Don't look a file up under another case. That fails in simulators, even on such a volume.
        let names = ["case-probe", "CASE-PROBE"]
        for name in names {
            try? write("", to: name)
        }
        defer {
            for name in names {
                try? FileManager.default.removeItem(at: url.appendingPathComponent(name))
            }
        }
        return try FileManager.default.contentsOfDirectory(atPath: url.path)
            .filter { names.contains($0) }
            .count < names.count
    }

    /// The contents of every file in the directory, by path relative to it.
    func files() throws -> [String: String] {
        var files: [String: String] = [:]
        for path in try FileManager.default.subpathsOfDirectory(atPath: url.path) {
            let file = url.appendingPathComponent(path)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
                continue
            }
            files[path] = try String(contentsOf: file, encoding: .utf8)
        }
        return files
    }
}
