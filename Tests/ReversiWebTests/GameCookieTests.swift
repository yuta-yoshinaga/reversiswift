import ReversiDomain
@testable import ReversiWeb
import Testing

private struct FirstPicker: Picker {
    func pick(_ count: Int) -> Int { 0 }
}

@Test func gameCookieRoundTripsAndRejectsBadState() throws {
    let game = Game(picker: FirstPicker())
    try game.start(Setting(mode: .twoPlayers, size: 8))
    game.play(y: 2, x: 4)
    _ = game.takeEvents()
    let saved = GameCookie.encode(game)
    let restored = try GameCookie.decode(saved, picker: FirstPicker())
    #expect(GameCookie.encode(restored) == saved)
    for invalid in ["1.0.1.1.1.1.1.8.0.", "2.0.1.1.1.1.1.8.0.2z", "2.0.1.1.1.1.1.8.2."] {
        #expect(throws: (any Error).self) { try GameCookie.decode(invalid, picker: FirstPicker()) }
    }
}

@Test func gameCookieRejectsMalformedAndOverflowingInput() {
    for invalid in ["", "2..1.1.1.1.8.0.", "2.+2147483648.1.1.1.1.8.0.",
                    "2.-2147483649.1.1.1.1.8.0.", "2.0.1.1.1.1.8.0.",
                    "2.0.1.1.1.1.1.8.0.é", String(repeating: "x", count: 865)] {
        #expect(throws: (any Error).self) { try GameCookie.decode(invalid, picker: FirstPicker()) }
    }
    let acceptedPlus = "2.+1.+1.+1.+1.+1.+1.+8.+0."
    #expect((try? GameCookie.decode(acceptedPlus, picker: FirstPicker())) != nil)
}
