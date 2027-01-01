import ReversiDomain
import Testing

@testable import ReversiAdapter

private struct ControllerPicker: Picker { func pick(_ count: Int) -> Int { 0 } }

@Test func controllerHandlesUnknownLostAndAtoiInputs() throws {
    #expect(atoi("99999999999999999999x") == 0)
    #expect(atoi("9223372036854775808") == Int.max)
    #expect(atoi("-9223372036854775809") == Int.min)
    let game = Game(picker: ControllerPicker())
    let unknown = execute(form: [:], game: game, lost: false)
    #expect(unknown.status == .ok)
    #expect(unknown.body == "{\"Auth\":\"\",\"Callbacks\":{\"Funcs\":[]}}")
    for command in ["reset", "redraw", "undo", "reversiPlay"] {
        #expect(execute(form: ["func": command], game: game, lost: true).status == .conflict)
    }
    for input in ["bad", "9223372036854775808", "-9223372036854775809", "+12"] {
        let reply = execute(
            form: ["func": "reversiPlay", "y": input, "x": "4"], game: game, lost: false)
        #expect(reply.status == .ok)
        #expect(game.moves.isEmpty)
    }
    #expect(
        execute(form: ["func": "reversiPlay", "y": "+2", "x": "4"], game: game, lost: false).status
            == .ok)
    #expect(game.moves.count == 2)
    #expect(game.moves.first == Move(color: .black, point: Point(y: 2, x: 4)))
}

@Test func controllerRejectsBadSettingsWithoutChangingGame() {
    let game = Game(picker: ControllerPicker())
    for text in [
        "{", "", "{\"MasuCnt\":\"8\"}", "{\"MasuCnt\":0}", "{\"MasuCnt\":21}", "{\"Player\":0}",
        "{\"Player\":3}", "{\"Mode\":2}",
    ] {
        let response = execute(form: ["func": "setSetting", "para": text], game: game, lost: false)
        #expect(response.status == .badRequest)
        #expect(game.setting.size == 8)
    }
    #expect(
        execute(form: ["func": "setSetting", "para": "null"], game: game, lost: false).status == .ok
    )
    #expect(
        execute(
            form: ["func": "resume", "para": "{\"Mode\":1,\"MasuCnt\":6}"], game: game, lost: false
        ).status == .ok)
    #expect(game.setting.size == 6)
}
