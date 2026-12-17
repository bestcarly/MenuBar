<div align="center">
<img src="Screenshots/icon.png" width="180" alt="MenuBar 应用图标">
<h1>MenuBar</h1>

**轻量的 Bartender 式 macOS 27 菜单栏收纳工具。**<br>
把不常看的图标收起来——点一下，真图标就回来。

[English](README.md) · **简体中文**

![Platform](https://img.shields.io/badge/platform-macOS-blue?style=flat-square)
![Requires](https://img.shields.io/badge/requires-macOS%2027%2B-fa4e49?style=flat-square)
![License](https://img.shields.io/github/license/bestcarly/MenuBar?style=flat-square)
![Swift](https://img.shields.io/badge/swift-6-F05138?style=flat-square&logo=swift&logoColor=white)

</div>

刘海吃掉了菜单栏的中间一段，放不下的图标会被 macOS 一声不吭地藏起来
——往往正是你此刻要用的那个。而在 macOS 27 上，菜单栏由系统进程统一绘
制，老式收纳工具依赖的技巧已经全部失效。MenuBar 走另一条路：直接驱动系
统自带的「允许在菜单栏中显示」按 App 开关。没有遮挡窗口，没有山寨图标，
没有任何东西画在你的菜单栏上面。

**收起来——菜单栏干干净净：**

![收拢状态的菜单栏](Screenshots/collapsed-detail.png)

**点一下——收起的图标全部回来，紧挨着开关排成一排：**

![展开状态的菜单栏](Screenshots/revealed-detail.png)

## 功能

- **自己选要收起什么** —— 勾选列表列出菜单栏里的所有 App，勾上的真正消失，不是遮挡
- **点一下展开** —— 收起的图标回到菜单栏，紧挨着它排成一排，不会散开，也不会被挤进刘海后面
- **真图标，完整交互** —— 左键、右键、菜单、弹窗、拖放都和原来一样，因为它们由 macOS 自己绘制
- **自动收起** —— 鼠标离开菜单栏约 10 秒后自动隐藏；有菜单或弹窗开着时会一直等你用完
- **崩溃安全** —— 正常退出会把所有图标恢复到原位；另有守护进程，即使 App 被强制退出也能把图标放回来
- **轻量** —— 原生 Swift/AppKit，零依赖，空闲 CPU 约 0.1%，不进行任何网络连接

## 工作原理

macOS 本身就有按 App 的菜单栏开关（「系统设置 › 菜单栏 › 允许在菜单栏中
显示」）。MenuBar 只是替你操作这些开关：

1. **收起** —— 把 App 的开关关掉，它的图标真正离开菜单栏。
2. **展开** —— *先*写入排序信息，再打开开关，图标因此出现在 MenuBar 自己的图标旁边，而不是散落在系统随意放置的位置。
3. **取消收起或退出** —— 把原来的位置写回去，一切归位。

过程中，如果系统弄丢了「图标属于哪个进程」的记录（比你想象的常见），
MenuBar 会顺手修好，并对着实时菜单栏核实每次改动真正生效。

<p align="center">
  <img src="Screenshots/selection.png" width="340" alt="选择要收起的图标"><br>
  <em>选择要收起的 App</em>
</p>

## 要求

| 要求 | 原因 |
| --- | --- |
| macOS 27.0 或更高 | 更早的系统菜单栏绘制方式不同，不支持 |
| 辅助功能权限 | 用于查看哪些 App 在菜单栏有图标 |
| 完全磁盘访问权限 | 这些按 App 开关存在受保护的系统偏好文件里，macOS 没有提供其他编程接口 |

完全磁盘访问是个不小的权限。App 本身很小、完全开源、不进行任何网络连
接——它拿这个权限做了什么，你可以逐行审计。

## 安装

需要 Xcode（或带 Swift 6 工具链的命令行工具）：

```sh
git clone https://github.com/bestcarly/MenuBar.git
cd MenuBar
./scripts/build-app.sh --install --run
```

构建、签名（有 Apple Development 证书就用它，否则 ad-hoc）、安装到
`/Applications` 并启动。首次启动按提示授予两个权限，勾选要收起的 App，
需要常驻的话在右键菜单里打开「开机自动启动」。

> **注意**：ad-hoc 签名下，每次重新打包 macOS 都会当成新 App，需要重新授权；使用稳定的证书签名则不会。

## 使用

- **左键点** MenuBar 图标：展开或收起
- **右键点**：选择 App、使用说明、开机自动启动、退出
- **⌘ 拖动** 图标可以像其他图标一样调整位置；它越靠右，展开时能容纳的图标越多

## 限制

- 系统自带模块（Wi-Fi、电池、时钟、控制中心）不在按 App 开关的范围里，无法管理
- 展开和收起有约一秒延迟，这是系统开关本身的延迟
- 刘海右侧空间有限：展开后如果实在放不下，macOS 会把最左边**常驻**的图标收进 `«` 溢出，刚展开的图标不受影响
- 如果断电，或者 MenuBar 和守护进程在同一时刻被强制结束，收起的图标会保持隐藏，重新打开 MenuBar 即可恢复（或在系统设置里手动打开）
- 多显示器环境未经验证

## 开发

```sh
swift test                      # 单元测试
./scripts/build-app.sh          # 构建 dist/MenuBar.app（release）
./scripts/build-app.sh --debug  # 带 --probe 诊断入口的调试构建
```

macOS 27 菜单栏内部机制的技术记录——`trackedApplications` 格式、位置键、
`MenuBarAgent` 的脾气、自愈逻辑——都在 [AGENTS.md](AGENTS.md) 里。它是写
给编程代理看的，但也是本仓库最详细的技术文档。

## 许可证

[MIT](LICENSE)
