# watch — heart rate from an old Apple Watch

Phase 3a's capture side: an Apple Watch app reads live heart rate, an iPhone app relays it as a standard Bluetooth heart rate sensor, and the Mac picks it up like any chest strap.

```
Apple Watch app          WatchConnectivity     iPhone app                       BLE     Mac
HKWorkoutSession  ──────────────────────────▶  advertises Heart Rate  ─────────────▶  tools/listen_hr.py (now)
live heart rate                                Service 0x180D, notifies                 Go producer -> Kinesis (later)
                                               Measurement 0x2A37
```

Because the phone speaks the standard Heart Rate profile, a chest strap can replace the watch and phone later with no change on the Mac side. That matters for one reason: HealthKit exposes no live beat-to-beat data, so the watch never sends RR intervals. A strap does.

## How we side-stepped paying $15 for an app

Hardware and software, exactly:

| | |
|---|---|
| Watch | Apple Watch Series 7 (`Watch6,7`), watchOS 26.6.1 (23U95) |
| Phone | iPhone 17 Pro Max, iOS 27.2.1, paired with the watch |
| Mac | macOS 27.2.1 (26B131), Xcode 27.2 |
| Account | Free Apple account (Personal Team), no paid Developer Program |

**Why.** The EEG for phase 3 costs real money, so it slipped. Then I found my old Series 7 at home over the holidays. Apps already exist that turn a watch into a Bluetooth heart rate sensor: HeartBLE is $14.99 after a 7-day trial, and HeartCast needs its phone app open plus a $4.99 Pro upgrade. I wasn't going to pay $15 for an app I'd use for one project, for the same reason I didn't buy the EEG. So: write our own.

**Xcode wasn't installed.** Fine, a long download. Xcode 27 then moved device management into a separate app, **Device Hub**. There is no Window → Devices and Simulators anymore, which every guide on the internet still points at.

**Chicken, meet egg.** With a free account, signing said "your team has no devices". Free accounts can't register devices on the web, only by connecting one. So nothing works until the iPhone is plugged in by cable, trusted, and has Developer Mode on (Settings → Privacy & Security → Developer Mode, which only appears after Xcode has seen the phone).

**The watch would not show up.** Paired, on the same Wi-Fi, Trust tapped on the watch, restarted. Xcode saw the Mac and the iPhone and nothing else, and the watch had no Developer Mode toggle at all. Device Hub's "Pair Nearby Device" dialog was no help either: its fine print says watchOS 26 and earlier use the old flow.

**The fix was the Mac firewall.** Stealth mode was on. It stops the Mac answering network probes, which is apparently how Xcode finds a watch through its phone. Turned it off, restarted Xcode, and the watch appeared, immediately complaining that its OS was lower than the deployment target. New projects target the newest watchOS (27.2), so that went down to 26.x.

**Developer Mode appears only when you need it.** Pressing Run produced "Developer Mode disabled". Only then did the toggle show up on the watch. Enable, restart, confirm. Every step of this setup hides its switch until you've already failed once.

**HealthKit works on a free account.** The Xcode-managed provisioning profile carried `com.apple.developer.healthkit = true`. The catch: free profiles expire after 7 days, so the apps need reinstalling weekly. For a project used a few nights at a time, that's nothing.

**Symbols hell.** Apple's symbol download for watchOS 26.6.1 returned HTTP 403. Xcode fell back to copying the OS library symbols from the watch over Wi-Fi, and that copy kept climbing to about 15% and resetting to 0%. Unticking "Debug executable" in the scheme did not stop it. The side-step: let Xcode (or `xcodebuild`) build, then install and launch directly:

```sh
xcrun devicectl device install app --device <watch-id> "path/to/RelicHR Watch App.app"
xcrun devicectl device process launch --device <watch-id> <bundle-id>
```

Seconds instead of forever. `scripts/deploy.sh` wraps exactly this.

**One more lap for the iPhone.** The first scripted install failed with "This provisioning profile cannot be installed on this device": the free profile listed only the watch, because the earlier watch-only project never registered the phone. `xcodebuild -allowProvisioningDeviceRegistration` with an explicit `-destination` registers the device it builds for, so the script builds once per device. The next install worked and the launch was refused instead, because the phone hadn't trusted the developer account yet. One tap in Settings fixed that.

**Plot twist: a watch app can't be a Bluetooth sensor.** The plan was watch-only. The watchOS 27.2 SDK marks `CBPeripheralManager`'s initializers, plus `CBMutableService` and `CBMutableCharacteristic`, `API_UNAVAILABLE(watchos)`. It's a compile error, not a runtime surprise. So the phone became the relay. HeartBLE's "watch only" claim can't be done with the public API, so don't take it as proof otherwise.

