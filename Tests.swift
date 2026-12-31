import Foundation
import JavaScriptCore

@main
struct Tests {
  static func main() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appendingPathComponent("Script.js")
    try Rules.original.write(to: file, atomically: true, encoding: .utf8)
    let map = ["/Applications/Test+.app": "Alpha", "/bin/test": "DIRECT", "/bin/other": "Missing"]
    try Rules.install(map, proxy: "Alpha", at: file)
    let js = JSContext()!
    js.evaluateScript(try String(contentsOf: file, encoding: .utf8))
    precondition(
      js.evaluateScript("main({proxies:[{name:'Alpha'}]}).listeners[0].proxy")!.toString()
        == "Alpha")
    let rules =
      js.evaluateScript("main({proxies:[{name:'Alpha'}],rules:['MATCH,DIRECT']}).rules")!.toArray()
      as! [String]
    precondition(
      rules == [
        "PROCESS-PATH-REGEX,^/Applications/Test\\+\\.app/.*,Alpha", "PROCESS-PATH,/bin/test,DIRECT",
        "MATCH,DIRECT",
      ])
    try Rules.install([:], at: file)
    let restored = try String(contentsOf: file, encoding: .utf8)
    precondition(restored == Rules.original)
    try "custom".write(to: file, atomically: true, encoding: .utf8)
    do {
      try Rules.install(map, proxy: "Alpha", at: file)
      fatalError()
    } catch is Failure {}
    precondition(!Rules.valid("a,b"))
    print("PASS script generation, fallbacks, restore, custom protection")
    if CommandLine.arguments.contains("--live") {
      let s = try Snapshot.read()
      print(
        "Connected", s.version, s.mode, s.tun, s.targets.count, "targets", s.flows.count,
        "connections")
      let original = try String(contentsOf: Rules.file, encoding: .utf8)
      print("Default template:", original == Rules.original)
    }
  }
}
