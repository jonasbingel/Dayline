# Dayline

A tiny native macOS day line in the spirit of [daybar.io](https://www.daybar.io). A thin, always-on-top line at the edge of your screen shows today's events from Apple Calendar as coloured pills, with a red now-line. Widen it and the pills show their titles and times. Optionally the current or next event also appears in the menu bar.

## Features

- **Apple Calendar (EventKit):** every account set up in Calendar.app (iCloud, Google, Exchange, …). Pick the calendars shown in *Settings › Calendar*. Calendars you add later are on by default.
- **Thin by default:** a 22 pt line with rounded pills in each calendar's colour. Drag its inner edge to change the width (the cursor turns into ↔). From 60 pt on, pills show title and time ("ETH hours 11:45–14:15"). Drag its top or bottom end to change the height.
- **Past events fade**, a **red now-line** with a dot moves every minute, overlapping events sit side by side.
- **Hover** a pill for a card with the full title and time. **Double-click** opens Calendar. **Right-click** (or control-click) the line for the same menu as the menu bar icon: Settings, Hide Line, Position and more, also when a menu bar manager hides the icon.
- **Move it anywhere:** drag the line, also to another display. Drop it near a screen edge to dock it there, anywhere else to leave it floating. It keeps its height and vertical position either way.
- **Edit events by dragging (optional,** *Settings › General › Editing*, off by default**):** drag a pill to move its event, or its top or bottom edge to change its length (the cursor shows ✋ or ↕). Times snap to 5, 10, 15 or 30 minutes and the hover card shows the new time while you drag. Repeating events ask whether to change only this event or all future ones. Events with attendees ask before saving, because your calendar server may notify them (EventKit can't choose); for invitations you didn't organize, the dialog warns that the change may only apply to your copy. Events from read-only calendars, and events that start before or end after the shown range, stay put. With editing on, drag empty space to move the line.
- **Appearance:** light grey background with adjustable opacity, optional **Liquid Glass** (macOS 26+, a blur material on older systems). With glass, the pills turn translucent too, following the opacity.
- **Reminders** (*Settings › Reminders*): a ring around an event 1–15 min before it starts or ends (yellow by default; pick a preset, type a hex code or use the colour picker), and a flash of the line when an event begins or finishes. All visual, inside the line, no notifications.
- **Hide Line** from the menu bar for 10 minutes, 1 hour, until the end of the current event, until the end of the day, or indefinitely (also **⌃⌥⌘B**).
- **Menu bar text (optional):** `Standup · 23 min left` during an event, otherwise `Lunch in 1 h 5 min`.
- **Day range** with editable start and end times (default 07:00–22:00). Events outside it, and the current time, widen the range so nothing is cut off.
- **Launch at Login.**

Ignored events: all-day events, events of 24 hours or more (Calendar.app shows those as all-day too), cancelled events and events you declined.

## Install

Dayline runs on Macs with Apple silicon (M1 or newer) and macOS 14 or later. Each release ships `Dayline-<version>.zip`. It unpacks to a folder `Dayline` with the ready-to-use `Dayline.app` and `How to open Dayline.txt`, a short install guide for people who don't read this README.

### On your own Mac (also after reinstalling macOS)

Download the zip with the GitHub CLI and unpack it into `/Applications`:

```bash
gh release download v0.4 -R jonasbingel/Dayline -p 'Dayline-*.zip' -D ~/Downloads
```

```bash
pkill -x Dayline; ditto -x -k ~/Downloads/Dayline-0.4.zip ~/Downloads && ditto ~/Downloads/Dayline/Dayline.app /Applications/Dayline.app
```

`pkill` first quits a running Dayline: `ditto` overwrites the app in place, and opening that same path while the old copy still runs would only bring the old copy forward. Then open Dayline from `/Applications`, allow calendar access, and turn on *Settings › General › Launch at Login*. Files that `gh` downloads aren't quarantined, so macOS opens the app without a Gatekeeper warning. If you download the zip in a browser instead, you get the same one-time "Not Opened" dialog as described for friends below.

### Sending it to a friend

1. Send them `Dayline-0.4.zip`. The repository is private, so either send the file directly (AirDrop, mail, cloud drive) or add them as a collaborator.
2. They double-click the zip and drag `Dayline.app` into *Applications*. Safari usually unpacks the zip by itself (setting *Open "safe" files after downloading*), so they may find `Dayline.app` in *Downloads* straight away.
3. On first launch macOS says "“Dayline” Not Opened … Apple could not verify…", because the app isn't notarized by Apple (see ADR-22). They click *Done* (not *Move to Trash*), then go to *System Settings › Privacy & Security*, scroll to "“Dayline” was blocked…", click *Open Anyway* and confirm with their password or Touch ID. This is only needed once per downloaded version.

   In Terminal this does the same:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Dayline.app
   ```

### Updating

Drag the new `Dayline.app` into `/Applications`, replace the old one, and open it. A running older Dayline quits by itself when the new one starts (ADR-25), so you never end up with two lines. If Finder says the app is in use, quit Dayline first (menu bar icon or right-click the line › *Quit Dayline*). In Terminal, use the two commands above; they quit Dayline first. Settings are kept. Because each build has a new ad-hoc signature, macOS may ask for calendar access again.

### Homebrew

Not offered for now. A cask would need its own tap with a custom download strategy and a GitHub token, because Homebrew can't download from a private repository. On top of that, Homebrew no longer lets casks bypass Gatekeeper for apps that aren't notarized. See ADR-22.

### Making a release

1. Raise `CFBundleShortVersionString` in `Resources/Info.plist`.
2. Run `./build.sh release`. This builds the app and packs it with the install guide (`Resources/INSTALL.txt`, with the version filled in) as `build/Dayline-<version>.zip`.
3. Create the release:

```bash
gh release create v0.4 build/Dayline-0.4.zip --title "Dayline 0.4"
```

## Build and run

You only need the Xcode Command Line Tools (`xcode-select --install`). No Xcode, no dependencies. Everything the build produces, compiler caches included, stays in `build/`.

```bash
./build.sh
```

```bash
open build/Dayline.app
```

On first launch macOS asks for calendar access. Then choose your calendars via the menu bar icon › *Settings… › Calendar*.

To keep it permanently, copy it to `~/Applications` (optional):

```bash
./build.sh install
```

### Try it without calendar access

```bash
build/Dayline.app/Contents/MacOS/Dayline --demo
```

Demo mode uses sample events and its own settings domain (`local.dayline.demo`). Quit it from the menu bar icon.

Render the line to a PNG without opening a window (size includes the 7 pt transparent margin on each side):

```bash
build/Dayline.app/Contents/MacOS/Dayline --snapshot /tmp/line.png --now 14:56 --size 214x700
```

### Tests

```bash
./build.sh test
```

An assert-based self-test of the pure logic in `Sources/DayModel.swift`: column layout for overlaps, visible day range (also on DST days), menu bar text, durations, Hide Line end times, warning windows, start/end crossings, window placement, hex colours and the snapped times of a dragged event.

## Architecture

```
            EKEventStore ──EKEventStoreChanged──┐
                 │                              │
          CalendarService ──[BarEvent]──► AppDelegate ◄── minute timer, day change, wake, time zone
                                          │   │   │
               DayModel (pure logic) ◄────┘   │   └──► StatusController (menu bar icon, text, menu)
                                              │
                                        BarController ──► NSPanel ─► BarView (hand-drawn line)
                                              │                └─► glass view (optional, behind it)
                                              └──► HoverPanel (event card)
          Settings (UserDefaults, ObservableObject) ◄──► SwiftUI settings tabs in an NSTabViewController
```

| File | Role |
| --- | --- |
| `Sources/App.swift` | Entry point, `AppDelegate`: data reload, the minute tick, reminders, Hide Line snooze, saving a dragged event (with its dialogs), menu, settings window, `--snapshot` |
| `Sources/DayModel.swift` | Pure logic, no AppKit: column layout, visible range, menu bar text, durations, Hide Line end, warnings, crossings, window placement, dragged event times |
| `Sources/BarView.swift` | Draws the line (background, pills, text, warning rings, now-line), mouse handling (hover, move, resize, drag an event), flash |
| `Sources/BarController.swift` | The floating panel: displays, docking, drag and snap, resize, glass background; `HoverPanel` |
| `Sources/CalendarService.swift` | EventKit: access, calendar list, filtered events, saving new event times |
| `Sources/StatusController.swift` | Menu bar item and text; `ClosureMenuItem`. The line's right-click menu is built by the same `AppDelegate.buildMenu` |
| `Sources/Settings.swift` | All preferences in UserDefaults, launch at login via `SMAppService` |
| `Sources/SettingsView.swift` | The settings window (`SettingsWindow`) and its General, Calendar and Reminders tabs (SwiftUI forms) |
| `Sources/HotKey.swift` | Global ⌃⌥⌘B via Carbon |
| `Sources/SingleInstance.swift` | A new launch quits older running copies |
| `Sources/DemoData.swift` | Sample events for `--demo` and `--snapshot` |
| `Resources/AppIcon.svg`, `AppIcon.icns` | App icon: SVG source and the generated icon file |
| `Tools/MakeIcon.swift` | Renders the SVG into all icon sizes (`./build.sh icon`) |
| `Tests/SelfTest.swift` | Self-test for `DayModel` |

### Data flow

1. `CalendarService` fetches timed events for today and tomorrow (tomorrow only feeds the menu bar text) from the enabled calendars and maps them to `BarEvent`.
2. `AppDelegate.reload()` runs on launch, on `EKEventStoreChanged`, on day change, on wake and on time zone change. It stores the events and calls `refresh()`.
3. `refresh()` runs on every reload, setting change and minute tick. It computes the warning set and start/end crossings via `DayModel`, hands everything to `BarView.update`, sets the menu bar text and re-arms the tick.
4. `BarView` draws only on `needsDisplay`: when data, the minute, its size or the hovered event changes.

### Resource use

Measured for v1 in demo mode over 60 s on Apple Silicon: 20–26 MB memory footprint, 0.0 % CPU at idle, 3–4 idle wakeups. The redesign keeps the same model: one timer, hand-drawn view, no polling.

## Architecture decisions

Each decision has a number, a date, the context, the decision and its consequences. **New decisions are appended to the end, never rewritten.** If a decision is replaced, mark the old one *Superseded by ADR-n* and add the new one.

### ADR-1 · Native AppKit instead of a web view or Electron (2026-11-15)
- **Context:** The main requirement is "incredibly lightweight, efficient, low on resources".
- **Decision:** A native Swift app. The line is a hand-drawn `NSView` in an `NSPanel`. SwiftUI is used only for the settings window, which is loaded only when it is opened.
- **Consequences:** About 20 MB of memory, near-zero CPU at idle. Drawing code is manual (text fitting, wrapping) but small.

### ADR-2 · Build with plain `swiftc` via `build.sh` (2026-11-15)
- **Context:** Only the Command Line Tools are installed. SwiftPM manifests fail to link without Xcode, and Xcode projects need Xcode.
- **Decision:** `build.sh` compiles `Sources/*.swift` with `swiftc -O`, assembles the `.app` bundle by hand and signs it ad hoc.
- **Consequences:** No package manager, so no third-party dependencies (none are needed). Adding a file to `Sources/` is enough to include it.

### ADR-3 · No SwiftUI macros, `ObservableObject` instead (2026-11-15)
- **Context:** The Command Line Tools ship without the SwiftUI macro plugins, so `@State`, `@Observable` and similar fail to compile.
- **Decision:** `Settings` is an `ObservableObject` with `@Published` properties. Views use `@ObservedObject` and derived `Binding`s, no `@State`.
- **Consequences:** Slightly older SwiftUI style. State that would normally live in `@State` lives in `Settings` (for example `loginError`).

### ADR-4 · Assert-based self-test for pure logic (2026-11-15)
- **Context:** XCTest and Swift Testing aren't usable with plain `swiftc` and the Command Line Tools.
- **Decision:** All non-UI logic lives in `DayModel` (no AppKit). `./build.sh test` compiles it with `Tests/SelfTest.swift` into a small binary that checks it with asserts.
- **Consequences:** Logic is tested, AppKit glue is not, and is verified by `--snapshot` renders and by hand.

### ADR-5 · Floating non-activating panel on all Spaces (2026-11-15)
- **Context:** The line must stay visible above other windows, on every Space and over full-screen apps, without stealing focus.
- **Decision:** A borderless `NSPanel` with `.nonactivatingPanel`, level `.floating` and `[.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]`. The app is an accessory app (`LSUIElement`) with no Dock icon.
- **Consequences:** Clicking the line never activates Dayline. Mouse tracking uses `.activeAlways`.

### ADR-6 · EventKit full access and event filtering (2026-11-15)
- **Context:** The line has to show the same timed events as Calendar.app's day view.
- **Decision:** Request full access (macOS 14 API). Fetch today and tomorrow. Skip all-day events, events of 24 h or more, cancelled events and events the user declined. The event id is `eventIdentifier@start`, because recurring occurrences share the same identifier.
- **Consequences:** Calendar choices are stored as a set of *disabled* calendar ids, so new calendars show up by default.

### ADR-7 · One minute-aligned timer, event-driven reloads (2026-11-15)
- **Context:** The now-line and menu bar text change once a minute. Polling would waste energy.
- **Decision:** A single one-shot timer fires at the next full minute plus 0.5 s and is re-armed on every refresh. Data is reloaded only on `EKEventStoreChanged`, day change, wake and time zone change. With both the line and the menu bar text off, no timer runs.
- **Consequences:** It corrects itself after sleep. Reminders and flashes also run on this tick (see ADR-14).

### ADR-8 · Carbon hotkey, `SMAppService` login item (2026-11-15)
- **Context:** A global shortcut usually needs Accessibility permission. Login items have a modern API.
- **Decision:** ⌃⌥⌘B uses `RegisterEventHotKey`, which needs no permission. Launch at login uses `SMAppService.mainApp`, and its state is read from the system rather than stored.
- **Consequences:** The hotkey is fixed for now. The login item shows up under System Settings › General › Login Items.

### ADR-9 · Leave no trace outside the project (2026-11-15)
- **Context:** The user is building a consistent, reproducible macOS setup. Building Dayline must not change global state.
- **Decision:** No global installs. The compiler module cache goes to `build/ModuleCache` and is deleted after each build. `install` is opt-in. Demo runs use their own defaults domain.
- **Consequences:** Builds are a bit slower (cold module cache). Uninstall steps are documented below.

### ADR-10 · daybar look: thin pills, text from 60 pt, neutral colours (2026-11-15, replaces the v1 navy column with hour labels)
- **Context:** After trying v1, the user asked for daybar's look: a very thin line, pills only, titles appearing when it is widened, no hour labels, a light grey background. Asked how this fits the LAUNCH brand colours, the user chose fully neutral system styling.
- **Decision:** The default width is 22 pt. Below `Settings.textWidth` (60 pt), events are capsules. From 60 pt on, they are rounded rectangles with title and time on one line when they fit, the title wrapped and the time below it when the event is tall enough, otherwise a truncated title plus time. Past events use the calendar colour at 30 % alpha. Background: `white 0.93` at the user's opacity, system font.
- **Consequences:** Without a hover card the thin line gives no titles (see ADR-13). The width is stored in a new key, `barWidth`, so v1's wider setting doesn't carry over.

### ADR-11 · Transparent margin for the now-dot and the resize grab zone (2026-11-15)
- **Context:** daybar's now-dot sticks out of the line, and a 22 pt line leaves no room for a resize handle inside it.
- **Decision:** The panel is 7 pt wider than the line on each side and 4 pt taller at top and bottom, and transparent there. The dot sits on the inner edge (the left one unless the line is docked left). Only the inner edge resizes when docked, both edges when floating. The grab zone is the margin plus 4 pt inside the line. `ignoresMouseEvents = false` is set explicitly so that the transparent pixels take clicks.
- **Consequences:** A 7 pt strip beside the line doesn't pass clicks through to windows below. Docked lines sit 7 pt from the screen edge, as in daybar.

### ADR-12 · Multiple displays: the display is stored by its UUID (2026-11-15)
- **Context:** The line has to be movable to and dockable on any display, and come back there after a restart.
- **Decision:** Dragging moves the panel freely across displays. On drop, the display under the cursor becomes the line's display, stored as its `CGDisplayCreateUUIDFromDisplayID` string. Docking snaps within 40 pt of that display's left or right edge. If the display is missing, the line falls back to the main display.
- **Consequences:** The free position is stored in global coordinates and clamped to the chosen display's visible frame.
- *Amended by ADR-18:* docked lines no longer take the full height.

### ADR-13 · Hover card as a separate panel (2026-11-15)
- **Context:** v1 drew the hover card inside the line, which doesn't fit in a 22 pt line.
- **Decision:** `HoverPanel` is a small borderless panel that ignores the mouse and uses the system tooltip material. It appears next to the line, on the side with more room, centred on the pill.
- **Consequences:** It works at every width. It is one more window, created once and reused.

### ADR-14 · Reminders are visual and run on the minute tick (2026-11-15)
- **Context:** The user wanted daybar's event warnings and start/end animations, inside the line only, without notifications.
- **Decision:** `DayModel.warnings` returns the events in their warning window, which get a yellow ring around the pill. `DayModel.crossings(from: lastTick, to: now)` finds events that began or ended since the last refresh, and the line flashes once in the event's colour (a Core Animation opacity pulse). The lookback is capped at 90 s, so waking from sleep doesn't replay old events.
- **Consequences:** No extra timers or permissions. Warnings start on minute boundaries, which matches events that start on full minutes.

### ADR-15 · Liquid Glass behind the hand-drawn line (2026-11-15)
- **Context:** The user wanted a Liquid Glass option with adjustable transparency, and the app must still run on macOS 14.
- **Decision:** When enabled, an `NSGlassEffectView` (macOS 26+, otherwise an `NSVisualEffectView` blur) sits behind `BarView`, sized to the line and matching its corner radius. `BarView` paints its grey background over it at the chosen opacity, so the slider controls how much glass shows through.
- **Consequences:** `--snapshot` can't render the glass, which needs the window server.
- *Amended by ADR-20:* with glass, the pills follow the opacity too.

### ADR-16 · Hide Line snooze lives in memory (2026-11-15)
- **Context:** "Hide Line" hides the line for a short while.
- **Decision:** `hiddenUntil` comes from `DayModel.hideUntil` and isn't persisted. A one-shot timer ends it, and `refresh()` also checks it, because timers pause during sleep. "Indefinitely" and ⌃⌥⌘B use the persisted `barVisible` instead, and showing the line again also ends a snooze.
- **Consequences:** Quitting Dayline ends a snooze, which is intended for a short-term hide.

### ADR-17 · Settings as toolbar tabs hosting SwiftUI forms (2026-11-15)
- **Context:** The settings grew (calendars, line, appearance, reminders) and should look like standard macOS settings.
- **Decision:** An `NSTabViewController` with `.toolbar` style and three tabs, each an `NSHostingController` with a grouped SwiftUI `Form`. It is rebuilt each time the window opens (so the calendar list is fresh), and the selected tab is kept.
- **Consequences:** The day range is stored in minutes (`startMinute`, `endMinute`, where 1440 means midnight) for the stepper time fields. v1's `startHour` and `endHour` aren't migrated.
- *Amended by ADR-21:* the window is resizable and titled "Dayline".

### ADR-18 · Adjustable height, one stored origin for every mode (2026-11-15, amends ADR-12)
- **Context:** Docked lines took the full display height, and the user wanted to choose the height in every mode.
- **Decision:** `Settings.height` (default 640 pt, clamped to the display) applies to docked and free lines alike. The top and bottom ends are resize zones, checked before the side zones so the caps of a thin line still work. One `Settings.origin` is stored for all modes: docked lines use its y, free lines use x and y. The pure `DayModel.frame(edge:size:origin:in:)` computes the window frame and is covered by the self-test. An origin that lies on another display is ignored, and the line is centred vertically instead.
- **Consequences:** Dragging no longer changes the size, and dropping on a display shorter than the line shrinks it to fit. Resizing stops at the display's visible frame. The Height slider goes up to the tallest connected display. v1's `freeOrigin` isn't migrated.

### ADR-19 · Resize cursor via a private SkyLight property (2026-11-15)
- **Context:** Dayline is always a background app (accessory app, non-activating panel), and macOS ignores `NSCursor.set()` from background apps, so the ↔ cursor never appeared. Making the panel key would steal keyboard focus from the app being used.
- **Decision:** At startup, set the connection property `SetsCursorInBackground` with `CGSSetConnectionProperty`. Both functions are looked up with `dlsym`, so if Apple removes them the call is a no-op and only the cursor feedback is lost.
- **Consequences:** It uses private API, which is acceptable for a self-built app that isn't sandboxed or distributed through the App Store. Replace it if a public API appears.

### ADR-20 · Translucent pills with Liquid Glass (2026-11-15, amends ADR-15)
- **Context:** With glass on, opaque pills looked heavy, and the user wanted them more transparent but still clearly visible.
- **Decision:** With glass, pill alpha is `0.5 + 0.4 × opacity` (0.9 without glass), but at least 0.8 for pills that show text, so white titles stay readable on the light glass. Past events use a third of that. Text stays fully opaque.
- **Consequences:** The opacity slider controls background and pills together. At opacity 0, thin pills keep 50 % alpha.

### ADR-21 · Resizable settings window titled "Dayline" (2026-11-15, amends ADR-17)
- **Context:** The fixed 460 × 620 forms were taller than the area under the toolbar, so the first and last rows were clipped. The window was titled "Untitled" and couldn't be resized.
- **Decision:** `SettingsWindow` in `SettingsView.swift` builds the window. It is resizable, with the title fixed to "Dayline" (`canPropagateSelectedChildViewControllerTitle = false`). The hosting controllers use `sizingOptions = .minSize`, so the forms have flexible frames and scroll when the window is small. Rebuilding the tabs keeps the window frame and the selected tab.
- **Consequences:** All tabs share one window size instead of each tab resizing it.

### ADR-22 · Distribution as an ad-hoc signed universal zip on GitHub Releases (2026-11-15)
- **Context:** The app has to be reinstallable after a fresh macOS install and shareable with friends. There's no paid Apple Developer ID, so no Developer ID signing or notarization. The repository is private.
- **Decision:** `./build.sh release` builds arm64 and x86_64 binaries, merges them with `lipo`, signs the app ad hoc and packs it with `ditto`, which keeps the signature intact. The zip is attached to a GitHub release. Homebrew isn't offered. A private repository needs a custom download strategy with a token, and since 2026 Homebrew no longer lets casks bypass Gatekeeper for apps that aren't notarized.
- **Consequences:** A download through a browser or AirDrop is quarantined, so the first launch needs *Open Anyway* or `xattr`. Downloads through `gh release download` aren't quarantined. Revisit with a Developer ID (notarization) or a public repository (Homebrew tap).
- *Amended by ADR-24:* releases are Apple silicon only now.
- *Addendum:* the zip holds a folder `Dayline` with `Dayline.app` and `How to open Dayline.txt`, following the layout of a friend's app that is shared the same way. The text walks friends through the Gatekeeper steps without the README.

### ADR-23 · App icon from an SVG source, generated .icns committed (2026-11-15)
- **Context:** The app needs an icon in Finder, the Dock and Applications. Icon Composer and `actool` (Liquid Glass `.icon` files) need Xcode, and only the Command Line Tools are installed. The user chose proposal "A · The line" out of three.
- **Decision:** `Resources/AppIcon.svg` is the source. It is a flat 1024 × 1024 artwork in Apple's icon grid: an 824 pt squircle with corner radius 185, showing the line with pills and the now-line. `./build.sh icon` renders it through `NSImage` into all ten iconset sizes with `Tools/MakeIcon.swift`, and `iconutil` packs them into `Resources/AppIcon.icns`. The `.icns` is committed, so a normal build doesn't need to render it. `build.sh` copies it into the bundle, and `CFBundleIconFile` points to it.
- **Consequences:** Because it fills the standard squircle, macOS 26+ shows it like a native icon, adding its own glass edge, instead of putting it in a grey frame. Changing the icon means editing the SVG and regenerating the `.icns`.

### ADR-24 · Apple silicon only (2026-11-15, amends ADR-22)
- **Context:** The universal release also contained Intel code. Checking that code under Rosetta (`arch -x86_64`) made macOS 27 show "App Update Required … a component that will not open in macOS 28", because Rosetta goes away for general apps in macOS 28. Normal launches ran natively and never used Rosetta, but the Intel code was dead weight on the user's Macs. macOS 27 no longer supports Intel Macs anyway.
- **Decision:** All builds target `arm64-apple-macos14.0` only. There is no `lipo` and no x86_64 slice.
- **Consequences:** Dayline can't end up running under Rosetta, and the binary is about half the size. Intel Macs, even on macOS 14–26, can't run it. Don't test with `arch -x86_64` either.

### ADR-25 · One running copy: the newest launch wins (2026-11-15)
- **Context:** The 0.3 zip was downloaded twice and both copies were opened, so two Dayline processes ran with the same bundle id. That meant two lines on screen, two menu bar items with the long event text, and a hotkey only one of them could hold. On the notched MacBook display the doubled items no longer fit; the menu bar manager Thaw marked both as stranded and Dayline disappeared from the menu bar. One freshly started copy fixed it.
- **Decision:** On launch, `SingleInstance.quitOthers()` asks every *older* running copy with Dayline's bundle id to quit (earlier launch date, or the lower pid when the dates are equal), waits up to 2 s, force-quits what is left and waits up to 1 s more. Only then are the menu bar item (a lazy property of the app delegate) and the line created and ⌃⌥⌘B registered. The newest launch wins, not the oldest, so opening an update replaces the running old version instead of being swallowed by it. Copies only quit older ones, so two copies opened at the same moment (both selected in Finder, or two login items) don't quit each other and exactly one, the newer, stays. Demo runs (`--demo`) skip this, because they share the bundle id and must not quit the real app.
- **Consequences:** Opening a new copy quits the old one, also when Finder replaced the bundle in `/Applications`. Overwriting the bundle in place (`ditto`) and opening the same path doesn't start a new process: LaunchServices only brings the running old copy forward. So the Terminal update commands quit Dayline first. The status item keeps AppKit's default autosave name on purpose: renaming it would give menu bar managers a new identifier and move Dayline into their "new items" section.


### ADR-26 · Edit events by dragging pills, opt-in (2026-12-03)
- **Context:** Moving an event or changing its length should work right on the line, without opening Calendar. Dragging anywhere on the line already moves the line window, and some calendars are shared, read-only or have attendees.
- **Decision:** A setting *Edit events by dragging* (off by default) with a snap grid of 5, 10, 15 or 30 minutes (default 15). When it is on, a drag that starts on a pill of a writable calendar edits that event: its top or bottom 4 pt (on pills at least 16 pt tall) change the start or end, anywhere else moves it. Empty space still moves the line. The new times come from `DayModel.dragged`: snapped to clock times from midnight, kept inside the shown range, a move keeps the length, an edge keeps at least one grid step (or the old length if that is shorter). Events that don't fit in the shown range (overnight) can't be dragged. The view draws a preview and the hover card shows the new time; on drop, `AppDelegate.edit` saves through `CalendarService.save`, which keeps the fetched `EKEvent` per pill id, so the exact occurrence of a repeating event is saved. Repeating events ask *Only This Event* (`EKSpan.thisEvent`) or *All Future Events* (`.futureEvents`). Events with attendees show a Save/Cancel warning: EventKit has no way to choose whether attendees get an update, the calendar server decides. Invitations from others stay draggable (the user's choice), but their warning says the change may only apply to the user's copy and the next sync may undo it, because servers usually don't let attendees reschedule. A drop that snaps back to an event's own grid time keeps its exact (possibly off-grid) times, so nothing is saved. A right-click during a drag cancels it, because the menu swallows the mouse-up. Errors show an alert and the pill returns. Demo runs change only the sample data. No undo; Calendar's own undo doesn't see Dayline's change.
- **Consequences:** With the setting off nothing changes, not even the cursor. Dayline already had full calendar access (ADR-6), so writing needs no new permission. A save triggers `EKEventStoreChanged`; the app also reloads right away, so the pill doesn't jump back in between. A dialog activates Dayline in front and afterwards hands focus back to the app the user was in.
## Good to know

- **Ad-hoc signing:** After a rebuild, macOS may ask for calendar access again, or you re-allow it in System Settings › Privacy & Security › Calendars.
- **App icon:** edit `Resources/AppIcon.svg`, then run `./build.sh icon` and commit the regenerated `Resources/AppIcon.icns`.
- **Left out** for now: rescheduling events by dragging, Apple Reminders, meeting links, a configurable hotkey, dark-mode styling of the line.

## Uninstall

1. Turn off *Launch at Login* in Settings, then quit Dayline.
2. Delete the project folder and, if installed, `~/Applications/Dayline.app`.
3. Remove the settings:

```bash
defaults delete local.dayline
```

```bash
defaults delete local.dayline.demo
```

4. Reset calendar access:

```bash
tccutil reset Calendar local.dayline
```
