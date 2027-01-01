import ReversiAdapter
import ReversiDomain
import Testing

@Test func settingParserUsesDefaultsAndRustSerdeFieldRules() {
    let defaults = SettingParser.parse("{}")
    #expect(defaults == Setting())
    let parsed = SettingParser.parse(
        "{\"GameSpd\":2,\"MasuCnt\":6,\"PlayCpuInterVal\":4,\"EndInterVal\":-8}")
    #expect(parsed?.playCPUInterval == 1000)
    #expect(parsed?.playDrawInterval == 100)
    #expect(parsed?.endDrawInterval == 166)
    #expect(parsed?.endInterval == -8)
    #expect(SettingParser.parse("{\"MasuCnt\":5}")?.size == 5)
    #expect(SettingParser.parse("{\"Mode\":\"0\"}") == nil)
    #expect(SettingParser.parse("{\"Assist\":2}") == nil)
    #expect(
        SettingParser.parse("{\"PlayerColor1\":\"\(String(repeating: "x", count: 65))\"}")?
            .playerColor1.count == 65)
}

@Test func settingParserRejectsAmbiguousOrMalformedJSON() {
    for json in [
        "{\"MasuCnt\":true}", "{\"MasuCnt\":1.0}", "{\"EndAnim\":true}",
        "{\"Mode\":null}", "{\"Mode\":0,\"Mode\":1}", "{} trailing", "{\"Mode\":0}x",
        "{\"Unknown\":01}", "{\"Unknown\":NaN}", "{\"Unknown\":\"\\uD800\"}",
        "{\"Unknown\":\"\\uDC00\"}", "{\"Unknown\":\"\\uD83D\\uDE00\"}",
    ] {
        let expectedValid = json.contains("\\uD83D\\uDE00")
        #expect((SettingParser.parse(json) != nil) == expectedValid)
    }
    #expect(SettingParser.parse("null") == Setting())
    #expect(
        SettingParser.parse(" { \"Mode\": 1, \"Unknown\": [true, null, {\"x\": 2}] } ")?.mode
            == .twoPlayers)
}
