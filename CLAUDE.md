# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.
Guidance for coding agents working in this repository. `CLAUDE.md` is a near-duplicate of this file (for Claude Code) — keep the two in sync when changing guidance.

## What this is

Burnrate is a macOS menu bar app (SwiftUI + AppKit, `NSStatusItem`) that shows Claude Code and Codex usage. Claude data comes from local credentials/logs plus an undocumented Anthropic endpoint; Codex data comes from the local `codex app-server` protocol. No backend; everything runs client-side.

## Build & run

```bash
# Release build (matches what Homebrew ships)
xcodebuild -scheme Burnrate -configuration Release -derivedDataPath build/release build

# Install/replace the running app
cp -R build/release/Build/Products/Release/Burnrate.app /Applications/
open /Applications/Burnrate.app
```

- No test target exists (`xcodebuild -list` shows only the `Burnrate` scheme). Verify changes by building and running the app manually.
- The app the user actually runs is the Release build at `/Applications/Burnrate.app` — after changes meant for real use, rebuild Release and copy it over as above.

## Toolchain quirks (easy to get wrong)

- **Default actor isolation is MainActor** (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES` in `project.pbxproj`). New types/functions are MainActor unless explicitly marked `nonisolated`. Services called from background contexts (e.g. `LogService.log`) must opt out explicitly — see `LogService` for the pattern.
- Deployment target is macOS 15.7; sandbox is intentionally disabled (see below).
- One SPM dependency only: Alamofire (`UsageAPIService`, `GLMUsageService`, `UpdateService`). Do not add network calls through other means.

## Versioning

- `CURRENT_PROJECT_VERSION` (build number, currently 56) — bump on every commit that changes app code. Appears twice in `project.pbxproj` (Debug + Release); keep in sync.
- `MARKETING_VERSION` (currently 1.0.16) — user-controlled; do not bump unless asked.

## Architecture

Single-target app. Data flows one way: `AppDelegate` drives polling → `UsageViewModel` (main `ObservableObject`) fetches via services and republishes `@Published` state → SwiftUI views and the status item read from it. All I/O lives in `Services/`; ViewModels never touch Keychain/network/filesystem directly.

```
Burnrate/
├── BurnrateApp.swift            # @main
├── AppDelegate.swift            # NSStatusItem, NSPopover, polling/timers, wake + display-sleep observers
├── Models/                      # UsageResponse (defensive API parser), UsagePace (projection), CodexUsage, GLMUsage, AccountInfo, TokenUsage, AppRelease, LogEntry
├── MenuBar/
│   ├── MenuBarStatus.swift      # what the status item shows, no drawing; also feeds the Settings preview
│   ├── MenuBarRenderer.swift    # draws it (gauge image + attributed title) and MenuBarPreview
│   ├── PopoverPresenter.swift   # shared NSPopover wrapper for the usage and network icons
│   └── NetworkStatusItemController.swift # separate Wi-Fi / LAN icon and its card
├── Services/
│   ├── KeychainService.swift    # reads "Claude Code-credentials" via /usr/bin/security (see below)
│   ├── CredentialsCache.swift   # last-known-good credentials
│   ├── UsageAPIService.swift    # GET https://api.anthropic.com/api/oauth/usage
│   ├── CodexUsageService.swift  # account/rateLimits/read + account/read over codex app-server stdio
│   ├── CodexUsageCache.swift    # last-known-good Codex snapshot
│   ├── GLMUsageService.swift    # z.ai monitor API (quota/limit + model-usage) using opencode's saved key
│   ├── GLMUsageCache.swift      # last-known-good GLM snapshot
│   ├── AccountService.swift     # parses ~/.claude.json
│   ├── JournalService.swift     # parses ~/.claude/projects/**/*.jsonl for today's tokens
│   ├── ClaudeSettingsService.swift # reads AND writes ~/.claude/settings.json (co-authored-by toggle)
│   ├── CaffeinateService.swift  # keep-awake via IOKit power assertion (no caffeinate subprocess)
│   ├── LogService.swift         # in-app activity log → os.Logger + ~/Library/Logs/Burnrate/ daily files
│   ├── NetworkMonitorService.swift # current connection, IP, interface byte counters
│   ├── NetworkSpeedMonitor.swift # 1 s speed samples for the last minute, while a network icon is shown; views only update while the card or popover is open
│   ├── ClaudeActivityMonitor.swift # FSEvents on ~/.claude/projects: tells when Claude Code is working
│   ├── UpdateService.swift      # latest GitHub release, and installing it with the bundled install.sh
│   ├── NotificationService.swift
│   └── UsageCache.swift         # UserDefaults persistence of last successful fetch
├── ViewModels/                  # UsageViewModel (refresh, notifications), ProviderUsage (one shape for every AI), RunOutAlertTracker, LiveRefreshPolicy, UpdateController, AppSettings (UserDefaults-backed singleton)
├── Views/
│   ├── UsagePopover.swift + Popover/   # +Header/+Footer extensions, UsageGauge, UsageWindowRow, PopoverNotice, UpdateNotice
│   ├── Network/                 # NetworkCard (separate icon), NetworkSection (inside the usage popover when the icon is inline), SpeedGraph
│   └── SettingsView.swift + Settings/  # sidebar window: AI, Display, Alerts, General, Claude Code, Diagnostics, About
└── Utilities/                   # Theme (colors, icons), PaceText, TimeFormatter, LaunchAtLogin
```

## Key mechanics

- **Keychain reads** (`KeychainService`): shells out to `/usr/bin/security` instead of in-process `SecItemCopyMatching` — Apple's binary is already in the item's ACL, so the user isn't re-prompted. Cache-first: only live-read when no cached credentials exist. Never consume or write back the refresh token — it's single-use and would invalidate the CLI's copy.
- **401 handling**: decided by the live `/usage` response, never by locally computed `expiresAt` — cache-sourced credentials may be stale, so `UsageViewModel.refresh()` retries with a live Keychain read before declaring re-login needed. A token past its own `expiresAt` skips the network call entirely.
- **Polling** (`AppDelegate.poll()`): refreshes enabled providers concurrently, then reschedules — normal interval from settings, or 10-minute backoff on Claude HTTP 429 (honor `Retry-After` when present). Arms a one-shot `resetTimer` for the soonest reset. Polls are skipped while the display is asleep (`CGDisplayIsAsleep`) and run once on wake.
- **Live Claude usage** (`AppDelegate.claudeCodeDidWork()`): transcript writes trigger a Claude-only fetch, at most once a minute (`LiveRefreshPolicy`, which doubles the gap after a 429 and never fetches inside the back-off). Opening the popover follows the same limit. These fetches skip `JournalService.summarize()`, which is slow, and leave the regular poll's schedule alone.
- **Limit resets**: `/api/oauth/usage?cedar_ember=1` answers `ineligible_reason: "surface"` to Burnrate, because Anthropic only reports resets to its own apps. So Burnrate links to Claude's Usage page (`ClaudeLinks.usage`). Don't pose as another client to get around it.
- **In-app updates** (`UpdateController`, `UpdateService`): checks GitHub once a day, installs only when the user clicks Update. `install.sh` at the repo root is bundled as a resource and run from a temporary copy; it verifies checksum and signature, closes the app (its own parent, hence `pgrep -a`) and opens the new one. Copies in `/Applications` that Homebrew manages get the `brew` command instead.
- **One AI in focus**: `AppSettings.menuBarProvider` drives both the popover and the menu bar. The focused AI is always tracked; change it with `focus(on:)` and tracking with `setTracking(_:for:)`, never by writing the `*Enabled` flags directly. Views read `viewModel.usage(for:)`, not provider-specific fields.
- **Pace** (`UsagePace`): projects usage at the reset from the rate so far. The rate uses the time of the measurement (`measuredAt`), not now. Under 10% elapsed it makes no projection. Pace alone never turns the UI red: the alarm color, the menu bar's "out HH:mm" and run-out alerts all start at `AppSettings.notifyThreshold` ("Warn from" in Alerts), which is also where the tick on the gauge and bars sits.
- **Theme**: all colors are asset catalog sets in `Assets.xcassets/Theme` (light + dark) read through `Theme`; icons are template SVGs in `Assets.xcassets/Icons` read through `ThemeIcon`. Don't hard-code colors.
- **Codex app server**: `CodexUsageService` keeps stdin open until both async response IDs arrive — app-server treats EOF as shutdown. Burnrate never reads `~/.codex/auth.json`.
- **Debug simulation**: `AppSettings.debugSimulate` overrides displayed values via `UsageViewModel.effectiveSession`/`effectiveWeekly` — always render through `effective*`, never `session`/`weekly`.
- **Menu bar provider**: `AppSettings.menuBarProvider` selects exactly one compact status display (Claude, ChatGPT/Codex, or GLM). Never append multiple providers to the status title.
- **GLM (z.ai)**: `GLMUsageService` borrows the coding-plan API key read-only from `~/.local/share/opencode/auth.json` (provider ids `zai-coding-plan`, `zai`, …; never written back). The monitor API expects the raw key in `Authorization` — no `Bearer` prefix. Limit windows are encoded as `unit` (3 = hours, 6 = months) + `number`; limits are sorted soonest-reset first so `glmLimits.first` is the session window (same convention as Codex). Off by default (`glmEnabled`) since most installs have no opencode z.ai entry.
- **Run-out alerts** (`RunOutAlertTracker`): sent once every fetch over at least 4 minutes projects a run-out at or above `notifyThreshold`, once per usage period. Reset alerts are gated by `notifyOnReset`.
- **Notification dedup**: threshold/reset alerts are keyed by the period's `resetsAt` truncated to the minute (`notifiedSessionPeriod`/`notifiedWeeklyPeriod`) — one alert per usage period regardless of poll frequency.
- **App Sandbox is disabled** (`ENABLE_APP_SANDBOX = NO`) — required to read Claude Code's Keychain item and `~/.claude/`. Intentional; blocks App Store distribution. Don't re-enable.

## Data sources

1. Keychain generic-password service `"Claude Code-credentials"` → OAuth access token (JSON: `claudeAiOauth.accessToken`, `.refreshToken`, `.expiresAt` epoch ms).
2. `GET https://api.anthropic.com/api/oauth/usage` (header `anthropic-beta: oauth-2025-04-20`) → session (5h) + weekly (7d) utilization. Undocumented endpoint — `UsageResponse` parsing is intentionally defensive about field names/shapes.
3. `~/.claude/projects/**/*.jsonl` → per-line `message.usage` tokens, summed for today (`JournalService`).
4. `~/.claude.json` → account email/plan (`AccountService`).
5. `~/.claude/settings.json` → read **and written** for the co-authored-by toggle (`ClaudeSettingsService`, Claude Code pane). Every other key in the file, incl. `autoMode`, must be preserved on write.
6. Local `codex app-server --stdio` → Codex account, plan, usage windows, resets.
7. `~/.local/share/opencode/auth.json` → z.ai GLM Coding Plan key, then `GET https://api.z.ai/api/monitor/usage/quota/limit` (+ `model-usage` for 24h token totals per model) → credit windows (5h + monthly), plan level, resets. Undocumented monitor API.
