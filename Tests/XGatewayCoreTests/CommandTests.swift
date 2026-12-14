import Testing
@testable import XGatewayCore

@Test func commandReportsVersion() throws {
  let command = XGatewayCLI(arguments: ["--version"])
  #expect(try command.run() == Version.current)
}

@Test func commandReportsUsage() throws {
  let command = XGatewayCLI(arguments: ["--help"])
  #expect(try command.run().contains("Usage: x-gateway"))
}

@Test func commandRejectsUnknownFlags() throws {
  let command = XGatewayCLI(arguments: ["--unknown"])
  do {
    _ = try command.run()
    Issue.record("Expected an unknown argument error")
  } catch XGatewayCLI.Error.unknownArgument(let argument) {
    #expect(argument == "--unknown")
  } catch {
    Issue.record("Unexpected error: \(error)")
  }
}
