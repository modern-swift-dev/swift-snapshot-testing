import Foundation

enum DifferenceSide {
    case first
    case second
    case both
}

struct Difference<A> {
    let elements: [A]
    let which: DifferenceSide
}

func diff<A: Hashable>(_ fst: [A], _ snd: [A]) -> [Difference<A>] {
    // NB: Compare numbers, which is faster than comparing lines.
    var ids: [A: Int] = [:]
    func id(of element: A) -> Int {
        if let id = ids[element] {
            return id
        }
        ids[element] = ids.count
        return ids.count - 1
    }
    let fstIDs = fst.map(id)
    let sndIDs = snd.map(id)

    var isRemoved = fst.map { _ in true }
    var isInserted = snd.map { _ in true }
    for match in matches(fstIDs, sndIDs) {
        isRemoved[match.fst] = false
        isInserted[match.snd] = false
    }

    var differences: [Difference<A>] = []
    func append(_ elements: ArraySlice<A>, _ which: DifferenceSide) {
        if !elements.isEmpty {
            differences.append(Difference(elements: Array(elements), which: which))
        }
    }
    var fstIdx = 0
    var sndIdx = 0
    while fstIdx < fst.count || sndIdx < snd.count {
        let removedEnd = isRemoved[fstIdx...].firstIndex(of: false) ?? fst.count
        append(fst[fstIdx ..< removedEnd], .first)
        let insertedEnd = isInserted[sndIdx...].firstIndex(of: false) ?? snd.count
        append(snd[sndIdx ..< insertedEnd], .second)

        // NB: The remaining elements are the same on both sides, in the same order.
        let len = min(
            (isRemoved[removedEnd...].firstIndex(of: true) ?? fst.count) - removedEnd,
            (isInserted[insertedEnd...].firstIndex(of: true) ?? snd.count) - insertedEnd
        )
        append(fst[removedEnd ..< removedEnd + len], .both)
        fstIdx = removedEnd + len
        sndIdx = insertedEnd + len
    }
    return differences
}

/// The indices of an element that is the same on both sides.
private struct Match {
    let fst: Int
    let snd: Int
}

/// Finds a long common subsequence.
///
/// Finding the longest one takes time for the square of the number of changes: 10 seconds for 20,000
/// reordered lines in a debug build. So if there are many elements, this first matches those that can
/// hardly be matched in another way, and searches the gaps between them.
private func matches(_ fstIDs: [Int], _ sndIDs: [Int]) -> [Match] {
    let largestGap = 8000
    var matches: [Match] = []
    var gaps = [(fst: Array(fstIDs.indices), snd: Array(sndIDs.indices))]
    while let gap = gaps.popLast() {
        let fstShared = Set(gap.fst.map { fstIDs[$0] })
        let sndShared = Set(gap.snd.map { sndIDs[$0] })
        var fst = gap.fst.filter { sndShared.contains(fstIDs[$0]) }[...]
        var snd = gap.snd.filter { fstShared.contains(sndIDs[$0]) }[...]
        while let fstIdx = fst.first, let sndIdx = snd.first, fstIDs[fstIdx] == sndIDs[sndIdx] {
            matches.append(Match(fst: fst.removeFirst(), snd: snd.removeFirst()))
        }
        while let fstIdx = fst.last, let sndIdx = snd.last, fstIDs[fstIdx] == sndIDs[sndIdx] {
            matches.append(Match(fst: fst.removeLast(), snd: snd.removeLast()))
        }
        guard !fst.isEmpty, !snd.isEmpty else {
            continue
        }

        guard fst.count + snd.count > largestGap else {
            var fstKept = fst.map(Optional.some)
            var sndKept = snd.map(Optional.some)
            for change in snd.map({ sndIDs[$0] }).difference(from: fst.map { fstIDs[$0] }) {
                switch change {
                    case let .remove(offset, _, _): fstKept[offset] = nil
                    case let .insert(offset, _, _): sndKept[offset] = nil
                }
            }
            matches += zip(fstKept.compactMap(\.self), sndKept.compactMap(\.self)).map { Match(fst: $0, snd: $1) }
            continue
        }

        // NB: Repeated elements can still be part of a unique run. Without any unique run, match the first
        //     occurrence of an element with the first one, and so on.
        let candidates = [8, 1].lazy
            .map { length in
                sharedRuns(of: length, fst.map { fstIDs[$0] }, snd.map { sndIDs[$0] })
                    .filter { $0.fst.count == 1 && $0.snd.count == 1 }
            }
            .first { !$0.isEmpty }
            ?? sharedRuns(of: 1, fst.map { fstIDs[$0] }, snd.map { sndIDs[$0] })
        let anchors = longestIncreasingSubsequence(
            candidates.flatMap { zip($0.fst, $0.snd).map { Match(fst: fst[fst.startIndex + $0], snd: snd[snd.startIndex + $1]) } }
        )
        matches += anchors
        for anchor in anchors {
            let fstGap = fst.prefix { $0 < anchor.fst }
            let sndGap = snd.prefix { $0 < anchor.snd }
            gaps.append((fst: Array(fstGap), snd: Array(sndGap)))
            fst = fst[fstGap.endIndex...].dropFirst()
            snd = snd[sndGap.endIndex...].dropFirst()
        }
        gaps.append((fst: Array(fst), snd: Array(snd)))
    }
    return matches
}

