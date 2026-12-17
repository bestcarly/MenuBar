# MenuBar

**A lightweight Bartender-style organizer for the macOS 27 menu bar.**

Tuck away the menu bar icons you rarely look at. One click brings them back —
the real icons, fully interactive — and they quietly hide themselves again when
you're done. Built for notched MacBooks, where menu bar space is scarce and the
tricks classic organizers relied on no longer work.

[中文说明](#中文说明)

**Collapsed — the menu bar stays clean:**

![Collapsed menu bar](Screenshots/collapsed-detail.png)

**Revealed — one click, and the tucked-away icons are back, right next to the toggle:**

![Revealed menu bar](Screenshots/revealed-detail.png)

## The problem

The notch eats the middle of your menu bar. Whatever doesn't fit to its right is
silently hidden by macOS — usually the exact icon you need at that moment.

On top of that, macOS 27 moved all menu bar items into a system process that
draws them itself. The wide-spacer and window-shuffling tricks that older
menu bar organizers were built on simply don't work anymore.

## What MenuBar does

- **You choose what to hide.** A checklist shows every app living in your menu
  bar. Checked apps disappear from the bar — genuinely off, not covered up.
- **One click to reveal.** Click the MenuBar icon and the hidden icons come
  back, grouped immediately next to it instead of scattered or lost behind the
  notch.
- **They're the real icons.** Rendered by macOS itself, so everything works as
  usual: left/right click, menus, popovers, drag-and-drop.
- **They hide themselves.** Ten seconds after your mouse leaves the menu bar,
  they're tucked away again. An open menu or popover keeps them visible for as
  long as you're using it.
- **Crash-safe.** Quitting MenuBar restores every icon to its original position.
  A watchdog process puts your icons back even if MenuBar is force-quit or
  crashes.

## How it works

macOS already has a per-app switch for this: *System Settings → Menu Bar →
"Allow in the Menu Bar"*. MenuBar drives those switches on your behalf.

When you reveal icons, MenuBar first writes ordering information so the icons
reappear grouped next to its own toggle, then flips the switches. When you hide
them — or when you untuck an app for good — it writes the original positions
back. It also repairs the system's bookkeeping when macOS loses track of which
process owns an icon (this happens more often than you'd think), and watches the
menu bar to confirm every change actually took effect.

There is no overlay window, no fake copy of your icons, nothing drawn on top of
the menu bar. What you click is the real thing, because it *is* the real thing.

<p align="center">
  <img src="Screenshots/selection.png" width="340" alt="Choosing which icons to tuck away">
</p>

## Requirements

- **macOS 27.0 or later.** Older macOS versions draw the menu bar differently
  and are not supported.
- **Accessibility permission** — so MenuBar can see which apps currently have
  icons in the menu bar.
- **Full Disk Access** — the per-app "Allow in the Menu Bar" switches live in a
  protected system preferences file, and macOS offers no other way to flip them
  programmatically. This is a significant permission to hand out; the app is
  small, fully open source, and makes **no network connections of any kind**, so
  you can audit exactly what it does with it.

## Installation

Building from source requires Xcode (or the Command Line Tools with a Swift 6
toolchain):

```sh
git clone https://github.com/bestcarly/MenuBar.git
cd MenuBar
./scripts/build-app.sh --install --run
```

This builds the app, signs it with your Apple Development certificate if one is
present (ad-hoc otherwise), installs it to `/Applications`, and launches it.

On first launch, grant the two permissions when prompted, then pick the apps you
want to tuck away. Enable "Launch at login" from the right-click menu if you
want it always on.

Note: with an ad-hoc signature, macOS treats every rebuild as a new app and you
will have to re-grant permissions. Signing with a stable certificate avoids
that.

## Usage

- **Left-click** the MenuBar icon — reveal or hide your tucked icons.
- **Right-click** — choose apps, read the in-app help, toggle launch at login,
  quit.
- **⌘-drag** the MenuBar icon to reposition it like any other menu bar item.
  The farther right it sits, the more revealed icons fit before macOS starts
  overflowing things.

## Limitations

- Apple's own modules — Wi-Fi, battery, clock, Control Center — are not part of
  the per-app switch system and can't be managed. Only third-party apps.
- Revealing or hiding takes about a second. That latency is the system switch
  itself, not the app.
- Space right of the notch is finite. If everything doesn't fit when revealed,
  macOS pushes your leftmost *permanent* icons into the `«` overflow — the
  just-revealed icons stay visible.
- If the Mac loses power, or MenuBar and its watchdog are force-quit at exactly
  the same time, tucked icons stay hidden until you launch MenuBar again (or
  re-enable the apps in System Settings).
- The user interface is currently in Simplified Chinese.
- Multi-display setups have not been tested.

## Development

```sh
swift test                      # unit tests
./scripts/build-app.sh          # build dist/MenuBar.app (release)
./scripts/build-app.sh --debug  # debug build with the --probe diagnostics entry
```

The technical write-up of how macOS 27's menu bar works internally — the
`trackedApplications` format, position keys, `MenuBarAgent` quirks, and the
recovery logic — lives in [AGENTS.md](AGENTS.md). It's written for coding
agents, but it's the most detailed documentation in this repo.

## License

[MIT](LICENSE)

---

## 中文说明

**一个轻量的 Bartender 式 macOS 27 菜单栏收纳工具。**

把不常看的菜单栏图标收起来。点一下，它们就回来——是真的图标，可以正常
交互——用完又会自己悄悄收回去。为刘海屏 MacBook 而生：刘海右侧的空间寸土
寸金，而老式收纳工具依赖的技巧在新系统上已经全部失效。

### 解决的问题

刘海吃掉了菜单栏的中间一段。右侧放不下的图标，macOS 会一声不吭地藏起来
——往往正是你此刻要用的那个。

而且 macOS 27 把菜单栏图标全部交给系统进程统一绘制，老式菜单栏工具依赖的
超宽占位、窗口移位等技巧都已经失效。

### 功能

- **自己选要收起什么。** 勾选列表里列出了菜单栏里的所有 App，勾上的从菜单
  栏真正消失，不是遮挡。
- **点一下展开。** 点击 MenuBar 图标，收起的图标回到菜单栏，紧挨着它排成
  一排，不会散开，也不会被挤进刘海后面。
- **是真图标。** 由 macOS 自己绘制，左键、右键、菜单、弹窗、拖放都和原来
  一样。
- **自动收起。** 鼠标离开菜单栏约 10 秒后自动隐藏；有菜单或弹窗开着时会
  一直等，直到你用完。
- **崩溃安全。** 正常退出会把所有图标恢复到原来的位置；另有守护进程，即使
  MenuBar 被强制退出或崩溃，图标也能放回来。

### 工作原理

macOS 本身就有按 App 的开关：「系统设置 › 菜单栏 › 允许在菜单栏中显示」。
MenuBar 只是替你操作这些开关。

展开时，MenuBar 先写入排序信息，让图标出现在它自己图标旁边，然后再打开开
关；收起某个 App 或取消收起时，再把原来的位置写回去。系统偶尔会弄丢"图标
属于哪个进程"的记录（比你想象的常见），MenuBar 会顺手修好，并盯着菜单栏
确认每次改动真正生效。

没有遮挡窗口，没有山寨图标，没有任何东西画在菜单栏上面。你点到的就是真
图标，因为它本来就是真的。

### 要求

- **macOS 27.0 或更高。** 更早的系统菜单栏绘制方式不同，不支持。
- **辅助功能权限** —— 用于查看哪些 App 在菜单栏有图标。
- **完全磁盘访问权限** —— 这些按 App 的开关存在受保护的系统偏好文件里，
  macOS 没有提供别的编程接口。这个权限不小；App 本身很小、完全开源、
  **不进行任何网络连接**，它拿这个权限做了什么，你可以逐行审计。

### 安装

需要 Xcode（或带 Swift 6 工具链的命令行工具）：

```sh
git clone https://github.com/bestcarly/MenuBar.git
cd MenuBar
./scripts/build-app.sh --install --run
```

构建、签名（有 Apple Development 证书就用它，否则 ad-hoc）、安装到
`/Applications` 并启动。首次启动按提示授予两个权限，然后勾选要收起的
App。需要常驻的话，在右键菜单里打开「开机自动启动」。

注意：ad-hoc 签名下，每次重新打包 macOS 都会当成新 App，需要重新授权；
使用稳定的证书签名则不会。

### 使用

- **左键点** MenuBar 图标：展开或收起。
- **右键点**：选择 App、使用说明、开机自动启动、退出。
- **⌘ 拖动** MenuBar 图标可以像其他图标一样调整位置。它越靠右，展开时
  能容纳的图标越多。

### 限制

- 系统自带模块（Wi-Fi、电池、时钟、控制中心）不在按 App 开关的范围里，
  无法管理，只能管第三方 App。
- 展开和收起有约一秒延迟，这是系统开关本身的延迟。
- 刘海右侧空间有限。展开后如果实在放不下，macOS 会把最左边**常驻**的图标
  收进 `«` 溢出，刚展开的图标不受影响。
- 如果断电，或者 MenuBar 和守护进程在同一时刻被强制结束，收起的图标会
  保持隐藏，重新打开 MenuBar 即可恢复（或在系统设置里手动打开）。
- 多显示器环境未经验证。

### 开发

```sh
swift test                      # 单元测试
./scripts/build-app.sh          # 构建 dist/MenuBar.app（release）
./scripts/build-app.sh --debug  # 带 --probe 诊断入口的调试构建
```

macOS 27 菜单栏内部机制的技术记录——`trackedApplications` 格式、位置键、
`MenuBarAgent` 的脾气、自愈逻辑——都在 [AGENTS.md](AGENTS.md) 里。它是写
给编程代理看的，但也是本仓库最详细的技术文档。

### 许可证

[MIT](LICENSE)
