import ReversiDomain

private indirect enum JSONValue {
    case object([String: JSONValue])
    case array([JSONValue])
    case string(String)
    case number(String)
    case bool(Bool)
    case null
}

/// Parses page settings with serde-compatible JSON type checks.
public enum SettingParser {
    /// Parses a setting, returning nil for malformed JSON or wrong field types.
    public static func parse(_ text: String) -> Setting? {
        if text == "null" { return Setting() }
        var reader = JSONReader(Array(text.utf8))
        guard let value = reader.read(), reader.finished,
            case .object(let fields) = value
        else { return nil }
        var setting = Setting()
        for (key, value) in fields {
            switch key {
            case "Mode":
                guard let n = integer32(value), let v = Mode(rawValue: n) else { return nil }
                setting.mode = v
            case "Type":
                guard let n = integer32(value), let v = Level(rawValue: n) else { return nil }
                setting.level = v
            case "Player":
                guard let n = integer32(value), let v = Color(rawValue: n) else { return nil }
                setting.player = v
            case "Assist":
                guard let n = integer32(value), let v = Assist(rawValue: n) else { return nil }
                setting.assist = v
            case "GameSpd":
                guard let n = integer32(value), let v = Speed(rawValue: n) else { return nil }
                setting.speed = v
            case "EndAnim":
                guard let n = integer32(value), n == 0 || n == 1 else { return nil }
                setting.endAnim = n == 1
            case "MasuCntMenu":
                guard let n = integer32(value) else { return nil }
                setting.masuCntMenu = n
            case "MasuCnt":
                guard let n = integer(value), n >= 0 else { return nil }
                setting.size = n
            case "EndInterVal":
                guard let n = integer64(value) else { return nil }
                setting.endInterval = n
            case "PlayerColor1":
                guard let s = string(value) else { return nil }
                setting.playerColor1 = s
            case "PlayerColor2":
                guard let s = string(value) else { return nil }
                setting.playerColor2 = s
            case "BackGroundColor":
                guard let s = string(value) else { return nil }
                setting.backgroundColor = s
            case "BorderColor":
                guard let s = string(value) else { return nil }
                setting.borderColor = s
            default: break
            }
        }
        return setting
    }
}

private func string(_ value: JSONValue) -> String? {
    if case .string(let text) = value { return text }
    return nil
}

private func integer(_ value: JSONValue) -> Int? {
    guard case .number(let text) = value,
        !text.contains("."), !text.contains("e"), !text.contains("E")
    else { return nil }
    return Int(text)
}

private func integer32(_ value: JSONValue) -> Int? {
    guard let result = integer(value), result >= Int(Int32.min),
        result <= Int(Int32.max)
    else { return nil }
    return result
}

private func integer64(_ value: JSONValue) -> Int64? {
    guard case .number(let text) = value,
        !text.contains("."), !text.contains("e"), !text.contains("E")
    else { return nil }
    return Int64(text)
}

private struct JSONReader {
    let bytes: [UInt8]
    var index = 0
    var finished: Bool { skipSpace(index) == bytes.count }

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    mutating func read() -> JSONValue? {
        skipSpace()
        guard let result = value(depth: 0) else { return nil }
        skipSpace()
        return result
    }

    private mutating func value(depth: Int) -> JSONValue? {
        guard depth <= 128, index < bytes.count else { return nil }
        switch bytes[index] {
        case 123: return object(depth: depth)
        case 91: return array(depth: depth)
        case 34:
            guard let text = readString() else { return nil }
            return .string(text)
        case 116: return literal("true", .bool(true))
        case 102: return literal("false", .bool(false))
        case 110: return literal("null", .null)
        case 45, 48...57: return number()
        default: return nil
        }
    }

    private mutating func object(depth: Int) -> JSONValue? {
        guard depth < 128 else { return nil }
        index += 1
        skipSpace()
        var fields: [String: JSONValue] = [:]
        if take(125) { return .object(fields) }
        while true {
            guard index < bytes.count, bytes[index] == 34,
                let key = readString(), fields[key] == nil
            else { return nil }
            skipSpace()
            guard take(58) else { return nil }
            skipSpace()
            guard let value = value(depth: depth + 1) else { return nil }
            fields[key] = value
            skipSpace()
            if take(125) { return .object(fields) }
            guard take(44) else { return nil }
            skipSpace()
        }
    }

