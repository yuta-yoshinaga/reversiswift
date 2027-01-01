import ReversiDomain
import Testing

@Test func defaultsAndIntervalCalculationMatchGo() throws {
    let setting = Setting()
    #expect(setting.playCPUInterval == 500)
    #expect(setting.playDrawInterval == 50)
    #expect(setting.endDrawInterval == 46)
    let slow = Setting(speed: .slow, size: 6, endInterval: -8)
    #expect(slow.playCPUInterval == 1000)
    #expect(slow.playDrawInterval == 100)
    #expect(slow.endDrawInterval == 166)
    #expect(slow.endInterval == -8)
}

@Test func validatesBoardSizeAndColorUTF8ByteLength() throws {
    #expect(throws: GameError.self) { try Setting(size: 5).validate() }
    #expect(throws: GameError.self) {
        try Setting(playerColor1: String(repeating: "x", count: 65)).validate()
    }
    #expect(throws: GameError.self) {
        try Setting(playerColor1: String(repeating: "é", count: 33)).validate()
    }
    try Setting(playerColor1: String(repeating: "é", count: 32)).validate()
}
