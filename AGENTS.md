# MenuBar

macOS 27 菜单栏图标收纳工具（类似 Bartender 的精简版）。SwiftPM 工程，AppKit + 一个 SwiftUI 窗口，无第三方依赖。

## 命令

- 构建并打包：`./scripts/build-app.sh`（产物 `dist/MenuBar.app`，优先用钥匙串里的 Apple Development 证书签名，否则 ad-hoc）
- 打包后启动：`./scripts/build-app.sh --run`；安装到 `/Applications`：`./scripts/build-app.sh --install --run`
- 调试构建（带 `--probe`，见下）：`./scripts/build-app.sh --debug`
- 单元测试：`swift test`
- 调试日志：`open dist/MenuBar.app --env MENUBAR_DEBUG=1 --stderr /tmp/menubar.log`

必须用 `open` 启动才能测试：权限（辅助功能、完全磁盘访问）记在 MenuBar.app 自己头上，
从终端直接运行二进制时权限算终端的，终端没有完全磁盘访问权限就读不到系统偏好。
证书签名的构建重新打包后权限不丢，ad-hoc 签名每次重新打包都要重新授权。

## 工作原理（macOS 27）

macOS 27 的状态栏图标全部由系统进程 `MenuBarAgent` 绘制，图标没有各自的窗口，
“用超宽状态项把图标挤出屏幕”的老办法失效。本工具用系统自己的开关：
“系统设置 › 菜单栏 › 允许在菜单栏中显示”。关掉某个 App 的开关，它的图标立刻从菜单栏消失；打开就回来。
被关掉的图标在 AX 树里也消失，没有办法“隐藏着点击”，所以展示方式只能是把开关打开、让真图标回到菜单栏。

### 开关（`AllowList` / `TrackedApps`）

- 存在 `~/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter.plist`
  的 `trackedApplications` 里，读写需要完全磁盘访问权限。
- 它是一个二进制 plist，内容是“键、值交替排列的数组”：
  键 `{bundle: {_0: "<bundle id>"}}` 或 `{adhocBinary: {_0: {relative: "file:///…"}}}`，
  值 `{location, menuItemLocations: [...], isAllowed}`。
- 写入：`defaults export <域路径> -` → 修改 → `defaults import <域路径> -` 整域导回。agent 0.1–0.4 秒内响应。
  agent 听到时会在系统日志里记一行 `Preferences: changed 'trackedApplications'`（排查时很有用）。
- **`menuItemLocations` 决定开关管得到谁。** agent 只把开关的变化应用到这个列表里列出的进程的图标上。
  每当同一个 App 的另一份拷贝（比如 Xcode 的调试构建）注册图标，agent 会用新拷贝的位置**替换**整个列表，
  之前在跑的那份拷贝从此不受开关实时控制，只有 agent 重启时才按开关的值重新创建图标。
  LiveDesk 就是这样：`/Applications` 里的在运行，列表里却只有 DerivedData 的路径。
  修复办法是把图标所属进程补进列表（`TrackedApps.addOwners`），补进去 agent 立刻生效，不需要翻转开关。
- agent 给进程归档用两种名字之一：bundle id，或可执行文件的 file URL（路径要 `realpath`，`/tmp` 是 `/private/tmp`）。
  规律大致是 `/Applications` 里的用 bundle id、别处的用路径，但没有完全确认，所以补的时候两种都写。

### 位置（`ItemPositions`）

- 存在 `~/Library/Group Containers/com.apple.MenuBar/Library/Preferences/com.apple.MenuBar.plist`
  的 `TrailingItemPreferredPositions`：`status:<owner>::<autosave 名>` → 数字。
  数字只当排序键用，越大越靠左。owner 是 bundle id，或按路径归档的进程的可执行文件名。
- 对正在菜单栏上的图标，写位置无效；图标**重新加入菜单栏时**（开关从关到开）才采用。所以位置要在开开关之前写。
- App 自己在偏好里设了 `NSStatusItem Preferred Position <名>` 的图标（本工具的 toggle、Raycast）在这个字典里没有条目，
  agent 用 App 给的数字；一旦字典里有了条目（用户 ⌘ 拖过，或者我们写了），以字典为准。
- 展开时把收起的图标排到 toggle 左边紧挨着（`toggle 的数字 + 0.001 × n`）：
  这样放不下时系统收进 `«` 的是最左边那些常驻图标，而不是刚展开的。
