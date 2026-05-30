# CareCam Skeleton

> Turn an old iPhone into a privacy-first, on-device bed-exit monitor with Telegram alerts.

CareCam Skeleton is an open-source iOS app that helps caregivers know when a family member has gotten out of bed. You place an old iPhone in the room, point it at the bed, draw the bed area on screen, and start monitoring. The app uses **on-device** body-pose detection to decide whether the person is inside or outside the bed zone, and if they remain outside the zone longer than a threshold you set, it sends a **Telegram** alert to your phone.

It is intentionally simple and **not a medical device**. It is a helper for home-care situations where a small heads-up — "they've been out of bed for 10 minutes" — is genuinely useful.

## Features

- **Privacy-first.** No raw video is ever recorded, stored, or uploaded. Frames are analyzed in memory and discarded.
- **Native iOS.** Built with Swift and SwiftUI; uses Apple's Vision framework for body-pose detection. No cloud, no third-party SDKs, no analytics.
- **Bed-exit detection.** Confirmation windows debounce flickery detections, and an alert only fires if the person is out of bed longer than your threshold.
- **Telegram alerts.** The only outbound network call. Plain text — never images.
- **History.** Each confirmed bed-exit event is recorded (exit time, return time, duration, whether an alert was sent).
- **Low-light handling.** The camera is configured for low light, and dark frames are adaptively brightened before pose detection.
- **Skeleton-only privacy view.** The detected pose skeleton is always drawn on the Monitor screen; an optional "skeleton-only" view hides the raw camera image entirely so a caregiver can watch the screen without seeing actual imagery.

## How it works

Every ~125 ms while monitoring, the app:

