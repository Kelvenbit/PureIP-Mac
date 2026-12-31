import Foundation

typealias Object = [String: Any]
struct Failure: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

enum Bridge {
  static let socket = "/tmp/verge/verge-mihomo.sock"
  static func get(_ path: String, port: Int = 0) throws -> Object {
    let online = port > 0
    let p = Process()
    let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
    p.arguments =
      ["-q", "-fsS", "--max-time", online ? "12" : "4"]
      + (online
        ? ["--noproxy", "", "--proxy", "http://127.0.0.1:\(port)", path]
        : ["--noproxy", "*", "--unix-socket", socket, "http://localhost/" + path])
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    try p.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard p.terminationStatus == 0,
      let json = try JSONSerialization.jsonObject(with: data) as? Object
    else { throw Failure(online ? "检测服务不可用，请检查网络与代理端口" : "无法连接内核，请启动 Clash Verge Rev 并检查本地控制接口") }
    return json
  }
  static func quality() throws -> Quality {
    guard let port = try get("configs")["mixed-port"] as? Int, (1...65535).contains(port) else {
      throw Failure("请开启混合代理端口")
    }
    let address = try get("https://api64.ipify.org?format=json", port: port)
    guard let ip = address["ip"] as? String,
      ip.allSatisfy({ "0123456789abcdefABCDEF:.".contains($0) }), !ip.isEmpty
    else { throw Failure("未获取到出口 IP") }
    let j = try get("https://ipnet.coffee/api/v1/ip/" + ip, port: port)
    let location = j["location"] as? Object ?? [:]
    let flags = (j["flags"] as? [String: Bool] ?? [:]).filter { $0.value }.keys.sorted()
    let count = (j["blacklist"] as? Object)?["listed"] as? Int
    return Quality(
      ip: ip, value: j["score"] as? Int,
      items: [
        [location["country"] as? String, location["city"] as? String].compactMap { $0 }.joined(
          separator: " · "),
        j["type"] as? String ?? "未知", (j["network"] as? Object)?["as_name"] as? String ?? "未知",
        flags.isEmpty ? "未返回标记" : flags.joined(separator: ", "),
        count.map { "命中 " + String($0) } ?? "未知",
        (j["factors"] as? [Object] ?? []).compactMap { $0["label"] as? String }.joined(
          separator: " · "),
      ])
  }
}
struct Quality {
  let ip: String
  let value: Int?
  let items: [String]
}
struct Snapshot {
  var version = "", mode = "", tun = false, targets = [String](), flows = [String](),
    active = [String: Int](), groups = [String: String](), kinds = [String: String](),
    delays = [String: Int](), port = 0
  static func read() throws -> Snapshot {
    var s = Snapshot()
    s.version = try Bridge.get("version")["version"] as? String ?? "未知"
    let c = try Bridge.get("configs")
    s.mode = c["mode"] as? String ?? ""
    s.tun = (c["tun"] as? Object)?["enable"] as? Bool ?? false
    let proxies = try Bridge.get("proxies")["proxies"] as? [String: Object] ?? [:]
    s.targets = proxies.filter {
      !["GLOBAL", "REJECT", "PASS", "REJECT-DROP", "COMPATIBLE"].contains($0.key)
        && Rules.valid($0.key)
    }.keys.sorted()
    s.port = c["mixed-port"] as? Int ?? 0
    for name in s.targets {
      let row = proxies[name] ?? [:]
      s.groups[name] = row["now"] as? String
      s.kinds[name] = row["type"] as? String
      s.delays[name] = (row["history"] as? [Object])?.last?["delay"] as? Int
    }
    for rule in try Bridge.get("rules")["rules"] as? [Object] ?? [] {
      if let payload = rule["payload"] as? String, let target = rule["proxy"] as? String {
        s.active[payload + "," + target] = (rule["extra"] as? Object)?["hitCount"] as? Int ?? 0
      }
    }
    for flow in try Bridge.get("connections")["connections"] as? [Object] ?? [] {
      guard let m = flow["metadata"] as? Object else { continue }
      let process = m["process"] as? String ?? ""
      let host = m["host"] as? String ?? ""
      let chain = (flow["chains"] as? [String] ?? []).reversed().joined(separator: " → ")
      s.flows.append(
        [
          process.isEmpty ? "未知进程" : process,
          host.isEmpty ? m["destinationIP"] as? String ?? "" : host, chain,
        ].joined(separator: "     ·     "))
    }
    s.flows.sort()
    return s
  }
}