**What the watch actually delivers.** Live heart rate from an `HKWorkoutSession` arrives every **4–6 seconds**, not about once a second as the original design assumed. It keeps flowing with the wrist down, thanks to the Workout processing background mode. That's plenty for session- and mission-level questions (orbiter vs mission, drift over a long survival, recovery after a bad moment). A heart rate dip right at a reward reveal, which lasts about half a second, is very unlikely to be visible.

**Afterwards:** stealth mode went back on, and deploying to the already-paired watch still worked. It seems to block only the first discovery. If the watch ever vanishes from Xcode, check it first.

## Using it

### Layout

```
watch/
  RelicHR.xcodeproj
  RelicHR/              iOS relay app: WatchConnectivity in, BLE Heart Rate Service out
  RelicHR Watch App/    watch app: HKWorkoutSession, sends each reading to the phone
  scripts/deploy.sh     build + install + launch, no Xcode run step
  scripts/uninstall.sh  remove both apps and the local build output
  tools/listen_hr.py    Mac-side listener for any standard heart rate sensor
  local.env.example     copy to local.env (gitignored)
```

### One-time setup

1. Install Xcode from the App Store and add the **watchOS** and **iOS** platforms (first launch, or Settings → Components).
2. Sign in under Xcode → Settings → Accounts. This creates your free Personal Team.
3. Point the command-line tools at Xcode:
   ```sh
   sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
   ```
4. Plug the iPhone in by cable, unlock it, tap **Trust**, then turn on Developer Mode on the phone.
5. Turn off the firewall's stealth mode until the watch has shown up once: System Settings → Network → Firewall → Options.
6. Configure local settings, which keep your team ID and bundle IDs out of git:
   ```sh
   cp watch/local.env.example watch/local.env
   ```
   Set `DEVELOPMENT_TEAM` (your 10-character team ID; `local.env.example` has a one-liner that reads it from a provisioning profile) and `BUNDLE_ID_PREFIX` (reverse-DNS, unique to you, since free accounts need globally unique bundle IDs).
7. Run `watch/scripts/deploy.sh`. If the watch reports Developer Mode disabled, that failed attempt is what makes its toggle appear: enable it, let the watch restart, and run the script again.
8. If a device refuses to launch the app ("Untrusted Developer", or the script says so), trust your account on that device under Settings → General → VPN & Device Management.

### Deploying

```sh
watch/scripts/deploy.sh          # both apps
watch/scripts/deploy.sh phone    # iPhone relay only
watch/scripts/deploy.sh watch    # watch app only
```

It builds each app for its device with `xcodebuild -allowProvisioningUpdates -allowProvisioningDeviceRegistration` (which needs your account signed in to Xcode once), installs on the connected iPhone and its paired watch with `devicectl`, and launches both. Rerun it weekly when the free profile expires.

### A session

1. Wear the watch. Open the iPhone app and keep it in the foreground.
2. Tap **Start** on the watch.
3. On the Mac, from your own terminal (macOS asks that terminal app for Bluetooth permission; needs [uv](https://docs.astral.sh/uv/)):
   ```sh
   uv run watch/tools/listen_hr.py
   ```
   It prints each reading with the Mac's UTC timestamp, the gap since the last one, the raw bytes, and RR intervals if the sensor sends any. It works with any standard heart rate sensor, not just this one.
4. Tap **Stop** on the watch when done. The workout is discarded, so nothing is saved to Health.

### Putting it away

```sh
watch/scripts/uninstall.sh
```

It removes the watch app, then the iPhone app, and deletes `watch/build/`. It's safe to re-run, and `deploy.sh` brings everything back. The rest is by hand, because no script can do it:

1. Turn Developer Mode off on the watch and the iPhone: Settings → Privacy & Security → Developer Mode. Each one restarts. If the toggle has disappeared when you come back, the setup steps above bring it back.
2. Leave the firewall's stealth mode on.
3. There's nothing to revoke. Free signing profiles expire on their own after 7 days.

## Status

- Verified: both apps build with `xcodebuild`, and `scripts/deploy.sh` installs and launches them on the devices above, without Xcode's Run button.
- **Verified end to end (watch → phone → Mac):** `listen_hr.py` received standard 0x2A37 notifications (flags `0x00`, 8-bit BPM, no RR intervals) every 3.96–5.10 s. Actual heart rate values are deliberately left out of this repo; see "Heart rate is health data" in the root `CLAUDE.md`.
- **Lag** (phone receipt minus the end of HealthKit's measurement window) is about **1 s with the iPhone unlocked and about 5 s locked**. It still relays when locked, but keep the phone app open: the app already stops the screen from locking while it's in front.
- The first relay attempt delivered nothing; after a redeploy that relaunched both apps (iPhone first), it worked. The cause wasn't pinned down. Both screens now show WatchConnectivity state (paired, watch app installed, reachable, last error), so check those first if it happens again.
- Still to do: the Mac-side Go producer and the pipeline changes for a second `source`, which is phase 3a work still to be specced.
