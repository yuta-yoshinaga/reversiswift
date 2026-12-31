/// A stone color; an empty square is represented by an absent color.
public enum Color: Int, Sendable, Equatable {
    /// First player color.
    case black = 1
    /// Second player color.
    case white = 2

    /// Returns the opposing stone color.
    public var opponent: Self { self == .black ? .white : .black }

    /// Converts the page protocol number to a stone color.
    public static func fromPageNumber(_ number: Int) -> Self? { Self(rawValue: number) }
}

/// A domain error with a user-facing message.
public struct GameError: Error, Sendable, Equatable {
    /// The error description.
    public let message: String

    /// Creates a domain error.
    public init(message: String) { self.message = message }
}
