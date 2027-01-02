import Foundation

package struct Version: Comparable, CustomStringConvertible, Sendable {
    private let numbers: [Int]

    package init?(_ text: String) {
        let parts = text.drop { $0 == "v" || $0 == "V" }.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { part in part.allSatisfy { $0.isASCII && $0.isNumber } ? Int(part) : nil }
        guard (1...4).contains(parts.count), numbers.count == parts.count else { return nil }
        self.numbers = numbers
    }

    package var description: String { numbers.map(String.init).joined(separator: ".") }

    private var padded: [Int] { numbers + Array(repeating: 0, count: 4 - numbers.count) }

    package static func == (a: Version, b: Version) -> Bool { a.padded == b.padded }
    package static func < (a: Version, b: Version) -> Bool { a.padded.lexicographicallyPrecedes(b.padded) }
}
