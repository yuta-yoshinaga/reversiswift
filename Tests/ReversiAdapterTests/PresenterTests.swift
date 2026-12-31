import ReversiAdapter
import ReversiDomain
import Testing

@Test func presenterPreservesFieldOrderDefaultsAndEscaping() {
    let presenter = WebPresenter()
    let body = presenter.output([
        .viewMsgDlg(title: "t\"\\\n\u{1}", text: "日本語 / <"),
        .drawSingle(point: Point(y: 1, x: 2), stone: .white, mark: .best, count: 3),
        .lastMove(nil),
        .gameResult(winner: nil, player: nil, level: nil),
        .gameResult(winner: .black, player: .white, level: .strong),
    ])
    let expected = [
        #"{"Auth":"[SUCCESS]","Callbacks":{"Funcs":[{"Function":"ViewMsgDlg","Param1":"t\"\\\n\u0001","Param2":"日本語 / <","Param3":"","Param4":"","Param5":""},"#,
        #"{"Function":"DrawSingle","Param1":"1","Param2":"2","Param3":"2","Param4":"2","Param5":"3"},{"Function":"LastMove","Param1":"-1","Param2":"-1","Param3":"","Param4":"","Param5":""},"#,
        #"{"Function":"GameResult","Param1":"0","Param2":"0","Param3":"0","Param4":"","Param5":""},{"Function":"GameResult","Param1":"1","Param2":"2","Param3":"2","Param4":"","Param5":""}]}}"#,
    ].joined()
    #expect(body == expected)
    #expect(presenter.outputUnknown() == "{\"Auth\":\"\",\"Callbacks\":{\"Funcs\":[]}}")
}
