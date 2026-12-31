import SwiftUI

@main
struct PureIP: App {
  var body: some Scene {
    Window("PureIP Mac", id: "main") { Dashboard().frame(minWidth: 1020, minHeight: 660) }
      .defaultSize(width: 1120, height: 764)
      .windowStyle(.hiddenTitleBar)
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
  @State private var result: Quality?
  @State private var message = ""
  @State private var confirm = false
  @State private var connected = false

  @AppStorage("skin") var skin = 0
  @State var running = Set<String>()
  @State var filter = 0
  @State var modes =
    UserDefaults.standard.dictionary(forKey: "routeModes") as? [String: String] ?? [:]
  @State var edit = ""
  @State var site = ""
  @State var dest = ""
  @State var error = ""
  @State var search = ""
  @State var clear = false
  @State var modal = false
  @State var preferred = UserDefaults.standard.string(forKey: "preferred") ?? ""
  let pages = ["应用分流", "节点与链路", "终端代理", "域名规则", "连接检查", "规则预览", "IP 纯净度", "设置与外观"]
  let symbols = [
    "square.grid.2x2", "point.3.connected.trianglepath.dotted", "terminal", "globe",
    "waveform.path.ecg", "chevron.left.forwardslash.chevron.right", "checkmark.shield", "gearshape",
  ]
  let themes = ["午夜蓝", "冰川白", "玉石青", "曜石黑"]
  var light: Bool { skin == 1 }
  var bg: Color { hex([0x0d192b, 0xf6f8fc, 0x092326, 0x101115][skin]) }
  var side: Color { hex([0x131f33, 0xedf2fa, 0x102f31, 0x18191f][skin]) }
  var panel: Color { hex([0x16253b, 0xffffff, 0x143739, 0x202127][skin]) }
  var accent: Color { hex([0x88c6ff, 0x2656cb, 0x6fe3cb, 0xb5bcff][skin]) }
  var ink: Color { light ? hex(0x16253b) : hex(0xeff5ff) }
  var muted: Color { light ? hex(0x556883) : hex(0xabbcd1) }
  var chip: Color { accent.opacity(light ? 0.11 : 0.13) }
  var border: Color { muted.opacity(0.15) }
  var primary: Color { hex([0x2663d4, 0x3157c9, 0x087664, 0x535ab5][skin]) }
  var fallback: String {
    snapshot.targets.contains(preferred)
      ? preferred
      : snapshot.targets.first { snapshot.kinds[$0] == "Selector" } ?? snapshot.targets.first {
        $0 != "DIRECT"
      } ?? ""
  }
  var lines: [String] { Rules.lines(routes, modes: modes) }
  func hex(_ n: Int) -> Color {
    Color(
      red: Double(n >> 16) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
  }
  func copy(_ s: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(s, forType: .string)
  }
  func updateRunning() {
    running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path })
  }
  func refresh() {
    guard !busy else { return }
    updateRunning()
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
    apps = apps.filter { FileManager.default.fileExists(atPath: $0) }
    let fm = FileManager.default
    for folder in ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"] {
      let files = (try? fm.contentsOfDirectory(atPath: folder)) ?? []
      apps += files.filter { $0.hasSuffix(".app") }.map { folder + "/" + $0 }
    }
  }
  var paths: [String] {
    Set(apps + routes.keys).filter { p in
      [
        true, running.contains(p), routes[p] != nil, !p.hasPrefix("/System/"),
        p.hasPrefix("/System/"),
      ][filter]
    }.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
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
  func action(_ text: String, _ icon: String, _ strong: Bool = false, _ run: @escaping () -> Void)
    -> some View
  {
    Button(action: run) {
      Label(text, systemImage: icon).font(.system(size: 13, weight: .semibold)).padding(
        .horizontal, 13
      ).frame(height: 34).foregroundStyle(strong ? .white : ink).background(
        strong ? primary : chip, in: RoundedRectangle(cornerRadius: 9))
    }.buttonStyle(.plain)
  }
  func nav(_ i: Int) -> some View {
    Button {
      tab = i
      search = ""
    } label: {
      HStack(spacing: 13) {
        Image(systemName: symbols[i]).frame(width: 18)
        Text(pages[i])
        Spacer()
      }
      .font(.system(size: 14, weight: tab == i ? .semibold : .regular)).padding(.horizontal, 14)
      .frame(height: 40)
      .background(tab == i ? accent.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 10))
      .foregroundStyle(tab == i ? accent : ink).contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
  var sidebar: some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 11) {
        Image(systemName: "infinity").font(.system(size: 29, weight: .bold)).foregroundStyle(.white)
          .frame(width: 42, height: 42).background(
            LinearGradient(
              colors: [accent, primary, hex(0x102a78)], startPoint: .topLeading,
              endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 12))
        VStack(alignment: .leading, spacing: 3) {
          Text("纯净 IP 配置器").font(.system(size: 15, weight: .bold))
          Text("PUREIP   MAC").font(.system(size: 9, weight: .bold)).tracking(2).foregroundStyle(
            muted)
        }
      }.padding(.leading, 7).padding(.vertical, 21)
      ForEach(0..<5) { i in nav(i) }
      Divider().padding(10)
      nav(5)
      nav(6)
      Spacer()
      Image(systemName: "infinity").resizable().scaledToFit().frame(height: 80).foregroundStyle(
        muted.opacity(0.07)
      ).frame(maxWidth: .infinity)
      Spacer()
      nav(7)
      VStack(spacing: 12) {
        HStack {
          Circle().fill(connected ? .mint : .orange).frame(width: 8, height: 8)
          Text(connected ? "Clash Verge" : "未连接").bold()
          Spacer()
          Button(action: refresh) { Image(systemName: "arrow.clockwise") }.buttonStyle(.plain)
        }
        HStack {
          Text("TUN " + (snapshot.tun ? "开启" : "关闭"))
          Spacer()
          Text(snapshot.mode.uppercased())
        }.font(.caption).foregroundStyle(muted)
      }.padding(14).card(panel, border)
    }.padding(.horizontal, 13).padding(.top, 24).padding(.bottom, 18).frame(width: 202).background(
      side)
  }
  func choose(_ name: String, _ pick: @escaping (String) -> Void) -> some View {
    Button {
      let menu = RouteMenu.make(name, snapshot: snapshot, pick: pick)
      let event = NSApp.currentEvent
      let point =
        event.flatMap { $0.window?.convertPoint(toScreen: $0.locationInWindow) }
        ?? NSEvent.mouseLocation
      menu.popUp(positioning: nil, at: point, in: nil)
    } label: {
      HStack {
        Image(
          systemName: name == "DIRECT"
            ? "arrow.turn.down.right" : "point.3.connected.trianglepath.dotted")
        Text(verbatim: name.isEmpty ? "选线路" : name == "DIRECT" ? "本地网卡直出" : name).lineLimit(1)
          .truncationMode(.middle)
        Spacer(minLength: 2)
        Image(systemName: "chevron.down").font(.caption2)
      }.foregroundStyle(accent).padding(.horizontal, 10).frame(height: 30).background(
        chip, in: RoundedRectangle(cornerRadius: 8)
      ).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(name.isEmpty ? "选线路" : name)
  }
  var banner: some View {
    HStack(spacing: 13) {
      Image(systemName: "point.3.connected.trianglepath.dotted").font(.title2).foregroundStyle(
        accent
      ).frame(width: 40, height: 40).background(chip, in: RoundedRectangle(cornerRadius: 11))
      VStack(alignment: .leading, spacing: 4) {
        Text("新规则默认线路   /   " + (snapshot.groups[fallback] == nil ? "固定出口" : "策略组")).font(.caption)
          .foregroundStyle(muted)
        Text(verbatim: snapshot.groups[fallback] ?? (fallback.isEmpty ? "暂无可用线路" : fallback)).font(
          .headline
        ).lineLimit(1)
      }
      Spacer()
      action("IP 纯净度", "checkmark.shield") { modal = true }
      choose(fallback) {
        preferred = $0
        UserDefaults.standard.set($0, forKey: "preferred")
      }.frame(width: 170).help("用于新建应用规则，不更改 Clash 全局选择")
    }.padding(13).card(panel, border)
  }
  func assign(_ p: String, _ t: String, _ m: String = "") {
    routes[p] = t
    modes[p] = m
  }
  func domain(_ p: String) {
    site = modes[p] == "smart" ? "" : modes[p] ?? ""
    dest = routes[p] ?? fallback
    edit = p
  }
  func status(_ p: String) -> String {
    guard let t = routes[p] else { return (p as NSString).abbreviatingWithTildeInPath }
    if !snapshot.targets.contains(t) { return "出口不可用" }
    if modes[p] == "smart" { return "中国 IP 直连 · 其余走所选线路" }
    if let m = modes[p], !m.isEmpty { return m }
    let key = String(Rules.line(p, t).drop(while: { $0 != "," }).dropFirst())
    return (snapshot.groups[t] == nil ? "固定出口" : "策略组") + " · "
      + (snapshot.active[key].map { "命中 \($0) 次" } ?? "待加载")
  }
  func row(_ p: String) -> some View {
    let t = routes[p] ?? ""
    let mode = modes[p] ?? ""
    let index = t.isEmpty ? -1 : mode == "smart" ? 1 : !mode.isEmpty ? 3 : t == "DIRECT" ? 0 : 2
    return HStack(spacing: 12) {
      Image(nsImage: NSWorkspace.shared.icon(forFile: p)).resizable().frame(width: 36, height: 36)
        .overlay(alignment: .bottomTrailing) {
          if running.contains(p) {
            Circle().fill(.mint).frame(width: 9, height: 9).overlay(
              Circle().stroke(bg, lineWidth: 1.5))
          }
        }
      VStack(alignment: .leading, spacing: 4) {
        Text(
          verbatim: (FileManager.default.displayName(atPath: p) as NSString).deletingPathExtension
        ).font(.system(size: 14, weight: .semibold))
        Text(verbatim: status(p)).font(.system(size: 11)).foregroundStyle(muted).truncationMode(
          .middle)
      }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).help(p)
      choose(t) { n in assign(p, n, n == "DIRECT" && mode == "smart" ? "" : mode) }.frame(
        width: t.isEmpty ? 105 : 185)
      HStack(spacing: 0) {
        ForEach(0..<4) { i in
          Button {
            let n = t.isEmpty || t == "DIRECT" ? fallback : t
            if i == 3 {
              domain(p)
            } else if i == index {
              routes[p] = nil
              modes[p] = nil
            } else if i == 0 {
              assign(p, "DIRECT")
            } else if !n.isEmpty && n != "DIRECT" {
              assign(p, n, i == 1 ? "smart" : "")
            } else {
              message = "请先选择代理线路"
            }
          } label: {
            Text(["直连", "智能", "全局", "规则"][i]).font(
              .system(size: 12, weight: i == index ? .bold : .regular)
            ).frame(width: 43, height: 26).foregroundStyle(i == index ? accent : muted).background(
              i == index ? chip : .clear, in: RoundedRectangle(cornerRadius: 7)
            ).contentShape(Rectangle())
          }.buttonStyle(.plain).help(
            ["本应用直接连接", "中国 IP 直连，其余走所选线路", "本应用全部走所选线路", "只为指定域名选择线路"][i])
        }
      }.padding(3).background(t.isEmpty ? .clear : bg, in: RoundedRectangle(cornerRadius: 9))
      Menu {
        Button("编辑域名规则") { domain(p) }
        Button("在访达中显示") { NSWorkspace.shared.selectFile(p, inFileViewerRootedAtPath: "") }
        Button("复制路径") { copy(p) }
        Button("跟随 Clash 原规则") {
          routes[p] = nil
          modes[p] = nil
        }.disabled(t.isEmpty)
      } label: {
        Image(systemName: "ellipsis").frame(width: 22, height: 28)
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    }.frame(height: 60).padding(.horizontal, 13).overlay(alignment: .bottom) {
      border.frame(height: 1).padding(.leading, 60)
    }
  }
  func field(_ label: String, _ binding: Binding<String>) -> some View {
    HStack {
      Image(systemName: "magnifyingglass").foregroundStyle(muted)
      TextField(label, text: binding).textFieldStyle(.plain)
      if !binding.wrappedValue.isEmpty {
        Button {
          binding.wrappedValue = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
        }.buttonStyle(.plain)
      }
    }.padding(.horizontal, 12).frame(height: 34).card(bg, border)
  }
  var editor: some View {
    let list = paths
    return VStack(spacing: 14) {
      banner
      HStack {
        field("搜索应用或路径", $query)
        HStack(spacing: 3) {
          ForEach(0..<5) { i in
            Button {
              filter = i
            } label: {
              Text(["全部", "运行中", "已配置", "用户应用", "系统应用"][i]).font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10).frame(height: 29).background(
                  filter == i ? chip : .clear, in: RoundedRectangle(cornerRadius: 8)
                ).foregroundStyle(filter == i ? accent : muted).contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
        }.padding(3).background(side, in: RoundedRectangle(cornerRadius: 10))
        Button {
          scan()
          refresh()
        } label: {
          Image(systemName: "arrow.clockwise").frame(width: 34, height: 34).background(
            chip, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain).disabled(busy).keyboardShortcut("r")
      }
      ScrollView {
        if list.isEmpty { Text("没有符合条件的应用").foregroundStyle(muted).padding(40) }
        ForEach([true, false], id: \.self) { configured in
          let group = list.filter { (routes[$0] != nil) == configured }
          if !group.isEmpty {
            HStack {
              Text((configured ? "已启用独立分流" : "未单独配置") + "（\(group.count)）").font(.headline)
              Text(configured ? "" : "·  沿用 Clash 规则")
              Spacer()
              if configured { Text("全局仅作用于本应用") }
            }.foregroundStyle(configured ? ink : muted).padding(.top, 5)
            LazyVStack(spacing: 0) { ForEach(group, id: \.self) { p in row(p) } }.card(
              configured ? panel : bg, configured ? border : .clear)
          }
        }
      }
    }
  }
  var scoreTint: Color {
    guard let v = result?.value else { return accent }
    return v >= 80 ? .mint : v >= 60 ? (light ? .orange : hex(0xffca66)) : .red
  }
  var quality: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        Text(modal ? "IP 纯净度" : "出口报告").font(.title2.bold())
        Spacer()
        if modal {
          Button {
            modal = false
          } label: {
            Image(systemName: "xmark")
          }.buttonStyle(.plain)
        }
      }
      HStack {
        Text(result?.ip ?? "当前测试出口").font(.title3).textSelection(.enabled)
        Spacer()
        if let r = result { action("复制", "doc.on.doc") { copy(r.ip) } }
      }
      HStack(spacing: 18) {
        Text(result?.value.map { String($0) } ?? "—").font(
          .system(size: 34, weight: .bold, design: .rounded)
        ).foregroundStyle(scoreTint)
        Text("/ 100").foregroundStyle(muted)
        VStack(alignment: .leading) {
          Text(result == nil ? "等待检测" : "IP 纯净度").bold()
          GeometryReader { g in
            Capsule().fill(border).overlay(alignment: .leading) {
              Capsule().fill(scoreTint).frame(
                width: g.size.width * CGFloat(min(100, max(0, result?.value ?? 0))) / 100)
            }
          }.frame(height: 6)
        }
      }.padding(18).card(bg, border)
      ForEach(0..<6) { i in
        HStack(alignment: .top) {
          Text(["地区", "网络类型", "运营商", "识别标记", "DNS 黑名单", "评分依据"][i]).frame(
            width: 100, alignment: .leading
          ).foregroundStyle(muted)
          Text(result?.items[i] ?? "—").textSelection(.enabled).lineLimit(2)
        }
      }
      if !error.isEmpty { Text(error).foregroundStyle(.orange) }
      Text("点击后通过 Clash 混合端口向 ipify 查询公网 IP，再交给 IPNet.Coffee 评分。仅代表本次请求，其他应用可能使用不同出口。").font(
        .caption
      ).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
      HStack {
        action(testing ? "检测中…" : result == nil ? "开始检测" : "重新检测", "arrow.clockwise", true) {
          testing = true
          result = nil
          error = ""
          Task {
            defer { testing = false }
            do { result = try await Task.detached { try Bridge.quality() }.value } catch {
              self.error = error.localizedDescription
            }
          }
        }.disabled(testing || !connected)
        Spacer()
        if modal { action("完成", "checkmark") { modal = false } }
      }
    }.padding(24).card(panel, border)
  }
  var domainForm: some View {
    VStack(alignment: .leading, spacing: 18) {
      Text("域名规则 · " + (edit as NSString).lastPathComponent).font(.title3.bold())
      Text("指定域名及其子域名走所选线路，其他请求沿用 Clash 规则。多个域名用逗号或空格分隔。").foregroundStyle(muted).fixedSize(
        horizontal: false, vertical: true)
      TextField("example.org, example.com", text: $site).textFieldStyle(.roundedBorder)
      choose(dest) { dest = $0 }
      HStack {
        Spacer()
        action("取消", "xmark") { edit = "" }
        action("保存到草稿", "checkmark", true) {
          assign(edit, dest, Rules.domains(site).joined(separator: ", "))
          edit = ""
        }.disabled(
          dest.isEmpty || Rules.domains(site).isEmpty
            || !Rules.domains(site).allSatisfy(Rules.validDomain))
      }
    }.frame(width: 410).padding(25).background(panel)
  }
  @ViewBuilder var details: some View {
    switch tab {
    case 1:
      Text("策略组与固定节点 · 延迟来自内核最近记录").foregroundStyle(muted)
      ScrollView {
        VStack(spacing: 10) {
          ForEach(snapshot.targets, id: \.self) { n in
            HStack(spacing: 14) {
              Image(
                systemName: snapshot.groups[n] == nil
                  ? "server.rack" : "point.3.connected.trianglepath.dotted"
              ).foregroundStyle(accent)
              VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: n).bold()
                Text(verbatim: snapshot.groups[n].map { "当前 → " + $0 } ?? snapshot.kinds[n] ?? "")
                  .foregroundStyle(muted)
              }
              Spacer()
              Text((snapshot.delays[n] ?? 0) > 0 ? "\(snapshot.delays[n]!) ms" : "—")
                .foregroundStyle(muted)
              action(n == fallback ? "新规则默认" : "设为默认", "scope") {
                preferred = n
                UserDefaults.standard.set(n, forKey: "preferred")
              }
            }.padding(16).card(panel, border)
          }
        }
      }
    case 2:
      let port = proxy.isEmpty ? snapshot.port : 39873
      let cmd = "export http_proxy=http://127.0.0.1:\(port) https_proxy=http://127.0.0.1:\(port)"
      VStack(alignment: .leading, spacing: 18) {
        Text("终端出口").font(.headline)
        HStack {
          choose(proxy.isEmpty ? "跟随 Clash 混合端口" : proxy) { proxy = $0 }
          action("跟随 Clash", "arrow.uturn.backward") { proxy = "" }
        }
        Text(proxy.isEmpty ? "使用当前混合代理端口，无需写入脚本。" : "专用端口需应用并重载。请先确认 39873 由 Mihomo 监听。")
          .foregroundStyle(muted)
        Text(cmd).font(.body.monospaced()).textSelection(.enabled).padding(16).card(bg, border)
        action("复制终端命令", "doc.on.doc") { copy(cmd) }.disabled(port == 0)
      }.padding(22).card(panel, border)
    case 3:
      Text("在应用分流中点击「规则」，为同一出口指定一个或多个域名。").foregroundStyle(muted)
      ScrollView {
        ForEach(
          routes.keys.sorted().filter { !(modes[$0] ?? "").isEmpty && modes[$0] != "smart" },
          id: \.self
        ) { p in
          HStack {
            VStack(alignment: .leading) {
              Text((p as NSString).lastPathComponent).bold()
              Text(modes[p] ?? "").foregroundStyle(muted)
            }
            Spacer()
            Text(routes[p] ?? "")
            action("编辑", "pencil") { domain(p) }
          }.padding(16).card(panel, border)
        }
        action("选择应用", "plus") {
          tab = 0
          filter = 0
          query = ""
        }
      }
    case 4:
      field("搜索进程、目标地址或代理链", $search)
      let flows = snapshot.flows.filter {
        search.isEmpty || $0.localizedCaseInsensitiveContains(search)
      }
      Text("进程   /   目标地址   /   代理链     ·     \(flows.count) 条连接").foregroundStyle(muted)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(flows.indices, id: \.self) { i in
            Text(verbatim: flows[i]).textSelection(.enabled).padding(12)
            Divider()
          }
        }
      }.card(panel, border)
    case 5:
      Text("应用规则排在订阅之前 · 终端端口需在「终端代理」中设置").foregroundStyle(muted)
      ScrollView {
        Text(verbatim: lines.isEmpty ? "暂无应用规则" : lines.joined(separator: "\n\n")).font(
          .body.monospaced()
        ).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(20)
      }.card(panel, border)
      action("复制规则", "doc.on.doc") { copy(lines.joined(separator: "\n")) }.disabled(lines.isEmpty)
    case 6: quality
    default:
      Text("主题外观").font(.headline)
      HStack(spacing: 14) {
        ForEach(0..<4) { i in
          Button {
            skin = i
          } label: {
            VStack {
              RoundedRectangle(cornerRadius: 10).fill(
                hex([0x13243c, 0xedf2fa, 0x123d38, 0x14151b][i])
              ).frame(height: 94).overlay(
                Image(systemName: "infinity").font(.largeTitle).foregroundStyle(
                  hex([0x88c6ff, 0x2656cb, 0x6fe3cb, 0xb5bcff][i])))
              Text(themes[i])
            }.padding(10).card(panel, skin == i ? accent : border)
          }.buttonStyle(.plain)
        }
      }
      Text("PureIP Mac   ·   0.2.1      /      Mihomo  " + snapshot.version).foregroundStyle(muted)
      Text("切换主题和编辑草稿不会修改网络。写入前会检查全局脚本，遇到自定义内容将停止。清空草稿后应用可恢复默认模板。").fixedSize(
        horizontal: false, vertical: true)
    }
  }
  var body: some View {
    HStack(spacing: 0) {
      sidebar
      VStack(alignment: .leading, spacing: 16) {
        HStack {
          Text(pages[tab]).font(.system(size: 23, weight: .bold))
          Spacer()
          if tab == 0 {
            action("终端代理", "terminal") { tab = 2 }
            action("添加应用", "plus", true) {
              filter = 0
              add()
            }
          } else {
            action(busy ? "刷新中" : "刷新", "arrow.clockwise", false, refresh).disabled(busy)
          }
        }
        if !message.isEmpty {
          HStack {
            Text(message).foregroundStyle(.orange).textSelection(.enabled)
            Spacer()
            Button("关闭") { message = "" }
          }
        }
        if connected && snapshot.mode != "rule" {
          Text("请在 Clash Verge 切换到规则模式").foregroundStyle(.orange)
        }
        if tab == 0 { editor } else { details }
        Spacer(minLength: 0)
        if [0, 2, 3, 5].contains(tab) {
          HStack {
            Button {
              tab = 5
            } label: {
              Label("草稿 · \(lines.count) 条规则", systemImage: "doc.text.magnifyingglass")
            }.buttonStyle(.plain).foregroundStyle(accent)
            Spacer()
            action("清空草稿", "trash") { clear = true }.disabled(empty)
            action(empty ? "恢复默认脚本" : "应用到 Clash", "checkmark.circle", true) { confirm = true }
              .disabled(
                !empty
                  && (!connected || (!proxy.isEmpty && !snapshot.targets.contains(proxy))
                    || !routes.values.allSatisfy(snapshot.targets.contains))
              )
          }
        }
      }.padding(.horizontal, 26).padding(.top, 35).padding(.bottom, 18).frame(
        maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }.background(bg).foregroundStyle(ink)
      .sheet(isPresented: $modal) { quality.frame(width: 500).foregroundStyle(ink) }
      .sheet(isPresented: Binding(get: { !edit.isEmpty }, set: { if !$0 { edit = "" } })) {
        domainForm.foregroundStyle(ink)
      }
      .preferredColorScheme(light ? .light : .dark)
      .onAppear {
        scan()
        refresh()
      }
      .onReceive(
        NSWorkspace.shared.notificationCenter.publisher(
          for: NSWorkspace.didLaunchApplicationNotification)
      ) { _ in updateRunning() }
      .onReceive(
        NSWorkspace.shared.notificationCenter.publisher(
          for: NSWorkspace.didTerminateApplicationNotification)
      ) { _ in updateRunning() }
      .onChange(of: routes) { UserDefaults.standard.set($0, forKey: "routes") }
      .onChange(of: modes) { UserDefaults.standard.set($0, forKey: "routeModes") }
      .alert("清空所有草稿？", isPresented: $clear) {
        Button("取消", role: .cancel) {}
        Button("清空", role: .destructive) {
          routes = [:]
          modes = [:]
          proxy = ""
        }
      }
      .alert("写入 Clash Verge 全局脚本？", isPresented: $confirm) {
        Button("取消", role: .cancel) {}
        Button("确认写入") {
          do {
            try Rules.install(routes, proxy: proxy, modes: modes)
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
extension View {
  func card(_ color: Color, _ stroke: Color) -> some View {
    background(color, in: RoundedRectangle(cornerRadius: 13)).overlay(
      RoundedRectangle(cornerRadius: 13).strokeBorder(stroke, lineWidth: 1).allowsHitTesting(false))
  }
}

@MainActor
final class RouteMenu: NSMenu {
  private var onSelect: ((String) -> Void)?
  @objc private func selectRoute(_ item: NSMenuItem) {
    onSelect?(item.title)
  }
  static func make(_ current: String, snapshot: Snapshot, pick: @escaping (String) -> Void)
    -> RouteMenu
  {
    let menu = RouteMenu(title: "选择线路")
    menu.onSelect = pick
    menu.minimumWidth = 185
    for kind in ["策略组", "固定节点", "直连"] {
      let names = snapshot.targets.filter {
        ($0 == "DIRECT" ? "直连" : snapshot.groups[$0] == nil ? "固定节点" : "策略组") == kind
      }
      guard !names.isEmpty else { continue }
      if menu.numberOfItems > 0 { menu.addItem(.separator()) }
      menu.addItem(withTitle: kind, action: nil, keyEquivalent: "").isEnabled = false
      for name in names {
        let item = menu.addItem(
          withTitle: name, action: #selector(selectRoute(_:)), keyEquivalent: "")
        item.target = menu
        item.state = name == current ? .on : .off
      }
    }
    if menu.numberOfItems == 0 {
      menu.addItem(withTitle: "暂无线路，请刷新 Clash", action: nil, keyEquivalent: "").isEnabled = false
    }
    return menu
  }
}
