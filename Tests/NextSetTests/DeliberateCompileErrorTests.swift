import Testing

// TEMPORARY: proves that CI reports a compiler error with file and line. Removed in the next commit.
@Test func deliberateCompileError() {
    let number: Int = "not a number"
    #expect(number == 1)
}
