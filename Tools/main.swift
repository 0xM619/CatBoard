#if SIMULATED_CAPTURE
  import Foundation
  Capture(
    Request(
      mode: .internalOnly, unlock: .standard, seconds: Int(CommandLine.arguments[1])!,
      extend: CommandLine.arguments.contains("--extend") ? Chords().extend : nil)
  )
  .run()
#else
  #error("This harness only supports simulated capture.")
#endif
