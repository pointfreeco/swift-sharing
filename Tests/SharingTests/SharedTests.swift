import Dependencies
import DependenciesTestSupport
import Foundation
import PerceptionCore
import Sharing
import Testing

#if CustomDump
  import CustomDump
#endif
#if IdentifiedCollections
  import IdentifiedCollections
#endif

@Suite struct SharedTests {
  @Test func projectedValue() {
    @Shared(.inMemory("count")) var count = 0
    let shared = $count

    $count = Shared(wrappedValue: 42, .inMemory("anotherCount"))
    #expect(shared.wrappedValue == 42)
  }

  @Suite struct Persistence {
    @Test func nesting() {
      struct C: Equatable {}
      struct B {
        @Shared(.inMemory("c")) var c = C()
      }
      struct A {
        @Shared(.inMemory("b")) var b = B()
      }

      let a = A()
      #expect(a.b.c == C())
    }

    @Test func lockingOrderWithDependencies() async {
      struct D: TestDependencyKey {
        @Shared(.inMemory("count")) var count = 0
        init() {
          Thread.sleep(forTimeInterval: 0.5)
          $count.withLock { $0 += 1 }
        }
        static var testValue: D { D() }
      }
      let a = Task {
        do {
          try await Task.sleep(nanoseconds: 250_000_000)
          @Dependency(D.self) var d
          #expect(d.count == 1)
        } catch {}
      }
      let b = Task {
        @Shared(.inMemory("count")) var count: Int = {
          Thread.sleep(forTimeInterval: 0.5)
          return 2
        }()
        #expect(count == 1)
      }
      let c = Task {
        do {
          try await Task.sleep(nanoseconds: 5_000_000_000)
          Issue.record("Deadlock detected")
          exit(1)
        } catch {}
      }
      await withTaskGroup(of: Void.self) { taskGroup in
        taskGroup.addTask {
          _ = await (a.value, b.value)
          c.cancel()
        }
        taskGroup.addTask { await c.value }
      }
    }

    @Test(.dependencies) func lockingOrderWithDependenciesWhileMutating() async {
      struct D: TestDependencyKey {
        static let isMutating = DispatchSemaphore(value: 0)
        static let isResolving = DispatchSemaphore(value: 0)
        @SharedReader(.inMemory("count")) var count = 0
        static var testValue: D {
          isResolving.signal()
          return D()
        }
      }
      let group = DispatchGroup()
      withEscapedDependencies { dependencies in
        DispatchQueue.global().async(group: group) {
          dependencies.yield {
            @Shared(.inMemory("count")) var count = 0
            $count.withLock {
              $0 += 1
              D.isMutating.signal()
              D.isResolving.wait()
            }
          }
        }
        DispatchQueue.global().async(group: group) {
          dependencies.yield {
            D.isMutating.wait()
            @Dependency(D.self) var d
            _ = d
          }
        }
      }
      let result = await withUnsafeContinuation { continuation in
        DispatchQueue.global().async {
          continuation.resume(returning: group.wait(timeout: .now() + 5))
        }
      }
      #expect(result == .success, "Deadlock detected")
    }
  }

  @Suite struct BoxReference {
    @Test func mutation() {
      @Shared(value: 0) var count
      $count.withLock { $0 += 1 }
      #expect(count == 1)

      @Shared var copy: Int
      _copy = $count
      $copy.withLock { $0 += 1 }
      #expect(count == 2)
      #expect(copy == 2)
    }

    @Test(.dependencies) func lockingOrderWithDependenciesWhileMutating() async {
      struct D: TestDependencyKey {
        static let shared = Shared(value: 0)
        static let isMutating = DispatchSemaphore(value: 0)
        static let isResolving = DispatchSemaphore(value: 0)
        var count: Int
        static var testValue: D {
          isResolving.signal()
          return D(count: shared.wrappedValue)
        }
      }
      let group = DispatchGroup()
      withEscapedDependencies { dependencies in
        DispatchQueue.global().async(group: group) {
          dependencies.yield {
            D.shared.withLock {
              $0 += 1
              D.isMutating.signal()
              D.isResolving.wait()
            }
          }
        }
        DispatchQueue.global().async(group: group) {
          dependencies.yield {
            D.isMutating.wait()
            @Dependency(D.self) var d
            _ = d
          }
        }
      }
      let result = await withUnsafeContinuation { continuation in
        DispatchQueue.global().async {
          continuation.resume(returning: group.wait(timeout: .now() + 5))
        }
      }
      #expect(result == .success, "Deadlock detected")
    }
  }

  @Suite struct Transformations {
    @Test func appendWritableKeyPath() {
      struct User {
        var name = ""
      }

      @Shared(value: User(name: "Blob")) var user
      @Shared var name: String
      _name = $user.name

      $name.withLock { $0 += ", Jr." }
      #expect(user.name == "Blob, Jr.")

      $user.name.withLock { $0 += " III" }
      #expect(name == "Blob, Jr. III")
    }

    @Test func appendKeyPath() {
      struct User {
        let id: Int
      }

      @Shared(value: User(id: 1)) var user
      @SharedReader var id: Int
      _id = $user.id

      #expect(id == 1)

      $user.withLock { $0 = User(id: 42) }

      #expect(id == 42)

      $user = Shared(value: User(id: 1729))

      #expect(id == 42)
    }

