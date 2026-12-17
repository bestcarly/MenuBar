<div align="center">
<img src="Screenshots/icon.png" width="180" alt="MenuBar app icon">
<h1>MenuBar</h1>

**A lightweight Bartender-style menu bar organizer for macOS 27.**<br>
Tuck away the icons you rarely look at — one click brings the real ones back.

**English** · [简体中文](README.zh-CN.md)

![Platform](https://img.shields.io/badge/platform-macOS-blue?style=flat-square)
![Requires](https://img.shields.io/badge/requires-macOS%2027%2B-fa4e49?style=flat-square)
![License](https://img.shields.io/github/license/bestcarly/MenuBar?style=flat-square)
![Swift](https://img.shields.io/badge/swift-6-F05138?style=flat-square&logo=swift&logoColor=white)

</div>

The notch eats the middle of your menu bar, and whatever doesn't fit is silently
hidden by macOS — usually the exact icon you need. On macOS 27 the menu bar is
drawn by a system process, so the tricks classic organizers relied on no longer
work. MenuBar takes a different route: it drives the system's own per-app
*"Allow in the Menu Bar"* switches. No overlays, no fake icons, nothing drawn on
top of your menu bar.

**Collapsed — the bar stays clean:**

![Collapsed menu bar](Screenshots/collapsed-detail.png)

**Revealed — one click, and everything is back, right next to the toggle:**

![Revealed menu bar](Screenshots/revealed-detail.png)

## Features

- **Pick what to hide** — a checklist of every app in your menu bar; checked apps genuinely disappear, not covered up
- **One click to reveal** — hidden icons return grouped right next to the toggle, not scattered or lost behind the notch
- **Real icons, fully interactive** — menus, popovers, right-click and drag-and-drop all work, because macOS itself renders them
- **Automatic rehide** — 10 seconds after your mouse leaves the menu bar; waits patiently while a menu or popover is open
- **Crash-safe** — quitting restores every icon to its original position, and a watchdog process restores them even if the app is force-quit
- **Lightweight** — native Swift/AppKit, zero dependencies, ~0.1% CPU idle, and no network access of any kind

## How it works

macOS already ships per-app menu bar switches (*System Settings → Menu Bar →
"Allow in the Menu Bar"*). MenuBar operates those switches on your behalf:

1. **Tucking away** — the app's switch is flipped off; its icons genuinely leave the menu bar.
2. **Revealing** — ordering information is written *first*, then the switches flip on, so the icons reappear grouped next to MenuBar's own toggle instead of wherever macOS would drop them.
3. **Untucking or quitting** — the original positions are written back, so everything lands exactly where it used to be.

Along the way MenuBar repairs the system's bookkeeping when macOS loses track of
which process owns an icon (more common than you'd think), and verifies against
the live menu bar that every change actually took effect.

<p align="center">
  <img src="Screenshots/selection.png" width="340" alt="Choosing which icons to tuck away"><br>
  <em>Choose which apps to tuck away</em>
</p>

## Requirements

| Requirement | Why it's needed |
| --- | --- |
| macOS 27.0 or later | Older versions draw the menu bar differently; not supported |
| Accessibility permission | To see which apps currently have icons in the menu bar |
| Full Disk Access | The per-app switches live in a protected system preferences file — macOS offers no other way to flip them programmatically |

Full Disk Access is a significant permission. The app is small, fully open
source, and makes no network connections — you can audit exactly what it does
with it.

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
On first launch, grant the two permissions when prompted, pick the apps you
want to tuck away, and optionally enable launch at login from the right-click
menu.

> **Note:** with an ad-hoc signature, macOS treats every rebuild as a new app
> and you will have to re-grant permissions. A stable certificate avoids that.

## Usage

- **Left-click** the MenuBar icon — reveal or hide your tucked icons
- **Right-click** — choose apps, in-app help, launch at login, quit
- **⌘-drag** the icon to reposition it like any other menu bar item; the farther right it sits, the more revealed icons fit before macOS starts overflowing them

## Limitations

- Apple's own modules (Wi-Fi, battery, clock, Control Center) are not part of the per-app switch system and can't be managed
- Revealing and hiding take about a second — that's the system switch itself, not the app
- Space right of the notch is finite: if everything doesn't fit when revealed, macOS pushes your leftmost *permanent* icons into the `«` overflow — the just-revealed icons stay visible
- If the Mac loses power, or MenuBar and its watchdog are force-quit at exactly the same time, tucked icons stay hidden until you launch MenuBar again (or re-enable the apps in System Settings)
- The user interface is currently in Simplified Chinese
- Multi-display setups have not been tested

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
