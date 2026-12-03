#if canImport(CompilationTesting)
  import CompilationTesting
  import Testing

  @Suite(
    .compilation(
      mode: .main,
      imports: ["Sharing"],
      flags: [.languageMode(.v6)],
      record: .missing
    )
  )
  struct BaseSuite {}
#endif
