import SwiftUI

@main
struct PureIP: App {
  var body: some Scene {
    Window("PureIP Mac", id: "main") { Dashboard().frame(minWidth: 820, minHeight: 550) }
      .defaultSize(width: 960, height: 670)
      .windowResizability(.contentMinSize)
  }
}

struct Dashboard: View {
  @State private var snapshot = Snapshot()
  @AppStorage("loopback") private var proxy = ""
  var empty: Bool { routes.isEmpty && proxy.isEmpty }
  @State private var routes =
    UserDefaults.standard.dictionary(forKey: "routes") as? [String: String] ?? [:]
  @State private var apps = [String]()
  @State private var query = ""
  @State private var tab = 0
  @State private var busy = false
  @State private var testing = false
  @State private var result = ""
  @State private var message = ""
  @State private var confirm = false
  @State private var connected = false
  let pages = ["应用分流", "规则预览", "实时连接", "出口检测"]
  let symbols = [
    "square.grid.2x2", "list.bullet.rectangle", "waveform.path.ecg", "globe.asia.australia",
  ]

  func refresh() {
    guard !busy else { return }
    busy = true
    Task {
      defer { busy = false }
      do {
        snapshot = try await Task.detached { try Snapshot.read() }.value
        connected = true
        message = ""
      } catch {
        connected = false
        message = error.localizedDescription
      }
    }
  }
  func scan() {
    let fm = FileManager.default
    for folder in ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"] {
      let files = (try? fm.contentsOfDirectory(atPath: folder)) ?? []
      apps += files.filter { $0.hasSuffix(".app") }.map { folder + "/" + $0 }
    }
  }
  var paths: [String] {
    Set(apps + routes.keys).filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
      .sorted {
        if (routes[$0] == nil) != (routes[$1] == nil) { return routes[$0] != nil }
        return ($0 as NSString).lastPathComponent.localizedStandardCompare(
          ($1 as NSString).lastPathComponent) == .orderedAscending
      }
  }
  func add() {
    let panel = NSOpenPanel()
    panel.message = "选择应用或命令行可执行文件"
    if panel.runModal() == .OK, let url = panel.url {
      guard Rules.valid(url.path),
        url.pathExtension == "app" || FileManager.default.isExecutableFile(atPath: url.path)
      else {
        message = "请选择路径不含逗号的应用或可执行文件"
        return
      }
      apps.append(url.path)
      query = url.lastPathComponent
    }
  }
  var sidebar: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label("PureIP", systemImage: "point.3.connected.trianglepath.dotted").font(.title.bold())
        .padding(.bottom, 22)
      ForEach(pages.indices, id: \.self) { i in
        Button {
          tab = i
        } label: {
          Label(pages[i], systemImage: symbols[i]).frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(
              tab == i ? Color.accentColor.opacity(0.16) : .clear,
              in: RoundedRectangle(cornerRadius: 9)
            )
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
      Spacer()
      Divider()
      Label(connected ? "Mihomo " + snapshot.version : "未连接", systemImage: "circle.fill")
        .foregroundStyle(connected ? Color.green : Color.secondary)
      if connected {
        Text(snapshot.mode.uppercased() + "   ·   TUN " + (snapshot.tun ? "已开启" : "已关闭")).font(
          .caption)
      }
    }.padding(18).frame(width: 190).background(.regularMaterial)
  }
  func row(_ path: String) -> some View {
    HStack(spacing: 12) {
      Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(
        width: 34, height: 34)
      VStack(alignment: .leading, spacing: 4) {
        Text((path as NSString).lastPathComponent).fontWeight(.medium)
        Text(path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
      }
      Spacer()
      if let target = routes[path] {
        let key = String(Rules.line(path, target).drop(while: { $0 != "," }).dropFirst())
        let loaded = connected && snapshot.active[key] != nil
        Text(
          !snapshot.targets.contains(target)
            ? "不可用" : loaded ? "命中 \(snapshot.active[key] ?? 0)" : "待加载"
        ).font(.caption)
          .foregroundStyle(loaded ? Color.green : .orange)
      }
      Menu {
        Button("跟随原规则") { routes[path] = nil }
        Divider()
        ForEach(snapshot.targets, id: \.self) { name in
          Button {
            routes[path] = name
          } label: {
            Text(verbatim: name)
          }
        }
      } label: {
        Text(verbatim: routes[path] ?? "跟随原规则").lineLimit(1)
      }.frame(width: 190)
    }.padding(.vertical, 6)
  }
  var editor: some View {
    VStack {
      HStack {
        TextField("搜索应用或路径", text: $query).textFieldStyle(.roundedBorder)
        Button("添加应用或命令…", action: add)
      }
      List(paths, id: \.self) { path in row(path) }.listStyle(.inset)
    }
  }
  var check: some View {
    VStack(alignment: .leading, spacing: 18) {
      Label("当前测试请求", systemImage: "network").font(.headline)
      Text("通过 Clash 混合端口访问 ipify 获取公网 IP，再将该 IP 提交给 IPNet.Coffee 查询评分。只在点击时请求。不同应用和域名可能使用不同出口。")
        .foregroundStyle(.secondary)
      Button(testing ? "检测中…" : "检测出口与纯净度") {
        testing = true
        result = ""
        Task {
          do { result = try await Task.detached { try Bridge.quality() }.value } catch {
            result = error.localizedDescription
          }
          testing = false
        }
      }.disabled(testing || !connected).buttonStyle(.borderedProminent)
      Text(result).font(.title3).textSelection(.enabled)
      Spacer()
    }
  }
  var body: some View {
    HStack(spacing: 0) {
      sidebar
      Divider()
      VStack(alignment: .leading, spacing: 16) {
        HStack {
          Text(pages[tab]).font(.title.bold())
          Spacer()
          Button {
            refresh()
          } label: {
            Label("刷新", systemImage: "arrow.clockwise")
          }.disabled(busy).keyboardShortcut("r")
        }
        if !message.isEmpty { Text(message).foregroundStyle(.orange).textSelection(.enabled) }
        if connected && snapshot.mode != "rule" {
          Text("请在 Clash Verge 切换到规则模式。").foregroundStyle(.orange)
        }
        switch tab {
        case 0: editor
        case 1:
          Picker("可选本地代理", selection: $proxy) {
            Text("关闭").tag("")
            ForEach(Array(Set(snapshot.targets + [proxy]).subtracting([""])).sorted(), id: \.self) {
              Text(verbatim: $0).tag($0)
            }
          }
          if !proxy.isEmpty {
            Text("重载后请确认 39873 端口由 Mihomo 监听。支持代理的应用可使用下方地址，终端可复制命令。").font(.caption)
            Text("export http_proxy=http://127.0.0.1:39873 https_proxy=http://127.0.0.1:39873")
              .font(.body.monospaced()).textSelection(.enabled)
          }
          Text("新规则排在订阅规则之前。应用包内的辅助进程也会匹配。")
          ScrollView {
            Text(
              routes.isEmpty ? "没有应用路径规则。" : Rules.lines(routes).joined(separator: "\n")
            ).font(.body.monospaced()).textSelection(.enabled).frame(
              maxWidth: .infinity, alignment: .leading)
          }
          Button("复制规则") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(
              Rules.lines(routes).joined(separator: "\n"), forType: .string)
          }
        case 2:
          Text("进程  /  目标地址  /  代理链     ·     点击刷新获取当前快照").foregroundStyle(.secondary)
          List(snapshot.flows.indices, id: \.self) { i in
            Text(snapshot.flows[i]).textSelection(.enabled)
          }
        default: check
        }
        Spacer(minLength: 0)
        if tab < 2 {
          Divider()
          HStack {
            Text("本地草稿 · \(routes.count) 条规则").foregroundStyle(.secondary)
            Spacer()
            Button("清空草稿") {
              routes.removeAll()
              proxy = ""
            }.disabled(empty)
            Button(empty ? "恢复默认脚本…" : "应用到 Clash…") { confirm = true }.buttonStyle(
              .borderedProminent
            ).disabled(
              !empty
                && (!connected || (!proxy.isEmpty && !snapshot.targets.contains(proxy))
                  || !routes.values.allSatisfy(snapshot.targets.contains))
            )
          }
        }
      }.padding(24)
    }
    .onAppear {
      scan()
      refresh()
    }
    .onChange(of: routes) { value in UserDefaults.standard.set(value, forKey: "routes") }
    .alert("写入 Clash Verge 全局脚本？", isPresented: $confirm) {
      Button("取消", role: .cancel) {}
      Button("确认写入") {
        do {
          try Rules.install(routes, proxy: proxy)
          message = "已写入。请在 Clash Verge 重新启用当前订阅或完全退出后重开，再点刷新核对。"
        } catch { message = error.localizedDescription }
      }
    } message: {
      Text(
        "\(proxy.isEmpty ? "" : "将启用仅本机可访问的无认证代理 127.0.0.1:39873。")影响所有订阅，仅匹配存在的节点。会备份默认脚本，遇到自定义脚本会停止。清空并应用可恢复默认脚本。"
      )
    }
  }
}
