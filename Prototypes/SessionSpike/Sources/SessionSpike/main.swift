import Foundation
import SessionScenarios

// Exits with 1 if the result differs from what the scenario expects, and
// with 2 if it can't be run.
func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

let arguments = CommandLine.arguments.dropFirst()
let paths = arguments.filter { !$0.hasPrefix("--") }
guard paths.count == 1, arguments.allSatisfy({ $0 == "--trace" || paths.contains($0) }), let path = paths.first else {
    fail("Usage: SessionSpike <scenario.json> [--trace]", code: 2)
}

do {
    let scenario = try Scenario(json: Data(contentsOf: URL(filePath: path)))
    let result = try scenario.run()
    if !scenario.about.isEmpty { print(scenario.about + "\n") }
    if arguments.contains("--trace") { print(result.traceText) }
    print(result.outputText, terminator: "")
    guard result.differences.isEmpty else { fail(result.differences.joined(separator: "\n"), code: 1) }
} catch {
    fail("\(path): \(error)", code: 2)
}
