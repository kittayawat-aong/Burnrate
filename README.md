<p align="center">
  <img src="Burnrate/Assets.xcassets/AppIcon.appiconset/icon_256.png" width="128" alt="Burnrate app icon">
</p>

<h1 align="center">Burnrate</h1>

<p align="center">
  <b>Claude Code, Codex and GLM usage in your macOS menu bar</b><br>
  Built with AI coding agents
</p>

![Burnrate popover on pace, past the warning level, and showing Codex in light mode](screenshot/popover.png)

Burnrate shows how much of your limit is used, when it resets, and whether it will last until then.

## Features

### Usage at a glance

- **One AI at a time.** Show Claude, Codex or GLM, and switch at the bottom left of the popover. The others keep updating in the background.
- **Pace.** See whether you are on pace, or what time the limit runs out if you keep going like this.
- **Longer windows.** Weekly usage for Claude and Codex, monthly for GLM.
- **Close to live for Claude.** Usage updates about once a minute while Claude Code is working, and when you open the popover.
- **Tokens today.** Hover over the total for input, output and cache.

### Menu bar

A small gauge with your usage and the time to reset. It turns red only from the percentage you choose.

<img src="screenshot/menu-bar.png" width="568" alt="Menu bar states: Claude, Codex, GLM, weekly window, running out early, keep awake, offline and small screens">

### Alerts

Pick the percentage to be warned from (50 to 95%). It is the mark on the gauge, and it sets when things turn red. Get a notification when:

- usage will run out before the reset
- usage reaches your percentage
- a limit resets

Usage warnings are sent once per usage period.

### Wi-Fi / LAN

Optional. See your connection, live download and upload speed, the last 60 seconds as a graph, and your IP address. Use a separate icon with its own card, or put it next to the usage and get everything in one popover.

<img src="screenshot/network.png" width="744" alt="Network card on its own, and as part of the main popover">

### More

- **Keep awake.** Stop the Mac from sleeping for 30 minutes to 4 hours, or until you turn it off.
- **Always something to show.** The last values stay on screen when you are offline or rate limited, marked as old.
- **Checks when it matters.** Refreshes when the display wakes and right when a limit resets.
- **Limit resets.** When usage is high, a button opens Claude's Usage page, where you can see and use your resets.
- **Updates in the app.** Burnrate looks for a new version once a day. Click **Update** and it installs and reopens by itself.
- **Light and dark.** Follows your system appearance.

## Requirements

