# Tal Cual for iPhone and iPad

Press the button and talk, and what you said becomes a note. The speech model runs on the device, so it works offline. Nothing you say is sent anywhere, unless you turn on iCloud sync for your notes. English and Spanish are the languages tested. Galician is only in the Mac app.

It isn't on the App Store or TestFlight: you build it with Xcode and install it on your own devices.

<img src="../docs/iphone.png" alt="Tal Cual on the iPhone: notes grouped by day, a search field and the talk button" width="280">

## Install it

You need Xcode 26 or later, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`), and an iPhone or iPad on iOS 26 or later.

1. Sign in to your Apple account in **Xcode > Settings > Accounts**.
2. On the device, turn on **Settings > Privacy & Security > Developer Mode**, then connect it to the Mac.
3. In `ios/project.yml`, change `DEVELOPMENT_TEAM` to your own team ID, and `PRODUCT_BUNDLE_IDENTIFIER` to a name of your own. Syncing notes needs a paid team and an iCloud container of your own: replace `iCloud.com.amongthestones.recado` there and in `NoteStore.swift`. With a free account, delete the `entitlements` block; everything but sync works.
4. From the top of the repo:

   ```sh
   ./scripts/install-model.sh    # once; skip it if you've built the Mac app
   cd ios
   xcodegen                      # makes TalCual.xcodeproj; run it again after changing project.yml
   open TalCual.xcodeproj
   ```

5. Choose your device at the top of the Xcode window and press **Run** (⌘R). The speech model (about 600 MB) goes inside the app, so the first install takes a while.

The app stops opening when its signing profile expires: after a year with a paid developer account, or 7 days with a free one. Run it from Xcode again to renew it. Installing over the old copy keeps your notes; deleting the app deletes them.

## Use it

- **Hold** the button, talk, and let go. Slide up before letting go to cancel.
- **Or tap** it, talk, and tap again to stop. **Cancel** throws the recording away.
- The note appears in the list and is copied, ready to paste somewhere else. You can turn off copying in Settings.
- Open a note to edit, copy, share or delete it. Swipe a note in the list to copy or delete it.
- Leaving the app while it's listening ends the dictation and saves it.
- With **Show history on iPhone and iPad** on in the Mac app's Settings, a Notes / History switch appears at the top. History is what you've dictated on the Mac, to read, search, copy or save as a note.
- Settings can also remove "uh" and "um".

The first time you open the app after installing or updating it, the model takes about 15 seconds to get ready (on an iPhone 13 Pro). You can talk right away; the text waits for it. After that it loads in under a second.

## Limits

- Notes stay on each device until you turn on **Sync Notes with iCloud** in Settings, on every device you want them on.
- There are no replacements yet; those are only in the Mac app.
- iOS doesn't let a keyboard use the microphone, so Tal Cual can't type into other apps. Copy and paste instead.

## Working on it

`Recorder.swift`, `TextRules.swift`, `Transcriber.swift`, `NoteStore.swift` and `HistoryEntry.swift` are shared with the Mac app and live in `../Sources/TalCual`. The icon is shared too.

| File | Job |
|---|---|
| `Sources/TalCualApp.swift` | The screens and the talk button |
| `Sources/Dictation.swift` | Microphone, model and saving the note |
| `Sources/MacHistory.swift` | History from the Mac |
| `UITests/HistoryTests.swift` | Opening a dictation from the Mac, with a sample file |
| `UITests/TalkButtonTests.swift` | Real presses on the button: tap, hold, cancel |
| `check.sh` | Builds for devices and runs those tests on two simulators, named `Vocal-iPhone` and `Vocal-iPad` |
| `time-model.sh` | Times the model on a device with a recorded clip |

The simulators listen through the Mac's microphone, so the tests may record a few seconds of the room.

Notes are Markdown files in the app's Documents folder, named by date. `talcual.log`, next to them, holds timings and errors, never what you said. The exception is a clip timed with `time-model.sh`, whose text is logged.
