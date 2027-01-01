// Only the standard library here: `make test` runs it on Linux too.

/// A version such as v0.3-testing. Missing numbers are zeros, and a test version comes before the final one.
struct Version {
    private let numbers: [Int]
    private let isFinal: Bool

    init?(_ text: String) {
        let parts = (text.hasPrefix("v") ? text.dropFirst() : text[...]).split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let numbers = parts[0].split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !numbers.contains(nil) else { return nil }
        self.numbers = numbers.compactMap { $0 }
        isFinal = parts.count == 1
    }

    /// False if one of them is not a version.
    static func isNewer(_ a: String, than b: String) -> Bool {
        guard let a = Version(a), let b = Version(b) else { return false }
        for i in 0..<max(a.numbers.count, b.numbers.count) {
            let x = i < a.numbers.count ? a.numbers[i] : 0
            let y = i < b.numbers.count ? b.numbers[i] : 0
            if x != y { return x > y }
        }
        return a.isFinal && !b.isFinal
    }
}
