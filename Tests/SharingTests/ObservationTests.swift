import PerceptionCore
import Sharing
import Testing

#if !os(WASI)
  import Dispatch
#endif

@MainActor
@Suite struct ObservationTests {
  @available(*, deprecated)
  @Test func nonPersistedShared() async {
    @Shared(value: 0) var count: Int
    await confirmation { confirm in
      withPerceptionTracking {
        _ = count
      } onChange: {
        confirm()
      }

      $count.withLock { $0 += 1 }
    }
  }

  @available(*, deprecated)
  @Test func persistedShared() async {
    @Shared(.inMemory("count")) var count = 0
    await confirmation { confirm in
      withPerceptionTracking {
        _ = count
      } onChange: {
        confirm()
      }

      $count.withLock { $0 += 1 }
    }
  }

  #if !os(WASI)
    @available(*, deprecated)
    @Test(arguments: [false, true], [false, true])
    func backgroundMutation(persisted: Bool, throwsAfterWrite: Bool) async {
      struct Failure: Error {}
      let count = persisted
        ? Shared(wrappedValue: 0, .inMemory("backgroundMutation-\(throwsAfterWrite)"))
        : Shared(value: 0)
      let events = Mutex<[String]>([])
      withPerceptionTracking {
        _ = count.wrappedValue
      } onChange: {
        events.withLock { $0.append("change") }
      }

      await withCheckedContinuation { continuation in
        DispatchQueue.global().async {
          try? count.withLock {
            $0 = 1
            // The marker and notification share a FIFO queue, so their order is independent
            // of when the main thread gets to run.
            DispatchQueue.main.async { events.withLock { $0.append("mutation") } }
            if throwsAfterWrite { throw Failure() }
          }
          DispatchQueue.main.async { continuation.resume() }
        }
      }

      #expect(count.wrappedValue == 1)
      let recorded = events.withLock(\.self)
      #expect(recorded == ["mutation", "change"])
    }
  #endif
}
