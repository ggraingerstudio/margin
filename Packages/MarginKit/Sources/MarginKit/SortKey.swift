import Foundation

/// Fractional ordering keys. A key can always be made between two others, so moving a row
/// rewrites that row and nothing else.
///
/// A key is a whole number and an optional fraction, in base 62. The first character says how
/// long the whole number is (`a` = 1 digit, `b` = 2 … and `Z`, `Y` … going down), which keeps
/// keys short when rows are only ever added at the end. Keys compare as plain ASCII, the same
/// in Swift and in SQLite.
public enum SortKey {
    /// The key for the first row in an empty list.
    public static let first = "a0"

    private static let digits = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz".utf8)
    private static let zero = UInt8(ascii: "0")
    private static let last = UInt8(ascii: "z")

    /// A key after `lower` and before `upper`. Nil means there is no row on that side.
    ///
    /// Bounds that aren't keys are ignored. If the bounds are equal or reversed, which only bad
    /// data can cause, the result comes after `lower`.
    public static func between(_ lower: String?, _ upper: String?) -> String {
        let low = lower.flatMap(Parts.init)
        var high = upper.flatMap(Parts.init)
        if let lowKey = low, let highKey = high, lowKey.text >= highKey.text {
            high = nil
        }
        return key(low, high).text
    }

    /// `count` keys in order after `lower` and before `upper`, for pasting or stamping rows.
    public static func sequence(_ count: Int, after lower: String? = nil, before upper: String? = nil) -> [String] {
        var keys: [String] = []
        var previous = lower
        for _ in 0 ..< max(0, count) {
            let next = between(previous, upper)
            keys.append(next)
            previous = next
        }
        return keys
    }

    private static func key(_ low: Parts?, _ high: Parts?) -> Parts {
        switch (low, high) {
        case (nil, nil):
            return Parts(whole: Array(first.utf8), fraction: [])
        case let (low?, nil):
            if let next = incremented(low.whole) {
                return Parts(whole: next, fraction: [])
            }
            return Parts(whole: low.whole, fraction: midpoint(low.fraction, nil))
        case let (nil, high?):
            if !high.fraction.isEmpty {
                return Parts(whole: high.whole, fraction: [])
            }
            if let previous = decremented(high.whole) {
                return Parts(whole: previous, fraction: [])
            }
            // Below the smallest whole number there is no room; 62^26 rows away from `first`.
            return high
        case let (low?, high?):
            if low.whole == high.whole {
                return Parts(whole: low.whole, fraction: midpoint(low.fraction, high.fraction))
            }
            if let next = incremented(low.whole) {
                let candidate = Parts(whole: next, fraction: [])
                if candidate.text < high.text {
                    return candidate
                }
            }
            return Parts(whole: low.whole, fraction: midpoint(low.fraction, nil))
        }
    }

    /// A fraction strictly between two others. `high` nil means 1. Never ends in zero, so there
    /// is always room below it.
    private static func midpoint(_ low: [UInt8], _ high: [UInt8]?) -> [UInt8] {
        if let high {
            var shared = 0
            while shared < high.count, (shared < low.count ? low[shared] : zero) == high[shared] {
                shared += 1
            }
            if shared > 0 {
                return high[..<shared] + midpoint(Array(low.dropFirst(shared)), Array(high[shared...]))
            }
        }
        let lowDigit = low.first.map(value) ?? 0
        let highDigit = high?.first.map(value) ?? digits.count
        if highDigit - lowDigit > 1 {
            return [digits[(lowDigit + highDigit + 1) / 2]]
        }
        if let high, high.count > 1 {
            return [high[0]]
        }
        return [digits[lowDigit]] + midpoint(Array(low.dropFirst()), nil)
    }

    private static func incremented(_ whole: [UInt8]) -> [UInt8]? {
        var result = whole
        for index in result.indices.dropFirst().reversed() {
            if result[index] != last {
                result[index] = digits[value(result[index]) + 1]
                return result
            }
            result[index] = zero
        }
        switch whole[0] {
        case UInt8(ascii: "Z"): return Array("a0".utf8)
        case last: return nil
        default: return resized(whole[0] + 1, filledWith: zero)
        }
    }

    private static func decremented(_ whole: [UInt8]) -> [UInt8]? {
        var result = whole
        for index in result.indices.dropFirst().reversed() {
            if result[index] != zero {
                result[index] = digits[value(result[index]) - 1]
                return result
            }
            result[index] = last
        }
        switch whole[0] {
        case UInt8(ascii: "a"): return Array("Zz".utf8)
        case UInt8(ascii: "A"): return nil
        default: return resized(whole[0] - 1, filledWith: last)
        }
    }

    private static func resized(_ head: UInt8, filledWith digit: UInt8) -> [UInt8]? {
        wholeLength(head).map { [head] + Array(repeating: digit, count: $0 - 1) }
    }

    /// Characters in a whole number, counting its first one.
    private static func wholeLength(_ head: UInt8) -> Int? {
        switch head {
        case UInt8(ascii: "a") ... UInt8(ascii: "z"): Int(head - UInt8(ascii: "a")) + 2
        case UInt8(ascii: "A") ... UInt8(ascii: "Z"): Int(UInt8(ascii: "Z") - head) + 2
        default: nil
        }
    }

    private static func value(_ digit: UInt8) -> Int {
        digits.firstIndex(of: digit) ?? 0
    }

    private struct Parts {
        var whole: [UInt8]
        var fraction: [UInt8]

        var text: String {
            String(bytes: whole + fraction, encoding: .utf8) ?? SortKey.first
        }

        init(whole: [UInt8], fraction: [UInt8]) {
            self.whole = whole
            self.fraction = fraction
        }

        init?(_ key: String) {
            let bytes = Array(key.utf8)
            guard let head = bytes.first, let length = wholeLength(head), bytes.count >= length,
                  bytes.allSatisfy(digits.contains), bytes.count == length || bytes.last != zero
            else { return nil }
            whole = Array(bytes[..<length])
            fraction = Array(bytes[length...])
        }
    }
}