- 原位置存在本 App 的 `savedPositions` 里，取消收起或退出时写回（要求图标当时不在菜单栏上，所以退出时先收起再放出）。

### 同步与自愈（`AllowListSync`）

每次同步：读列表 → 写位置 → 写开关（收起方向顺手补全图标所属进程）→ 轮询 AX 确认菜单栏跟上（最多 2.5 秒）。
没跟上的 App 依次处理：

1. 列表里完全没有它的进程 → 补进去（不闪）。
2. 这次翻转的开关**没有任何一个** App 响应 → 判定 agent “聋了”，发 SIGTERM 重启它（launchd 一秒内拉起，所有图标重绘一次）。
   同一个 App 只为它重启一次，15 秒内最多重启一次。只要有别的 App 响应了，就说明 agent 听得到，不重启。
3. 还不行 → 把进程的两种名字都补进列表。
4. 仍然不行 → 记入 `unresponsiveApps`，之后不再为它等待或重启，直到它哪次自己跟上。

`MenuBarAgent` 确实会聋（不响应偏好变化，原因不明，重启即好），但很少见。
之前的版本把“没跟上”一律当成聋，遇到 LiveDesk 那种情况每次点击都重启 agent，整条菜单栏狂闪。不要退回那种写法。

### 其他

- `Watchdog`：App 启动后用同一个可执行文件起一个子进程（`--watchdog <pid>`），App 进程消失后它把图标放出来再退出。
  正常退出时 App 已经放过了，它什么都不用写。它忽略 SIGTERM，被杀后 App 会重新起一个。
  两个进程被同时 `kill -9`、或者断电，图标会保持隐藏，下次启动 MenuBar 会重新接管。
- 展开后，鼠标离开菜单栏且收起的 App 没有**新出现的**高层窗口（菜单、弹窗）满 10 秒自动收起。
  “新出现”很重要：Alcove 这类 App 常驻一个高层窗口，按“有高层窗口”判断会永远不收起。
- 开关关掉时，已经打开的菜单和弹窗不会被关闭，只是图标没了。
- `tuckedApps`（UserDefaults）记录用户勾选的 App。只动这些 App，用户自己在系统设置里关掉的不碰。
- 系统自带模块（Wi-Fi、电池等）不在允许列表里，不能管理。

## 调试办法

终端读不了那两个偏好域。调试构建带一个 `--probe` 入口，用 App 的权限跑 `/usr/bin/defaults`，只能访问这两个域：

```
open -n -W dist/MenuBar.app --args --probe <输出文件> <输入文件或 -> export @switches -
open -n -W dist/MenuBar.app --args --probe <输出文件> <输入文件> import @positions -
```

导出的是 XML plist，用 Python 的 `plistlib` 改完再导回即可（`trackedApplications` 要再解一层二进制 plist）。
测试用一个临时的状态栏小 App 当靶子，别拿用户的真实图标反复试；测完把它在两个域里留下的条目删掉。
注意：从 IDE 的终端里直接运行带状态栏图标的二进制，会在允许列表里留下一条挂在 IDE 名下的记录。

看菜单栏实际状态用 AX：`MenuBarAgent` 的每个窗口（每个显示器一个）的每个 `AXGroup` 子节点是一个图标，
它的第一个子元素属于图标所属进程（`AXUIElementGetPid`）。被系统收进 `«` 的图标仍在树里。

## 注意

- 状态项的点击经 `MenuBarAgent` 转发，`NSApp.currentEvent` 不带修饰键，要并上 `NSEvent.modifierFlags`。
- 右键菜单用 `NSMenu.popUp(positioning:at:in:)`。`statusItem.menu = menu; button.performClick(nil)` 在 macOS 27 上不可靠。
- 不要在主队列的 block 里直接调 `NSApp.terminate`：退出流程会用嵌套 run loop 等待恢复完成，主队列被外层 block 占着就死锁。
- 整域导回会覆盖导出之后别人对该域的修改，所以导出到导回之间不要插入耗时操作。
- 不要绕过 `defaults` 直接写 plist 文件：cfprefsd 不知道，之后它和文件、agent 三方不一致。
- `NSWorkspace.didLaunchApplicationNotification` 对 LSUIElement 的 App 不发。
- 没在外接显示器上验证过。

## Git 提交规范

- 提交信息中**不要**添加 `Co-Authored-By: Devin` 或 `Generated with [Devin]` 等任何 AI/工具署名尾行（用户明确要求）。
