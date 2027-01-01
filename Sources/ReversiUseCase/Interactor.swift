import ReversiDomain

/// Formats domain events and unknown commands for an output boundary.
public protocol Presenter: Sendable {
    /// Formats events from a successful operation.
    func output(_ events: [Event]) -> String
    /// Formats an unknown command.
    func outputUnknown() -> String
}

/// Applies game commands and sends their events to a presenter.
public struct Interactor {
    private let game: Game
    private let presenter: any Presenter

    /// Creates an interactor for one game and presenter.
    public init(game: Game, presenter: any Presenter) {
        self.game = game
        self.presenter = presenter
    }

    /// Starts a game with validated settings.
    public func setSetting(_ setting: Setting) throws -> String {
        try game.start(setting)
        return outputEvents()
    }

    /// Continues a compatible game or starts a new one.
    public func resume(_ setting: Setting) throws -> String {
        try setting.validate()
        if !game.continueWith(setting) { try game.start(setting) }
        return outputEvents()
    }

    /// Resets the current game.
    public func reset() -> String {
        game.reset()
        return outputEvents()
    }
    /// Redraws the current game.
    public func redraw() -> String {
        game.redraw()
        return outputEvents()
    }
    /// Plays a move at the supplied row and column.
    public func play(y: Int, x: Int) -> String {
        game.play(y: y, x: x)
        return outputEvents()
    }
    /// Takes back the last move.
    public func undo() -> String {
        game.undo()
        return outputEvents()
    }
    /// Formats an unknown command.
    public func unknown() -> String { presenter.outputUnknown() }

    private func outputEvents() -> String { presenter.output(game.takeEvents()) }
}
