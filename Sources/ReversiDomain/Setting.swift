/// Game mode.
public enum Mode: Int, Sendable, Equatable {
    /// Human versus CPU.
    case cpu = 0
    /// Two human players.
    case twoPlayers = 1
}

/// CPU strength.
public enum Level: Int, Sendable, Equatable {
    /// Weak CPU.
    case weak = 0
    /// Normal CPU.
    case normal = 1
    /// Strong CPU.
    case strong = 2
    /// Fairly strong CPU.
    case fairlyStrong = 3
}

/// Move hint visibility.
public enum Assist: Int, Sendable, Equatable {
    /// Hints are off.
    case off = 0
    /// Hints are on.
    case on = 1
}

/// Animation speed.
public enum Speed: Int, Sendable, Equatable {
    /// Fast animation.
    case fast = 0
    /// Normal animation.
    case normal = 1
    /// Slow animation.
    case slow = 2
}

/// Validated game settings with page-compatible defaults.
public struct Setting: Sendable, Equatable {
    /// Game mode.
    public var mode: Mode
    /// CPU level.
    public var level: Level
    /// Human color in CPU mode.
    public var player: Color
    /// Move hint visibility.
    public var assist: Assist
    /// Animation speed.
    public var speed: Speed
    /// Whether the final animation is enabled.
    public var endAnim: Bool
    /// Board size menu position.
    public var masuCntMenu: Int
    /// Number of squares on each side.
    public var size: Int
    /// Delay before final animation, in milliseconds.
    public var endInterval: Int64
    /// Black stone page color.
    public var playerColor1: String
    /// White stone page color.
    public var playerColor2: String
    /// Board background page color.
    public var backgroundColor: String
    /// Board border page color.
    public var borderColor: String

    /// Creates settings with page-compatible defaults.
    public init(
        mode: Mode = .cpu, level: Level = .normal, player: Color = .black,
        assist: Assist = .on, speed: Speed = .normal, endAnim: Bool = true,
        masuCntMenu: Int = 1, size: Int = 8, endInterval: Int64 = 500,
        playerColor1: String = "#000000", playerColor2: String = "#FFFFFF",
        backgroundColor: String = "#00FF00", borderColor: String = "#000000"
    ) {
        self.mode = mode
        self.level = level
        self.player = player
        self.assist = assist
        self.speed = speed
        self.endAnim = endAnim
        self.masuCntMenu = masuCntMenu
        self.size = size
        self.endInterval = endInterval
        self.playerColor1 = playerColor1
        self.playerColor2 = playerColor2
        self.backgroundColor = backgroundColor
        self.borderColor = borderColor
    }

    /// Checks supported board size and page color byte lengths.
    public func validate() throws {
        guard (6...20).contains(size) else {
            throw GameError(message: "MasuCnt \(size) is outside the allowed range 6-20")
        }
        for (name, color) in [
            ("PlayerColor1", playerColor1), ("PlayerColor2", playerColor2),
            ("BackGroundColor", backgroundColor), ("BorderColor", borderColor),
        ] where color.utf8.count > 64 {
            throw GameError(message: "\(name) length \(color.utf8.count) exceeds maximum 64 bytes")
        }
    }

    /// Returns the CPU delay selected by speed, in milliseconds.
    public var playCPUInterval: Int64 {
        switch speed {
        case .fast: return 0
        case .normal: return 500
        case .slow: return 1000
        }
    }

    /// Returns the changed square drawing delay selected by speed.
    public var playDrawInterval: Int64 {
        switch speed {
        case .fast: return 0
        case .normal: return 50
        case .slow: return 100
        }
    }

    /// Returns the final animation step delay for this board size.
    public var endDrawInterval: Int64 {
        let total: Int64
        switch speed {
        case .fast: total = 1000
        case .normal: total = 3000
        case .slow: total = 6000
        }
        guard (6...20).contains(size) else { return 0 }
        return total / Int64(size * size)
    }
}
