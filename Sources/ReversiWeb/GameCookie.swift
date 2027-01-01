import ReversiDomain

enum GameCookie {
    static func encode(_ game: Game) -> String {
        let setting = game.setting
        let moves = game.moves.map { "\(base36($0.point.y))\(base36($0.point.x))" }.joined()
        return "2.\(setting.mode.rawValue).\(setting.level.rawValue).\(setting.player.rawValue)."
            + "\(setting.assist.rawValue).\(setting.speed.rawValue).\(setting.endAnim ? 1 : 0)."
            + "\(setting.size).\(game.undone ? 1 : 0).\(moves)"
    }

    static func decode(_ value: String, picker: any Picker) throws -> sending Game {
        guard value.utf8.count <= 864, value.utf8.allSatisfy({ $0 < 128 }) else {
            throw GameError(message: "saved game is too long or not ASCII")
        }
        let fields = value.split(separator: ".", omittingEmptySubsequences: false)
        guard fields.count == 10, fields[0] == "2" else {
            throw GameError(message: "unknown saved game format")
        }
        func number(_ index: Int) throws -> Int {
            guard let result = Int32(fields[index]), let value = Int(exactly: result) else {
                throw GameError(message: "invalid saved setting")
            }
            return value
        }
        guard let mode = Mode(rawValue: try number(1)),
              let level = Level(rawValue: try number(2)),
              let playerNumber = UInt8(exactly: try number(3)),
              let player = Color(rawValue: Int(playerNumber)),
              let assist = Assist(rawValue: try number(4)),
              let speed = Speed(rawValue: try number(5)) else {
            throw GameError(message: "invalid saved setting")
        }
        let animation = try flag(number(6))
        let size = try number(7)
        let undone = try flag(number(8))
        let setting = Setting(mode: mode, level: level, player: player, assist: assist,
                              speed: speed, endAnim: animation, size: size)
        try setting.validate()
        let state = fields[9]
        guard state.utf8.count.isMultiple(of: 2),
              state.utf8.allSatisfy({ (48...57).contains($0) || (97...122).contains($0) }) else {
            throw GameError(message: "invalid move list")
        }
        let bytes = Array(state.utf8)
        var points: [Point] = []
        for index in stride(from: 0, to: bytes.count, by: 2) {
            let square = digit(bytes[index]) * 36 + digit(bytes[index + 1])
            points.append(Point(y: square / 36, x: square % 36))
        }
        return try Game.replay(setting: setting, points: points, undone: undone, picker: picker)
    }

    private static func flag(_ value: Int) throws -> Bool {
        guard value == 0 || value == 1 else { throw GameError(message: "invalid flag") }
        return value == 1
    }

    private static func digit(_ byte: UInt8) -> Int {
        byte <= 57 ? Int(byte - 48) : Int(byte - 87)
    }

    private static func base36(_ value: Int) -> Character {
        let alphabet = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        guard (0..<alphabet.count).contains(value) else { return "?" }
        return alphabet[value]
    }
}