enum Rules {
  static let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
    "Library/Application Support/io.github.clash-verge-rev.clash-verge-rev/profiles/Script.js")
  static let original =
    "// Define main function (script entry)\n\nfunction main(config, profileName) {\n  return config;\n}\n"
  static func valid(_ value: String) -> Bool {
    !value.isEmpty
      && value.rangeOfCharacter(from: CharacterSet(charactersIn: ",\n\r").union(.controlCharacters))
        == nil
      && value == value.trimmingCharacters(in: .whitespaces)
  }
  static func line(_ path: String, _ target: String) -> String {
    if path.hasSuffix(".app") {
      let escaped = NSRegularExpression.escapedPattern(for: path).replacingOccurrences(
        of: "\\/", with: "/")
      return "PROCESS-PATH-REGEX,^" + escaped + "/.*," + target
    }
    return "PROCESS-PATH," + path + "," + target
  }
  static func domains(_ value: String) -> [String] {
    value.lowercased().split { $0.isWhitespace || $0 == "," || $0 == "，" }.map(String.init)
  }
  static func validDomain(_ value: String) -> Bool {
    value.count <= 253
      && value.range(
        of: "^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$",
        options: .regularExpression) != nil
  }
  static func batch(_ path: String, _ target: String, _ mode: String) -> [String] {
    let base = line(path, target)
    let head = "AND,((" + String(base.dropLast(target.count + 1)) + "),("
    if mode == "smart" { return [head + "GEOIP,CN)),DIRECT", base] }
    if mode.isEmpty { return [base] }
    return domains(mode).map { head + "DOMAIN-SUFFIX," + $0 + "))," + target }
  }
  static func lines(_ map: [String: String], modes: [String: String] = [:]) -> [String] {
    map.keys.sorted().flatMap { batch($0, map[$0]!, modes[$0] ?? "") }
  }
  static func render(_ map: [String: String], proxy: String = "", modes: [String: String] = [:])
    throws -> String
  {
    if map.isEmpty && proxy.isEmpty { return original }
    let target = String(decoding: try JSONEncoder().encode(proxy), as: UTF8.self)
    guard map.allSatisfy({ valid($0.key) && valid($0.value) && $0.key.hasPrefix("/") }) else {
      throw Failure("路径和节点名不能包含逗号或控制字符")
    }
    for path in map.keys {
      guard let m = modes[path], !m.isEmpty else { continue }
      guard !path.contains("("), !path.contains(")"),
        m == "smart" || (!domains(m).isEmpty && domains(m).allSatisfy(validDomain))
      else { throw Failure("请检查域名格式，组合规则路径不能含圆括号") }
    }
    let data = try JSONEncoder().encode(
      map.keys.sorted().map { batch($0, map[$0]!, modes[$0] ?? "") })
    let json = String(decoding: data, as: UTF8.self)
    return """
      // PureIP Mac • managed
      function main(config, profileName) {
        const names = ["DIRECT"].concat((config.proxies || []).concat(config["proxy-groups"] || []).map(p => p.name));
        const rules = \(json).filter(b => names.indexOf(b[b.length-1].split(",").pop()) >= 0).reduce((a,b) => a.concat(b), []);
        if (rules.length) config.rules = rules.concat(config.rules || []);
        const target = \(target);
        const listeners = config.listeners || [];
        if (target && names.indexOf(target) >= 0 && !listeners.some(l => Number(l.port) === 39873 || l.name === "pureip-local")) {
          config.listeners = listeners.concat([{name:"pureip-local",type:"mixed",listen:"127.0.0.1",port:39873,proxy:target}]);
        }
        return config;
      }

      """
  }
  static func install(
    _ map: [String: String], proxy: String = "", modes: [String: String] = [:], at url: URL = file
  ) throws {
    let next = try render(map, proxy: proxy, modes: modes)
    let current = try String(contentsOf: url, encoding: .utf8)
    let fm = FileManager.default
    let saved = url.deletingLastPathComponent().appendingPathComponent(".pureip-last")
    guard
      current == original
        || (current.hasPrefix("// PureIP Mac • managed")
          && current == (try? String(contentsOf: saved, encoding: .utf8)))
    else { throw Failure("检测到自定义脚本，已停止写入。可复制规则手动合并。") }
    let backup = url.deletingLastPathComponent().appendingPathComponent(".pureip-original")
    if !fm.fileExists(atPath: backup.path) {
      try original.write(to: backup, atomically: true, encoding: .utf8)
    }
    guard try String(contentsOf: url, encoding: .utf8) == current else {
      throw Failure("脚本已变化，请重试")
    }
    try next.write(to: url, atomically: true, encoding: .utf8)
    try next.write(to: saved, atomically: true, encoding: .utf8)
  }
}
