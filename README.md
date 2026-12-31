# PureIP Mac

为 macOS 上的 Clash Verge Rev 管理应用分流的 SwiftUI 工具。独立实现，灵感来自 [PureIP-CX](https://github.com/galaxyxora-cloud/PureIP-CX)。需要已有订阅和运行中的 Mihomo。

## 本地构建

使用 macOS 13 或更新版本、Xcode 命令行工具和系统 curl。无第三方构建依赖。输出为当前 CPU 架构的本地签名应用，未经 Apple 公证。

```sh
./build.sh
open "build/PureIP Mac.app"
```

## 使用

1. 在 Clash Verge Rev 选择规则模式，确认目标流量由 Clash 接管。应用读取本地 Unix socket `/tmp/verge/verge-mihomo.sock`，不需要打开网络控制端口。
2. 在「应用分流」选择应用和出口，或添加命令行可执行文件。应用包按路径正则匹配，包含包内辅助进程。命令行按可执行路径匹配，解释器启动的脚本可能共用同一进程路径。更具体的路径请避免和整个应用包重复配置。
3. 查看「规则预览」，确认后点「应用到 Clash」。全局脚本会把规则排在订阅规则前面。找不到同名节点或策略组时跳过该规则，流量将沿用其他规则。仅由 provider 动态提供的节点建议通过策略组选用。
4. 在 Clash Verge 重新启用当前订阅或完全退出后重开。重建目标应用的网络连接，点刷新查看命中次数与连接快照。待加载表示内核尚未返回对应规则。命中 0 表示已加载但尚无匹配证据。
5. 要撤销，清空草稿并恢复默认脚本，再重新加载 Clash。仅清空草稿不会改变当前网络。

### 无法识别进程时

在「规则预览」选一个可选本地代理出口，应用并重载。该选项默认关闭，只监听 127.0.0.1:39873，允许同机程序免认证访问。先用 `lsof -nP -iTCP:39873 -sTCP:LISTEN` 或 Clash 日志确认监听方，端口冲突时勿使用。在支持代理的软件中指定该地址，或在终端使用界面提供的环境变量。关闭后应同时清除软件中的代理设置。此方式只影响遵循代理设置的客户端。

### 数据与边界

- 草稿保存在本机用户偏好中。写入位置为 Clash Verge Rev 数据目录下的 `profiles/Script.js`，仅接受原始默认模板和未被手动修改的本工具脚本。同目录保存 .pureip-original 和 .pureip-last。自定义模板请手动合并预览规则。全局脚本影响所有订阅，切换订阅时请检查同名出口。
- 连接列表按刷新时刻读取，不上传。点击出口检测时，通过混合端口访问 ipify 获取当前测试请求的公网 IP，交给 [IPNet.Coffee](https://ipnet.coffee/en/api/docs) 查询评分。请遵守服务条款，免费接口限个人测试等非商业用途。分数仅供参考，其他应用和域名的出口可能不同。
- 在 macOS 27.0.1、Clash Verge Rev 2.4.7、Mihomo v1.19.21 验证了本地读取、规则加载和独立监听端口。普通权限隔离内核出现过 process not found，应用路径分流依赖内核成功识别进程。请以实际命中记录为准。

## 测试

```sh
mkdir -p build
swiftc Core.swift Tests.swift -o build/tests
build/tests
# 可选，额外只读检查本机运行中的 Clash 和脚本模板
build/tests --live
```
