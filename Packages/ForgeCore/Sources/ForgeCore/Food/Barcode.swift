import Foundation

public enum Barcode {
    /// A valid EAN-8 or EAN-13 code. UPC-A gets its leading zero and UPC-E is written out in full,
    /// so one product always has one code. Nil when the check digit is wrong, which catches typing mistakes.
    public static func normalized(_ text: String) -> String? {
        let digits = text.filter { !$0.isWhitespace && $0 != "-" }
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        switch digits.count {
        case 13: return isValid(digits) ? digits : nil
        case 12: return isValid(digits) ? "0" + digits : nil
        case 8:
            if isValid(digits) { return digits }
            return expandedUPCE(digits).flatMap { isValid($0) ? "0" + $0 : nil }
        default: return nil
        }
    }

    static func isValid(_ digits: String) -> Bool {
        let values = digits.compactMap(\.wholeNumberValue)
        guard values.count == digits.count, let check = values.last, values.contains(where: { $0 > 0 }) else { return false }
        let sum = values.dropLast().reversed().enumerated().map { $0.offset % 2 == 0 ? $0.element * 3 : $0.element }.reduce(0, +)
        return (10 - sum % 10) % 10 == check
    }

    static func expandedUPCE(_ code: String) -> String? {
        let d = code.map(String.init)
        guard d.count == 8, d[0] == "0" || d[0] == "1" else { return nil }
        let body = switch d[6] {
        case "0", "1", "2": d[1] + d[2] + d[6] + "0000" + d[3] + d[4] + d[5]
        case "3": d[1] + d[2] + d[3] + "00000" + d[4] + d[5]
        case "4": d[1] + d[2] + d[3] + d[4] + "00000" + d[5]
        default: d[1] + d[2] + d[3] + d[4] + d[5] + "0000" + d[6]
        }
        return d[0] + body + d[7]
    }
}