    @Test func mapReader() {
      @Shared(value: 0) var count
      @SharedReader var isZero: Bool
      _isZero = $count.read { $0 == 0 }

      #expect(isZero)

      $count.withLock { $0 += 1 }

      #expect(!isZero)

      $count = Shared(value: 0)

      #expect(!isZero)
    }

    @Test func optional() throws {
      @Shared(value: nil) var wrappedCount: Int?
      #expect(Shared($wrappedCount) == nil)

      $wrappedCount.withLock { $0 = 0 }
      @Shared var count: Int
      _count = try #require(Shared($wrappedCount))

      #expect(count == 0)

      $count.withLock { $0 += 1 }
      #expect(wrappedCount == 1)

      $wrappedCount.withLock { $0? += 1 }
      #expect(count == 2)

      $wrappedCount.withLock { $0? += 1 }
      $wrappedCount.withLock { $0 = nil }

      #expect(count == 2)

      $wrappedCount.withLock { $0 = 4 }
      #expect(count == 4)
    }

    #if IdentifiedCollections
      @Test func collection() {
        @Shared(value: IdentifiedArray(uniqueElements: [1, 2, 3], id: \.self)) var counts

        let sharedCounts = Array($counts)
        @Shared var first: Int
        _first = sharedCounts[0]
        @Shared var second: Int
        _second = sharedCounts[1]
        @Shared var third: Int
        _third = sharedCounts[2]

        #expect(first == 1)
        #expect(second == 2)
        #expect(third == 3)

        $counts.withLock { _ = $0.removeLast() }

        #expect(counts == IdentifiedArray(uniqueElements: [1, 2], id: \.self))
        #expect(third == 3)

        $third.withLock { $0 += 1 }

        #expect(third == 4)
        #expect(counts == IdentifiedArray(uniqueElements: [1, 2], id: \.self))
      }
    #endif

    @Test func task() async {
      @Shared(value: 0) var count

      await Task { [$count] in
        $count.withLock { $0 = 1 }
      }
      .value

      #expect(count == 1)
    }

    @Test func reader() {
      @Shared(value: 0) var count

      @SharedReader var readOnlyCount: Int
      _readOnlyCount = SharedReader($count)

      $count.withLock { $0 = 1 }

      #expect(readOnlyCount == 1)
    }
  }

  @Suite struct StringRepresentations {
    @Test func valueDescription() {
      @Shared(value: 0) var count

      #expect($count.description == "Shared<Int>(value: 0)")

      #expect(SharedReader($count).description == "SharedReader<Int>(value: 0)")
    }

    @Test func appStorageDescription() {
      @Shared(.appStorage("count")) var count = 0

      #expect($count.description == #"Shared<Int>(.appStorage("count"))"#)

      #expect(SharedReader($count).description == #"SharedReader<Int>(.appStorage("count"))"#)
    }

    @Test func defaultDescription() {
      do {
        @Shared(AppStorageKey.Default[.appStorage("count"), default: 0]) var count

        #expect(
          $count.description == """
            Shared<Int>(.appStorage("count"))
            """
        )

        #expect(
          SharedReader($count).description == """
            SharedReader<Int>(.appStorage("count"))
            """
        )
      }
      do {
        @Shared(AppStorageKey.Default[.appStorage("count"), default: 0]) var count = 0

        #expect(
          $count.description == """
            Shared<Int>(.appStorage("count"))
            """
        )

        #expect(
          SharedReader($count).description == """
            SharedReader<Int>(.appStorage("count"))
            """
        )
      }
    }

    @Test func fileStorageDescription() {
      @Shared(.fileStorage(URL(fileURLWithPath: "/"))) var count = 0

      #expect($count.description == #"Shared<Int>(.fileStorage(file:///))"#)
    }

    @Test func inMemory() {
      @Shared(.inMemory("count")) var count = 0

      #expect($count.description == #"Shared<Int>(.inMemory("count"))"#)
    }

    #if CustomDump
      @Test func customDump() {
        @Shared(value: 0) var count

        #expect(String(customDumping: $count) == "#1 0")
        #expect(
          String(customDumping: [$count, $count]) == """
            [
              [0]: #1 0,
              [1]: #1 Int(↩︎)
            ]
            """
        )

        @Shared(value: 0) var anotherCount
        #expect(
          String(customDumping: [$count, $anotherCount, $count, $anotherCount]) == """
            [
              [0]: #1 0,
              [1]: #2 0,
              [2]: #1 Int(↩︎),
              [3]: #2 Int(↩︎)
            ]
            """
        )
      }

      @Test func customDumpWithProjection() {
        struct Stats {
          var count = 0
        }
        struct State {
          @Shared var count: Int
          @Shared var stats: Stats
        }
        @Shared(value: Stats()) var stats
        #expect(
          String(customDumping: State(count: $stats.count, stats: $stats)) == """
            SharedTests.StringRepresentations.State(
              _count: #1 0,
              _stats: #1 SharedTests.StringRepresentations.Stats(↩︎)
            )
            """,
          """
          This test shows that the custom dump behavior identifying by root object identifier is not \
          ideal: it causes a larger dump to be truncated if a smaller slice of it was dumped earlier.
          """
        )
      }
    #endif
  }
}