    private mutating func array(depth: Int) -> JSONValue? {
        guard depth < 128 else { return nil }
        index += 1
        skipSpace()
        var values: [JSONValue] = []
        if take(93) { return .array(values) }
        while true {
            guard let value = value(depth: depth + 1) else { return nil }
            values.append(value)
            skipSpace()
            if take(93) { return .array(values) }
            guard take(44) else { return nil }
            skipSpace()
        }
    }

    private mutating func number() -> JSONValue? {
        let start = index
        if take(45), index >= bytes.count { return nil }
        if take(48) {
            if index < bytes.count, (48...57).contains(bytes[index]) { return nil }
        } else {
            guard index < bytes.count, (49...57).contains(bytes[index]) else { return nil }
            while index < bytes.count, (48...57).contains(bytes[index]) { index += 1 }
        }
        if take(46) {
            guard index < bytes.count, (48...57).contains(bytes[index]) else { return nil }
            while index < bytes.count, (48...57).contains(bytes[index]) { index += 1 }
        }
        if index < bytes.count, bytes[index] == 101 || bytes[index] == 69 {
            index += 1
            if index < bytes.count, bytes[index] == 43 || bytes[index] == 45 { index += 1 }
            guard index < bytes.count, (48...57).contains(bytes[index]) else { return nil }
            while index < bytes.count, (48...57).contains(bytes[index]) { index += 1 }
        }
        return .number(String(decoding: bytes[start..<index], as: UTF8.self))
    }

    private mutating func readString() -> String? {
        guard take(34) else { return nil }
        var scalars = String.UnicodeScalarView()
        var raw: [UInt8] = []
        func flush(_ raw: inout [UInt8], into scalars: inout String.UnicodeScalarView) -> Bool {
            guard let text = String(validating: raw, as: UTF8.self) else { return false }
            scalars.append(contentsOf: text.unicodeScalars)
            raw.removeAll(keepingCapacity: true)
            return true
        }
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            if byte == 34 {
                guard flush(&raw, into: &scalars) else { return nil }
                return String(scalars)
            }
            if byte < 0x20 { return nil }
            if byte != 92 {
                raw.append(byte)
                continue
            }
            guard flush(&raw, into: &scalars), index < bytes.count else { return nil }
            let escape = bytes[index]
            index += 1
            switch escape {
            case 34: scalars.append("\"")
            case 92: scalars.append("\\")
            case 47: scalars.append("/")
            case 98: scalars.append(contentsOf: "\u{8}".unicodeScalars)
            case 102: scalars.append(contentsOf: "\u{c}".unicodeScalars)
            case 110: scalars.append("\n")
            case 114: scalars.append("\r")
            case 116: scalars.append("\t")
            case 117:
                guard let first = hexQuad() else { return nil }
                var scalarValue = first
                if (0xD800...0xDBFF).contains(first) {
                    guard index + 1 < bytes.count, bytes[index] == 92, bytes[index + 1] == 117
                    else { return nil }
                    index += 2
                    guard let second = hexQuad(), (0xDC00...0xDFFF).contains(second) else {
                        return nil
                    }
                    scalarValue = 0x10000 + ((first - 0xD800) << 10) + second - 0xDC00
                } else if (0xDC00...0xDFFF).contains(first) {
                    return nil
                }
                guard let scalar = UnicodeScalar(scalarValue) else { return nil }
                scalars.append(scalar)
            default: return nil
            }
        }
        return nil
    }

    private mutating func hexQuad() -> UInt32? {
        guard index + 4 <= bytes.count else { return nil }
        var value: UInt32 = 0
        for _ in 0..<4 {
            let byte = bytes[index]
            index += 1
            let digit: UInt32
            switch byte {
            case 48...57: digit = UInt32(byte - 48)
            case 65...70: digit = UInt32(byte - 55)
            case 97...102: digit = UInt32(byte - 87)
            default: return nil
            }
            value = value * 16 + digit
        }
        return value
    }

    private mutating func literal(_ text: String, _ value: JSONValue) -> JSONValue? {
        let literal = Array(text.utf8)
        guard index + literal.count <= bytes.count,
            Array(bytes[index..<(index + literal.count)]) == literal
        else { return nil }
        index += literal.count
        return value
    }

    private mutating func take(_ byte: UInt8) -> Bool {
        guard index < bytes.count, bytes[index] == byte else { return false }
        index += 1
        return true
    }

    private mutating func skipSpace() {
        while index < bytes.count && [9, 10, 13, 32].contains(bytes[index]) { index += 1 }
    }
    private func skipSpace(_ start: Int) -> Int {
        var i = start
        while i < bytes.count && [9, 10, 13, 32].contains(bytes[i]) { i += 1 }
        return i
    }
}
