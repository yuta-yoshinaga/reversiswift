import ReversiDomain
import ReversiUseCase

/// Serializes domain events in the page's compact JSON format.
public struct WebPresenter: Presenter, Sendable {
    /// Creates a web presenter.
    public init() {}

    /// Formats events as a byte-stable JSON response.
    public func output(_ events: [Event]) -> String {
        let functions = events.map(formatEvent).joined(separator: ",")
        return "{\"Auth\":\"[SUCCESS]\",\"Callbacks\":{\"Funcs\":[\(functions)]}}"
    }

    /// Formats an unknown command.
    public func outputUnknown() -> String { "{\"Auth\":\"\",\"Callbacks\":{\"Funcs\":[]}}" }
}

private func escaped(_ value: String) -> String {
    var result = "\""
    for scalar in value.unicodeScalars {
        switch scalar.value {
        case 0x22: result += "\\\""
        case 0x5c: result += "\\\\"
        case 0x08: result += "\\b"
        case 0x0c: result += "\\f"
        case 0x0a: result += "\\n"
        case 0x0d: result += "\\r"
        case 0x09: result += "\\t"
        case 0..<0x20:
            let digits = Array("0123456789abcdef")
            let value = Int(scalar.value)
            result += "\\u00\(digits[(value >> 4) & 15])\(digits[value & 15])"
        default: result.unicodeScalars.append(scalar)
        }
    }
    result += "\""
    return result
}

private func formatEvent(_ event: Event) -> String {
    var values = [String](repeating: "", count: 6)
    switch event {
    case .drawSingle(let point, let stone, let mark, let count):
        values[0] = "DrawSingle"
        values[1] = String(point.y)
        values[2] = String(point.x)
        values[3] = String(stone?.rawValue ?? 0)
        let markValue = mark == .none ? 0 : (mark == .legal ? 1 : 2)
        values[4] = String(markValue)
        values[5] = String(mark == .none ? 0 : count)
    case .curColMsg(let text):
        values[0] = "CurColMsg"
        values[1] = text
    case .curStsMsg(let text):
        values[0] = "CurStsMsg"
        values[1] = text
    case .viewMsgDlg(let title, let text):
        values[0] = "ViewMsgDlg"
        values[1] = title
        values[2] = text
    case .wait(let ms):
        values[0] = "Wait"
        values[1] = String(ms)
    case .lastMove(let point):
        values[0] = "LastMove"
        values[1] = String(point?.y ?? -1)
        values[2] = String(point?.x ?? -1)
    case .gameResult(let winner, let player, let level):
        values[0] = "GameResult"
        values[1] = String(winner?.rawValue ?? 0)
        values[2] = String(player?.rawValue ?? 0)
        values[3] = String(level?.rawValue ?? 0)
    case .moves(let moves, let canUndo):
        values[0] = "Moves"
        values[1] = moves
        values[2] = canUndo ? "1" : ""
    }
    let keys = ["Function", "Param1", "Param2", "Param3", "Param4", "Param5"]
    let fields = zip(keys, values)
        .map { "\(escaped($0.0)):\(escaped($0.1))" }
        .joined(separator: ",")
    return "{\(fields)}"
}