- macOS 15.7 or later
- At least one of these, signed in:
  - [Claude Code](https://claude.ai/code)
  - Codex
  - opencode with a z.ai GLM Coding Plan key

## Installation

### One command

```bash
curl -fsSL https://raw.githubusercontent.com/kittayawat-aong/Burnrate/main/install.sh | bash
```

Downloads the latest release, checks its checksum and signature, installs it to `/Applications` and opens it. From 1.0.16 on, Burnrate updates from inside the app; on older versions, run this again to update. Needs a Mac with Apple silicon.

To install somewhere else, put `BURNRATE_DIR=~/Applications` right before `bash`.

### Homebrew

To update later, use `brew update && brew upgrade --cask burnrate`.

```bash
brew tap kittayawat-aong/burnrate
brew trust kittayawat-aong/burnrate   # required for third-party taps
brew install --cask burnrate
```

**First launch — Gatekeeper quarantine**

macOS may block the app the first time when it was installed with Homebrew or downloaded in a browser. If it does, either:

- Open **System Settings → Privacy & Security** and click **Open Anyway**, or
- Run in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/Burnrate.app
```

**"Claude Code login expired"?**

Sign in again, and Burnrate picks it up by itself:

```bash
claude auth login
```

### Build from source

```bash
git clone https://github.com/kittayawat-aong/burnrate.git
cd burnrate
xcodebuild -scheme Burnrate -configuration Release -derivedDataPath build/release build
cp -R build/release/Build/Products/Release/Burnrate.app /Applications/
open /Applications/Burnrate.app
```

On first launch macOS may prompt to allow access to the `Claude Code-credentials` Keychain item — choose **Always Allow**.

> **Note:** App Sandbox is disabled so the app can read Claude Code's Keychain entry and `~/.claude/` logs. Burnrate has no server of its own. It only asks each AI's own service for your usage: `api.anthropic.com` for Claude, `api.z.ai` for GLM, and the local Codex app for Codex. It also asks GitHub once a day whether there is a new version, which you can turn off in **Settings → About**.

## How it works

1. Reads `Claude Code-credentials` from Keychain → extracts OAuth access token
2. Calls `GET https://api.anthropic.com/api/oauth/usage` to fetch session & weekly utilization
3. Parses `~/.claude/projects/**/*.jsonl` for today's token counts
4. Reads `~/.claude.json` for account info (email, plan, etc.)
5. Starts `codex app-server` locally and reads `account/rateLimits/read` plus `account/read`
6. Reads the z.ai key saved by opencode (`~/.local/share/opencode/auth.json`, never changed) and asks `api.z.ai` for GLM usage, only when GLM is tracked

Choose which AIs to track in **Settings → AI**. Codex authentication remains owned by Codex; Burnrate does not read `~/.codex/auth.json`.

## Settings

<img src="screenshot/settings-display.png" width="640" alt="Display settings with a live menu bar preview">

<img src="screenshot/settings-alerts.png" width="640" alt="Alert settings with the percentage to warn from">

| Page | Options |
|------|---------|
| AI | Which AI to show, and which others to track in the background |
| Display | What the menu bar and popover include, Wi-Fi / LAN icon, live preview |
| Alerts | Percentage to warn from, which notifications to send, test notification |
| General | Launch at login, 24-hour clock, check interval (1–30 min), keep-awake mode |
| Claude Code | Renew sign-in automatically, Co-Authored-By in commits |
| Diagnostics | Activity log, simulated usage |
| About | Version and links |

## Project layout

```
Burnrate/
├── BurnrateApp.swift
├── AppDelegate.swift          # NSStatusItem, NSPopover, polling, wake observer
├── Models/
│   ├── UsageResponse.swift    # defensive parser for /api/oauth/usage
│   ├── CodexUsage.swift       # Codex usage windows and account
│   ├── AccountInfo.swift      # ~/.claude.json account fields
│   ├── GLMUsage.swift         # GLM usage windows
│   ├── UsagePace.swift        # projects usage at the reset
│   └── TokenUsage.swift
├── Services/
│   ├── KeychainService.swift  # reads Claude Code-credentials
│   ├── UsageAPIService.swift  # OAuth usage endpoint
│   ├── CodexUsageService.swift# local codex app-server client
│   ├── CodexUsageCache.swift  # last-known-good Codex snapshot
│   ├── AccountService.swift   # parses ~/.claude.json
│   ├── JournalService.swift   # parses ~/.claude/projects/**/*.jsonl
│   ├── GLMUsageService.swift  # z.ai usage
│   ├── NetworkMonitorService.swift
│   ├── NetworkSpeedMonitor.swift
│   ├── NotificationService.swift
│   └── UsageCache.swift       # UserDefaults persistence
├── MenuBar/                   # status item drawing, popovers, Wi-Fi / LAN icon
├── ViewModels/
│   ├── UsageViewModel.swift
│   ├── ProviderUsage.swift    # one shape for every AI
│   └── AppSettings.swift
├── Views/
│   ├── UsagePopover.swift
│   ├── Network/
│   └── SettingsView.swift
└── Utilities/
    ├── Theme.swift            # colors and icons
    ├── PaceText.swift
    └── TimeFormatter.swift
```

## Notes

- The `/api/oauth/usage` endpoint and the z.ai usage endpoints are undocumented and may change without notice; the parsers are intentionally defensive about field names.
- App Sandbox must be disabled to access another app's Keychain item and `~/.claude/` — this means the app is not App Store distributable as-is.

## License

MIT
