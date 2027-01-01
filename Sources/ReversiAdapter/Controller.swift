import ReversiDomain
import ReversiUseCase

/// HTTP response category selected by a form command.
public enum Status: Sendable, Equatable {
    /// The command was handled.
    case ok
    /// The command or its setting was invalid.
    case badRequest
    /// The session lost a game that the command needs.
    case conflict
}

/// The status category and JSON body returned for a form command.
public struct Reply: Sendable, Equatable {
    /// Response category.
    public let status: Status
    /// Compact JSON body.
    public let body: String

    /// Creates a response.
    public init(status: Status, body: String) {
        self.status = status
        self.body = body
    }
}

/// Executes a form command against a game without an HTTP framework.
/// - Parameters:
///   - form: Submitted form fields.
///   - game: The active game.
///   - lost: Whether the session lost its game.
/// - Returns: The command status and compact JSON body.
public func execute(form: [String: String], game: Game, lost: Bool) -> Reply {
    let presenter = WebPresenter()
    let command = form["func"] ?? ""
    if lost && ["reset", "redraw", "reversiPlay", "undo"].contains(command) {
        return Reply(status: .conflict, body: presenter.outputUnknown())
    }
    let interactor = Interactor(game: game, presenter: presenter)
    switch command {
    case "setSetting", "resume":
        guard let text = form["para"], let setting = SettingParser.parse(text) else {
            return Reply(status: .badRequest, body: interactor.unknown())
        }
        do {
            let body: String
            if command == "resume" {
                body = try interactor.resume(setting)
            } else {
                body = try interactor.setSetting(setting)
            }
            return Reply(status: .ok, body: body)
        } catch {
            return Reply(status: .badRequest, body: interactor.unknown())
        }
    case "reset": return Reply(status: .ok, body: interactor.reset())
    case "redraw": return Reply(status: .ok, body: interactor.redraw())
    case "reversiPlay":
        return Reply(status: .ok, body: interactor.play(y: atoi(form["y"]), x: atoi(form["x"])))
    case "undo": return Reply(status: .ok, body: interactor.undo())
    default: return Reply(status: .ok, body: interactor.unknown())
    }
}

func atoi(_ value: String?) -> Int {
    guard let value else { return 0 }
    let bytes = Array(value.utf8)
    guard !bytes.isEmpty else { return 0 }
    var index = 0
    var negative = false
    if bytes[0] == 43 || bytes[0] == 45 {
        negative = bytes[0] == 45
        index = 1
    }
    guard index < bytes.count else { return 0 }
    guard bytes[index...].allSatisfy({ (48...57).contains($0) }) else { return 0 }
    var result = 0
    for byte in bytes[index...] {
        let digit = Int(byte - 48)
        if result > (Int.max - digit) / 10 { return negative ? Int.min : Int.max }
        result = result * 10 + digit
    }
    if negative {
        if result == Int.max { return Int.min }
        return -result
    }
    return result
}
