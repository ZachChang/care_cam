# CareCam

A small iOS app that turns a spare iPhone into a bed-exit monitor. Point it at the bed, draw a rectangle over the mattress, and it sends a Telegram message if the person stays out of bed longer than a threshold you set. On-device pose detection. No video recorded or uploaded.

This is a personal side project, not a product.

## Please read before relying on this

**This is a prototype.** It is not a medical device, not a safety system, and not a substitute for an actual care camera. Before you trust it for anything, **test it yourself** in your own room, in your real lighting, including at night.

Things that will break it:

- The phone losing battery, the cable getting unplugged, the screen locking, iOS killing the app for memory reasons.
- Bad camera angles, curtains, pets, a second person in the frame.
- Your home network or the Telegram API going down.
- Low light. Pose detection needs to actually see the body. Add a small night light near the bed.

If you need reliable monitoring of a vulnerable person, please buy a real care camera or a fall-detection device. **CareCam cannot replace one.** Treat it as a casual extra signal, alongside in-person care.

You are also responsible for any privacy or consent obligations of pointing a camera at someone.

## What it does

While the app is open in the foreground, it runs Apple's on-device body-pose detection on each camera frame and decides whether the person is inside or outside the bed rectangle you drew. If they stay outside longer than your threshold (default 5 minutes), it sends a Telegram message. It keeps a small local history of bed-exit events. That is the whole thing.

There is a "skeleton-only" mode that hides the live camera image and shows just the detected pose, if you would rather monitor without the raw picture visible.

## Build and install

Needs iOS 16+ and Xcode 16+. No App Store build yet.

```bash
git clone https://github.com/ZachChang/care_cam.git
cd care_cam
open CareCam.xcodeproj
```

Pick the `CareCam` scheme, your device, set your team in Signing & Capabilities, hit ⌘R. Grant camera access on first launch.

## Set up Telegram alerts

1. In Telegram, message **@BotFather**, send `/newbot`, follow the prompts. Save the **bot token** it gives you (looks like `123456789:ABC…`).
2. Open your new bot in Telegram and send it any message (`/start` works). A bot cannot message you until you have messaged it first.
3. Get your **chat ID**. Easiest: message **@userinfobot** and it tells you the number. For a group chat, add your bot to the group, send a message there, then open `https://api.telegram.org/bot<TOKEN>/getUpdates` in a browser — the group's chat ID is the negative number you see.
4. In CareCam: **Settings → Telegram Alerts**, paste the token and the chat ID, tap **Test Telegram Alert**. You should see the test message in Telegram. If you get *Unauthorized* the token is wrong; *chat not found* means the chat ID is wrong or you have not messaged the bot.

The token and chat ID are stored in `UserDefaults` (not secure storage). Use a bot you do not care about losing.

## Using it

- **Zone** — drag on the live preview to draw a rectangle over the bed, Save.
- **Settings** — set the alert threshold in minutes and the confirmation seconds (how long someone has to be out of the zone before it counts as out of bed).
- **Monitor** — Start Monitoring. Leave the phone plugged in and the screen on. The app prevents the screen from locking but cannot run in the background.
- **History** — list of recorded bed exits with durations, plus a today count.

To verify the whole loop in a couple of minutes, set the threshold to 1 minute, stand outside the zone, and wait for the Telegram message.

## Practical notes

- Keep the phone plugged in. Screen-on + camera + Vision drains the battery in a few hours.
- Do not switch apps or lock the screen. Monitoring stops in the background. This is an iOS limitation, not something the app can fix.
- Lighting matters more than anything else. Near-total darkness defeats pose detection no matter what tuning you do. A dim night light pointed at the bed makes a huge difference.
- Test in the real setup you plan to use. Camera angle, lighting, and how the person sleeps under their blanket all change reliability.

## License

[MIT](LICENSE).