/// The offsets of every run of elements that both sides have.
private func sharedRuns(of length: Int, _ fst: [Int], _ snd: [Int]) -> [(fst: [Int], snd: [Int])] {
    func offsets(_ ids: [Int]) -> [ArraySlice<Int>: [Int]] {
        Dictionary(grouping: 0 ..< max(ids.count - length + 1, 0)) { ids[$0 ..< $0 + length] }
    }
    let sndOffsets = offsets(snd)
    return offsets(fst).compactMap { run, fstOffsets in
        sndOffsets[run].map { (fst: fstOffsets, snd: $0) }
    }
}

/// The most matches that are in the same order on both sides, found by patience sorting.
private func longestIncreasingSubsequence(_ matches: [Match]) -> [Match] {
    let matches = matches.sorted { $0.fst < $1.fst }
    // The index of the match that ends the best subsequence of every length.
    var ends: [Int] = []
    var previous: [Int?] = []
    for (index, match) in matches.enumerated() {
        var low = 0
        var high = ends.count
        while low < high {
            let middle = (low + high) / 2
            if matches[ends[middle]].snd < match.snd {
                low = middle + 1
            } else {
                high = middle
            }
        }
        previous.append(low == 0 ? nil : ends[low - 1])
        if low == ends.count {
            ends.append(index)
        } else {
            ends[low] = index
        }
    }
    var subsequence: [Match] = []
    var next = ends.last
    while let index = next {
        subsequence.append(matches[index])
        next = previous[index]
    }
    return subsequence.reversed()
}

let minus = "−"
let plus = "+"
private let figureSpace = "\u{2007}"

struct Hunk {
    var fstIdx: Int
    var fstLen: Int
    var sndIdx: Int
    var sndLen: Int
    var lines: [String]
    var isChanged: Bool

    var patchMark: String {
        let fstMark = "\(minus)\(fstIdx + 1),\(fstLen)"
        let sndMark = "\(plus)\(sndIdx + 1),\(sndLen)"
        return "@@ \(fstMark) \(sndMark) @@"
    }

    // Semigroup

    static func + (lhs: Hunk, rhs: Hunk) -> Hunk {
        Hunk(
            fstIdx: lhs.fstIdx + rhs.fstIdx,
            fstLen: lhs.fstLen + rhs.fstLen,
            sndIdx: lhs.sndIdx + rhs.sndIdx,
            sndLen: lhs.sndLen + rhs.sndLen,
            lines: lhs.lines + rhs.lines,
            isChanged: lhs.isChanged || rhs.isChanged
        )
    }

    static func += (lhs: inout Hunk, rhs: Hunk) {
        lhs.fstIdx += rhs.fstIdx
        lhs.fstLen += rhs.fstLen
        lhs.sndIdx += rhs.sndIdx
        lhs.sndLen += rhs.sndLen
        lhs.lines += rhs.lines
        lhs.isChanged = lhs.isChanged || rhs.isChanged
    }

    // Monoid

    init(fstIdx: Int = 0, fstLen: Int = 0, sndIdx: Int = 0, sndLen: Int = 0, lines: [String] = [], isChanged: Bool = false) {
        self.fstIdx = fstIdx
        self.fstLen = fstLen
        self.sndIdx = sndIdx
        self.sndLen = sndLen
        self.lines = lines
        self.isChanged = isChanged
    }

    init(idx: Int = 0, len: Int = 0, lines: [String] = []) {
        self.init(fstIdx: idx, fstLen: len, sndIdx: idx, sndLen: len, lines: lines)
    }
}

func chunk(diff diffs: [Difference<String>], context ctx: Int = 4) -> [Hunk] {
    func prepending(_ prefix: String) -> (String) -> String {
        // NB: Also mark a line that ends like a marked one, so that they look different.
        { prefix + $0 + ($0.unicodeScalars.last { $0 != "¬" } == " " ? "¬" : "") }
    }

    var current = Hunk()
    var hunks: [Hunk] = []
    for diff in diffs {
        let len = diff.elements.count

        switch diff.which {
            case .both where len > ctx * 2:
                let next = Hunk(
                    fstIdx: current.fstIdx + current.fstLen + len - ctx,
                    fstLen: ctx,
                    sndIdx: current.sndIdx + current.sndLen + len - ctx,
                    sndLen: ctx,
                    lines: (diff.elements.suffix(ctx) as ArraySlice<String>).map(prepending(figureSpace))
                )
                current += Hunk(len: ctx, lines: diff.elements.prefix(ctx).map(prepending(figureSpace)))
                if current.isChanged {
                    hunks.append(current)
                }
                current = next
            case .both where current.lines.isEmpty:
                let lines = (diff.elements.suffix(ctx) as ArraySlice<String>).map(prepending(figureSpace))
                let count = lines.count
                current += Hunk(idx: len - count, len: count, lines: lines)
            case .both:
                current += Hunk(len: len, lines: diff.elements.map(prepending(figureSpace)))
            case .first:
                current += Hunk(fstLen: len, lines: diff.elements.map(prepending(minus)), isChanged: true)
            case .second:
                current += Hunk(sndLen: len, lines: diff.elements.map(prepending(plus)), isChanged: true)
        }
    }

    if current.isChanged {
        hunks.append(current)
    }
    return hunks
}
