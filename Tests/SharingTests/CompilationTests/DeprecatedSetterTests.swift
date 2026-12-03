#if canImport(CompilationTesting)
  import CompilationTesting
  import Testing

  extension BaseSuite {
    @Suite struct DeprecatedSetterTests {
      @Test func `Mutating a local shared value`() async {
        await assertCompilation {
          """
          func test() {
            @Shared(.inMemory("count")) var count = 0
            count = 1
            count += 1
          }
          """
        } diagnostics: {
          """
          import Sharing

          func test() {
            @Shared(.inMemory("count")) var count = 0
            count = 1
            ˄
            ╰─ warning: setter for 'count' is deprecated: Use '$shared.withLock' to modify a shared value with exclusive access; when constructing a SwiftUI binding, use 'Binding($shared)' [#DeprecatedDeclaration]
            count += 1
            ˄
            ╰─ warning: setter for 'count' is deprecated: Use '$shared.withLock' to modify a shared value with exclusive access; when constructing a SwiftUI binding, use 'Binding($shared)' [#DeprecatedDeclaration]
          }
          """
        }
      }

      @Test func `Mutating a shared property`() async {
        await assertCompilation {
          """
          struct Settings {
            @Shared(.inMemory("isEnabled")) var isEnabled = false
            @Shared(.inMemory("tags")) var tags: [String] = []
          }
          func test(settings: Settings) {
            settings.isEnabled.toggle()
            settings.tags.append("swift")
          }
          """
        } diagnostics: {
          """
          import Sharing

          struct Settings {
            @Shared(.inMemory("isEnabled")) var isEnabled = false
            @Shared(.inMemory("tags")) var tags: [String] = []
          }
          func test(settings: Settings) {
            settings.isEnabled.toggle()
            ˄
            ╰─ warning: setter for 'isEnabled' is deprecated: Use '$shared.withLock' to modify a shared value with exclusive access; when constructing a SwiftUI binding, use 'Binding($shared)' [#DeprecatedDeclaration]
            settings.tags.append("swift")
            ˄
            ╰─ warning: setter for 'tags' is deprecated: Use '$shared.withLock' to modify a shared value with exclusive access; when constructing a SwiftUI binding, use 'Binding($shared)' [#DeprecatedDeclaration]
          }
          """
        }
      }

      @Test func `Mutating through the wrapped value`() async {
        await assertCompilation {
          """
          func test(count: Shared<Int>) {
            count.wrappedValue += 1
          }
          """
        } diagnostics: {
          """
          import Sharing

          func test(count: Shared<Int>) {
            count.wrappedValue += 1
            ˄
            ╰─ warning: setter for 'wrappedValue' is deprecated: Use '$shared.withLock' to modify a shared value with exclusive access; when constructing a SwiftUI binding, use 'Binding($shared)' [#DeprecatedDeclaration]
          }
          """
        }
      }

      #if canImport(SwiftUI)
        @Test func `Deriving a binding`() async {
          await assertCompilation {
            """
            import SwiftUI
            struct Settings {
              @Shared(.inMemory("isEnabled")) var isEnabled = false
            }
            @MainActor func test(@Binding settings: Settings) {
              _ = $settings.isEnabled
              _ = Binding(settings.$isEnabled)
            }
            """
          } diagnostics: {
            """
            import Sharing

            import SwiftUI
            struct Settings {
              @Shared(.inMemory("isEnabled")) var isEnabled = false
            }
            @MainActor func test(@Binding settings: Settings) {
              _ = $settings.isEnabled
                            ˄
                            ╰─ warning: setter for 'isEnabled' is deprecated: Use '$shared.withLock' to modify a shared value with exclusive access; when constructing a SwiftUI binding, use 'Binding($shared)' [#DeprecatedDeclaration]
              _ = Binding(settings.$isEnabled)
            }
            """
          }
        }
      #endif
    }
  }
#endif
