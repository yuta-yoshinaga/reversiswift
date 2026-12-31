import ReversiDomain
import Testing

@Test func pageNumbersAndOpponentsMatchProtocol() {
    #expect(Color.fromPageNumber(1) == .black)
    #expect(Color.fromPageNumber(2) == .white)
    #expect(Color.fromPageNumber(0) == nil)
    #expect(Color.black.opponent == .white)
    #expect(Color.white.rawValue == 2)
}
