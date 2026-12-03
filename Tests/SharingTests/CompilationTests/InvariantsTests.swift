#if canImport(CompilationTesting)
  import CompilationTesting
  import Testing

  extension BaseSuite {
    @Suite struct InvariantsTests {
      @Test func `SharedReader is not mutable`() async {
        await assertCompilation {
          """
          func test() {
            @SharedReader(.inMemory("count")) var count = 0
            count = 1
            count += 1
          }
          """
        } diagnostics: {
          """
          import Sharing

          func test() {
            @SharedReader(.inMemory("count")) var count = 0
            count = 1
            ˄
            ╰─ error: cannot assign to value: 'count' is a get-only property
            count += 1
                  ˄
                  ╰─ error: left side of mutating operator isn't mutable: 'count' is a get-only property
          }
          """
        }
      }
    }
  }
#endif
