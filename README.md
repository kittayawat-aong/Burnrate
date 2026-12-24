# 🔥 Burnrate
**Claude Code & Codex Usage Monitor for macOS** · Built with AI coding agents

A menu bar app that shows [Claude Code](https://claude.ai/code) and Codex usage at a glance — usage %, reset countdowns, account details, and Claude token breakdown.

![Burnrate popover](screenshot/SCR-20260630-bplp.png)

---

## Features

- **Menu bar** — a small gauge with usage % and time to reset for the AI you choose (Claude, Codex or GLM)
- **Pace** — tells you whether you are on pace, or when the limit will run out before it resets
- **Codex support** — reads usage windows and account details through the local Codex app server; credentials never leave Codex
- **Popover** — one AI at a time: session gauge, longer windows, today's tokens, account info; switch AI at the bottom left
- **Notifications** — when usage will run out early, crosses a threshold you set, or resets
- **Wi-Fi / LAN icon** — optional, with live speed and IP address
- **Keep awake** — stop the Mac from sleeping for a set time
- **Persists last fetch** — shows cached values on 429 / offline with a stale warning
- **Refreshes on wake** — polls immediately when the Mac wakes from sleep
- **Smart notifications** — threshold alert fires once per usage period; separate alert when session or weekly resets
- **Auto-refresh on reset** — schedules a timer to poll exactly when a period expires, not just on the regular interval
- **Settings** — choose the AI, what the menu bar and popover show, alerts, and more
- **Diagnostics** — activity log, and simulated usage for testing alerts without burning real quota

## Requirements

- macOS 13 Ventura or later
- [Claude Code](https://claude.ai/code) and/or Codex installed and signed in

## Installation

### Homebrew (recommended)

```bash
brew tap kittayawat-aong/burnrate
brew trust kittayawat-aong/burnrate   # required for third-party taps
brew install --cask burnrate
```

**First launch — Gatekeeper quarantine**

macOS blocks apps downloaded from the internet. After installing, either:

- Open **System Settings → Privacy & Security** and click **Open Anyway**, or
- Run in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/Burnrate.app
```

**Token expired after install?**

If Burnrate shows "Token expired", your Claude Code session may have lapsed. Re-authenticate with:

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

> **Note:** App Sandbox is disabled so the app can read Claude Code's Keychain entry and `~/.claude/` logs. No data leaves your machine except the usage API call to `api.anthropic.com`.

## How it works

1. Reads `Claude Code-credentials` from Keychain → extracts OAuth access token
2. Calls `GET https://api.anthropic.com/api/oauth/usage` to fetch session & weekly utilization
3. Parses `~/.claude/projects/**/*.jsonl` for today's token counts
4. Reads `~/.claude.json` for account info (email, plan, etc.)
5. Starts `codex app-server` locally and reads `account/rateLimits/read` plus `account/read`

Choose which AIs to track in **Settings → AI**. Codex authentication remains owned by Codex; Burnrate does not read `~/.codex/auth.json`.

## Settings

| Page | Options |
|------|---------|
| AI | Which AI to show, and which others to track in the background |
| Display | What the menu bar and popover include, Wi-Fi / LAN icon |
| Alerts | Usage % to warn from (also turns the display red), early run-out, resets, test notification |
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
│   └── TokenSummary.swift
├── Services/
│   ├── KeychainService.swift  # reads Claude Code-credentials
│   ├── UsageAPIService.swift  # OAuth usage endpoint
│   ├── CodexUsageService.swift# local codex app-server client
│   ├── CodexUsageCache.swift  # last-known-good Codex snapshot
│   ├── AccountService.swift   # parses ~/.claude.json
│   ├── JournalService.swift   # parses ~/.claude/projects/**/*.jsonl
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

- The `/api/oauth/usage` endpoint is undocumented and may change without notice; the response parser is intentionally defensive about field names.
- App Sandbox must be disabled to access another app's Keychain item and `~/.claude/` — this means the app is not App Store distributable as-is.

## License

MIT
