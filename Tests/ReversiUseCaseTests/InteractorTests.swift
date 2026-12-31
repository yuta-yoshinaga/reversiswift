import ReversiDomain
import ReversiUseCase
import Testing

private struct StubPresenter: Presenter {
    func output(_ events: [Event]) -> String { "ok:\(events.count)" }
    func outputUnknown() -> String { "unknown" }
}

private struct FirstPicker: Picker { func pick(_ count: Int) -> Int { 0 } }

@Test func interactorRunsCommandsAndCollectsEvents() throws {
    let game = Game(picker: FirstPicker())
    let interactor = Interactor(game: game, presenter: StubPresenter())
    #expect(try interactor.setSetting(Setting(mode: .twoPlayers)).hasPrefix("ok:"))
    #expect(try interactor.resume(Setting(mode: .twoPlayers)).hasPrefix("ok:"))
    #expect(interactor.reset().hasPrefix("ok:"))
    #expect(interactor.redraw().hasPrefix("ok:"))
    #expect(interactor.play(y: 2, x: 4).hasPrefix("ok:"))
    #expect(interactor.undo().hasPrefix("ok:"))
    #expect(interactor.unknown() == "unknown")
}

@Test func interactorRejectsInvalidSettings() {
    let game = Game(picker: FirstPicker())
    let interactor = Interactor(game: game, presenter: StubPresenter())
    #expect(throws: GameError.self) { try interactor.setSetting(Setting(size: 5)) }
    #expect(throws: GameError.self) { try interactor.resume(Setting(size: 21)) }
}