1. Pulls a frame from the camera (kept entirely in memory).
2. Runs Apple's `VNDetectHumanBodyPoseRequest` and `VNDetectHumanRectanglesRequest` on the frame.
3. Decides a per-frame observation:
   - **Pose visible** → use its body point: in the bed zone or not.
   - **No pose, but a human rectangle is visible** → in zone if the rectangle overlaps the zone, otherwise out.
   - **Nothing detected** → no observation; the state machine holds the last confirmed state. *(This is what prevents a false alert when the person is fully under a blanket and pose detection can't see them.)*
4. Feeds that observation into a temporal state machine that requires a *sustained* contrary observation (the confirmation seconds) to flip between `In Bed` and `Out of Bed`, tolerating brief dropouts.
5. If `Out of Bed` persists past the alert threshold, sends a Telegram message and records a `BedExitEvent`. Re-alerts come after a 5-minute cooldown for the same ongoing episode.

The displayed preview, the detection pipeline, and the Telegram path are kept separate — the only thing that ever leaves the device is a Telegram text message.

## Requirements

- An **iPhone** running **iOS 16.0** or later. Any device that can run iOS 16+ works; older "spare" iPhones are the intended hardware.
- **Xcode 16** or later (developed against Xcode 26) to build and install.
- A **Telegram** account on the caregiver's phone (to receive alerts).

## Build and install

This is currently a build-from-source project (not on the App Store).

```bash
git clone https://github.com/ZachChang/care_cam.git
cd care_cam
open CareCam.xcodeproj
```

In Xcode:

1. Select the **CareCam** scheme.
2. Choose your iPhone (or an iOS Simulator).
3. Press **⌘R** to build and run.
   - For a real device, set your team under *Signing & Capabilities* first.
   - For the simulator, no signing is required (but there is no camera — the simulator can only confirm the UI runs).
4. On first launch, grant **camera access** when prompted.

## Setting up Telegram alerts

You only need to do this once. About 5 minutes.

### 1. Create a Telegram bot

1. In Telegram, search for **@BotFather** (the official one has a blue check) and send `/start`.
2. Send `/newbot`.
3. Pick a display name (anything, e.g. *CareCam Alerts*).
4. Pick a username ending in `bot` (e.g. `mycarecam_bot` — must be unique).
5. BotFather replies with an **HTTP API token** that looks like `123456789:ABCdefGhIjKlMnOpQrStUvWxYz`. Save the whole string — that's your bot token.

### 2. Start a chat with your new bot

Tap the link BotFather gave you (or search the username), open the chat, and send any message to the bot (e.g. `/start`). A bot can't send a message until you've messaged it first.

### 3. Get your chat ID

Easiest method:

- In Telegram, search for **@userinfobot**, send `/start`. It replies with your numeric user ID. That number is your chat ID.

Alternative (using your bot directly):

- After messaging your bot, paste this URL into a browser, replacing `<TOKEN>` with your bot token:

  ```
  https://api.telegram.org/bot<TOKEN>/getUpdates
  ```

- Look for `"chat":{"id":123456789,...}`. That number is your chat ID.

**Want alerts to go to a group of caregivers?** Add your bot to a group, send any message in the group, then look at `getUpdates`. The group chat ID is a **negative** number (e.g. `-1001234567890`). Use that as the chat ID.

### 4. Enter the credentials in CareCam

1. Open the app, go to **Settings** → **Telegram Alerts**.
2. Paste the **Bot token** (the full `123:ABC…` string, no spaces).
3. Enter the **Chat ID** (numeric, can be negative for groups).

### 5. Tap "Test Telegram Alert"

- On success you'll see an in-app **Sent** message and receive **"CareCam test alert"** in Telegram.
- On failure the in-app alert shows the Telegram error. Common ones:
  - *Unauthorized* — wrong token; re-copy from BotFather.
  - *chat not found* — wrong chat ID, or you haven't sent your bot any messages yet.
  - *Forbidden: bot was blocked by the user* — unblock the bot in Telegram.

> **Privacy note:** The bot token and chat ID are stored in the app's `UserDefaults` (a known MVP limitation, not secure storage). Use a bot dedicated to CareCam and don't reuse a token tied to anything sensitive.

## Using the app

The app has four tabs.

### Zone Setup

This is where you tell the app where the bed is.

- Aim the iPhone at the bed (camera permission required to see the preview).
- **Drag** anywhere on the preview to draw a rectangle over the mattress. The rectangle is the "bed zone." Cover the whole bed (or at least the area where the person normally lies/sits).
- Tap **Save Zone**. Tap **Reset** to go back to the default rectangle.

You only need to redraw the zone if you move the camera.

### Settings

- **Bed-exit alert threshold** *(minutes)* — how long someone must be out of bed before a Telegram alert fires. Defaults to 5 minutes.
- **Out-of-bed confirmation** *(seconds)* — the body must be observed outside the zone for this long before the state changes to "Out of Bed." Debounces brief movements.
- **Return-to-bed confirmation** *(seconds)* — same idea in reverse, for closing an event.
- **Telegram bot token / chat ID** — credentials for alerts (see above).
- **Test Telegram Alert** — sends a test message right now.
- **Low-light boost** — brightens dark frames before pose detection. Leave on for nighttime; turn off if it adds too much noise in your lighting.
- **Skeleton-only view** — on the Monitor screen, hide the raw camera image and show only the detected pose skeleton. The skeleton is always drawn either way; this only affects whether the live camera image is visible underneath.

### Monitor

The main screen.

- Tap **Start Monitoring**. The app keeps the screen awake while monitoring (so leave the device plugged in).
- The **Current State** card shows one of:
  - **No Person Detected** — initial state, or no body recognized.
  - **In Bed** — confirmed inside the bed zone.
  - **Out of Bed** — confirmed outside; the *Out of Bed* timer is counting up.
  - **Alert Sent** — out of bed past the threshold; a Telegram alert has been delivered.
- The **Last Alert** card shows the time of the most recent alert.
- Tap **Stop Monitoring** to end the session.

The pose skeleton is drawn over the bed zone in real time, so you can see what the app is "seeing."

### History

A list of every bed-exit event, newest first, with a daily summary of *Exits Today* and *Alerts Today*. Each entry shows the exit time and the duration (or "Ongoing"). A red bell icon marks events that fired a Telegram alert. The **Clear** button (top right) wipes the list.

## Quick end-to-end test

Use short timings to verify the full pipeline in a couple of minutes:

1. In **Settings**, set:
   - Bed-exit alert threshold: **1 min**
   - Out-of-bed confirmation: **5 s**
   - Return-to-bed confirmation: **5 s**
2. In **Zone**, draw a small zone (e.g. a chair cushion that's easy to step into and out of), Save.
3. In **Monitor**, tap **Start Monitoring**, grant camera access.
4. Stand clearly outside the zone for ~5 seconds → state goes **Out of Bed**, timer starts.
5. After ~1 minute total → you receive **"CareCam alert"** in Telegram, *Last Alert* updates, and a new entry appears in **History** with a red bell icon.
6. Step into the zone for ~5 seconds → state goes **In Bed**; the History entry now shows a duration.

Restore your real timings (e.g. threshold 5–10 min) when you're done testing.

## Tips for nighttime use

Detection relies on the camera seeing the body, and nighttime is the hardest case.

- A **dim night light aimed near the bed** dramatically improves reliability. Even a very weak constant light makes a huge difference. (The iPhone rear camera filters out infrared, so an IR night light will not help — it needs visible light.)
- Leave **Low-light boost** on in Settings; it brightens dark frames before pose detection.
- The **Skeleton-only view** is useful at night if you want to glance at the screen without the room being visible.
- In near-total darkness, pose detection becomes unreliable even with brightening. Lean on a dim light.

## iOS / hardware limitations

- **Foreground only.** iOS does not allow continuous camera access from a locked screen or a backgrounded app. CareCam runs while open in the foreground. When monitoring starts, the app disables the idle timer so the screen stays on.
- **Keep it plugged in.** A continuously-on screen with active camera + Vision will drain the battery in a few hours. Plug it into power.
- **Don't lock the screen, don't switch apps.** Monitoring stops if the app goes to the background.
- **Aim and frame carefully.** The camera must have a clear view of the bed. Avoid placing it where a curtain or door can swing into frame.
- **Single-occupant assumption.** The fusion logic assumes one monitored person. A second clearly visible person walking past can confuse the per-frame decision; the confirmation windows absorb brief cases, but it is not designed for multi-occupant scenes.

## Privacy details

What CareCam **does** store locally on the device:

- Your settings (`UserDefaults`).
- The bed-zone rectangle (`UserDefaults`).
- Bed-exit events: exit time, return time, whether an alert was sent. No image data.
- The Telegram bot token and chat ID (`UserDefaults` — documented MVP limitation, not secure storage).

What it **does not** do:

- Record video.
- Save still images.
- Upload frames to any service.
- Use cloud storage, analytics, or any third-party SDK.
- Make any outbound network request other than the Telegram `sendMessage` call.

## Safety disclaimer

CareCam Skeleton is provided **as-is, with no warranty**, for informational and convenience purposes only. It is **not a medical device** and is **not certified** for clinical, life-safety, or emergency use. Detection can be wrong, delayed, or missed entirely (lighting, occlusion, camera position, dead battery, network failure, app backgrounding, etc.). **Do not rely on it as the sole means of monitoring a vulnerable person.** Always maintain appropriate in-person care and contact emergency services in an emergency. You are responsible for complying with all applicable privacy and consent laws when recording or monitoring another person.

## Roadmap

- **Phase 1** — Buildable SwiftUI skeleton, four-tab navigation, settings, Telegram service. **Done.**
- **Phase 2** — Camera preview, on-device pose detection, in/out-of-bed evaluation, drag-to-draw zone, skeleton-only privacy view. **Done.**
- **Phase 3a** — Temporal state machine (confirmation windows + threshold), Telegram alerts wired in, history persistence. **Done.**
- **Phase 3b** — `VNDetectHumanRectangles` fallback for sitting / partial cover. **Done.**
- **Phase 3c** — Low-light camera config and adaptive frame brightening. **Done.**
- **Phase 4** *(next)* — Motion-difference exit detection (lighting-tolerant); optional breathing / micro-motion for positive under-blanket confirmation; auto-calibrated bed zone; configurable re-alert interval; accessibility.

## Project structure

```
care_cam/
├── CareCam.xcodeproj/
└── CareCam/
    ├── CareCamApp.swift
    ├── Info.plist
    ├── Assets.xcassets/
    ├── Models/
    │   ├── NormalizedRect.swift        # Resolution-independent rectangle (0...1)
    │   ├── MonitoringState.swift       # idle / inBed / outOfBed / alerted / noPersonDetected
    │   ├── BedExitEvent.swift          # One bed-exit episode
    │   ├── AppSettings.swift           # Shared @AppStorage keys and defaults
    │   └── DetectedPose.swift          # Vision pose → normalized joints + body point
    ├── Services/
    │   ├── TelegramAlertService.swift  # URLSession wrapper for the Bot API
    │   ├── FrameAnalyzer.swift         # Pose + human rectangles + low-light brightening
    │   ├── ObservationFuser.swift      # Combines signals into a RawObservation (pure)
    │   ├── CameraSessionController.swift # Shared AVCaptureSession + detection pipeline
    │   ├── MonitoringEngine.swift      # Temporal state machine + alert lifecycle
    │   └── HistoryStore.swift          # Persists [BedExitEvent] to UserDefaults
    └── Views/
        ├── ContentView.swift           # Root TabView; injects shared controllers
        ├── MonitorView.swift           # Live preview, status, start/stop
        ├── CameraPreview.swift         # UIViewRepresentable over AVCaptureVideoPreviewLayer
        ├── PoseOverlay.swift           # Canvas drawing of zone + skeleton
        ├── ZoneSetupView.swift         # Drag-to-draw bed zone editor
        ├── SettingsView.swift          # Thresholds, Telegram, low-light, privacy
        └── HistoryView.swift           # Event list + daily summary
```

The Xcode target uses a file-system-synchronized group, so any `.swift` file you drop under `CareCam/` is picked up automatically — no `.pbxproj` edits needed.

## Contributing

Issues and pull requests are welcome. The implementation roadmap above is the rough direction; the **Phase 4** items are good candidates if you'd like to help.

## License

[MIT License](LICENSE). Copyright (c) 2026 Zach.
