# Tal Cual

A Mac dictation app: hold a key, talk, let go, and the text lands where the cursor is (Slack, Mail, a terminal, a text editor). Everything runs on the Mac. No audio leaves it, and no text either unless you turn on iCloud for your notes or history. No account, no subscription.

It writes down exactly what you said. There's no AI step that rewrites or "cleans up" your words; the only changes are the ones you set up yourself (replacements, and optionally removing "uh" and "um").

There's also an [iPhone and iPad app](ios/README.md) for spoken notes, which you build and install yourself.

*Tal cual* is Spanish for "just as it is". The app was called Vocal, and Recado in version 0.3. The new one keeps your history, replacements, models and permissions.

## Languages

Built in, with no setting to change: Tal Cual works out which of these you're speaking.

> English, Spanish, Bulgarian, Croatian, Czech, Danish, Dutch, Estonian, Finnish, French, German, Greek, Hungarian, Italian, Latvian, Lithuanian, Maltese, Polish, Portuguese, Romanian, Russian, Slovak, Slovenian, Swedish and Ukrainian.

English and Spanish are the ones tested most, including Spanish words and place names inside English sentences. Accuracy varies by language; see the [model card](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) for each one.

**Galician** is an optional download (1.5 GB) in Settings › General, and you choose it as you speak: hold **Globe with Option or Control**. It uses [Proxecto Nós](https://huggingface.co/proxectonos/whisper-large-v3-turbo-gl-v1.0)'s Galician speech model. It takes about a second after you let go, writes Spanish as Spanish rather than turning it into Galician, and writes numbers as words ("mil cincocentos").

## Download

Get **TalCual-x.y.z.zip** from [Releases](https://github.com/amongthestones/tal-cual/releases/latest), unzip it and drag **Tal Cual** to Applications. It's signed with a Developer ID and notarized by Apple, so it opens like any other app. The speech model for the built-in languages is inside it (that's why the download is about 560 MB), so Tal Cual doesn't need the internet. The one exception is the optional Galician model, downloaded only when you ask for it.

Needs macOS 15 or later on a Mac with Apple Silicon (M1 or newer).

## First launch

Tal Cual lives in the menu bar (a waveform icon); its Dock icon only shows while the notes and history window is open. On first launch it asks for three permissions, one at a time:

1. **Microphone**, to hear you. Click Allow.
2. **Input Monitoring**, to notice when you hold the key. macOS opens System Settings; turn on Tal Cual.
3. **Accessibility**, to paste the text with ⌘V. Turn on Tal Cual in the same way.

Tal Cual notices each switch by itself. If macOS asks you to quit and reopen Tal Cual, or the menu says **Restart Tal Cual to finish setup**, choose **Restart Tal Cual** in the menu. When the menu bar icon is a plain waveform, it's ready: click into any text field, hold Globe (fn), talk, and let go.

## Build from source

You need the Xcode command line tools with Swift 6.2 (`xcode-select --install`, or Xcode 26). The dark icon needs the full Xcode; without it you get the light one.

```sh
git clone https://github.com/amongthestones/tal-cual.git
cd tal-cual
./scripts/install-model.sh    # downloads the speech model once (about 630 MB) into ~/Library/Application Support/Tal Cual
./scripts/package-app.sh      # builds, signs and installs /Applications/Tal Cual.app
open "/Applications/Tal Cual.app"
```

`package-app.sh` signs with your Developer ID or Apple Development certificate if you have one, so macOS keeps the permissions across rebuilds. Without one it signs ad hoc, and you'll have to grant the permissions again after each rebuild. `swift test` runs the tests. Syncing notes also needs a paid developer account: run `./scripts/make-icloud-profile.sh` once before it, with your own app ID and iCloud container in place of these.

## Using it

- **Hold Globe (fn)**, talk, let go. Recording starts after a beat (0.25 s); the text is pasted where the cursor is.
- **Hold Globe with Option or Control** for Galician, once its model is downloaded. The menu says "Listening (Galician)…".
- **Double-press Globe** for hands-free. Press it again to stop, or Esc to cancel.
- A quick tap never starts Tal Cual, so Globe keeps its macOS job (switching the keyboard, emoji). Globe with another key (a shortcut) cancels too.
- A small panel at the bottom of the screen shows your voice level while it listens, and tells you when the microphone sends no sound (a closed MacBook lid, for example). You can turn it off in Settings.
- The menu bar icon shows the state: waveform (ready), filled waveform circle (listening; macOS adds its own mic indicator), dots (writing it out), triangle (something needs fixing; the menu says what).

If macOS also acts on Globe after a long hold, set System Settings > Keyboard > Press Globe key to: Do Nothing, or switch Tal Cual's key to right Option or right Command in Settings.

### Where your words go

- **Another app in front:** the text is pasted there, and History keeps a record.
- **New Note, or Tal Cual's own window in front:** nothing is pasted. The text is saved in Notes.

The welcome window says the same the first time you open the app; **How Tal Cual Works** in the menu brings it back.

<img src="docs/welcome.png" alt="The welcome window: write in any app, make a note, and what happens on iPhone and iPad" width="420">

### Notes

Choose **New Note** in the menu, or ⌘N in the notes window, and talk. Press the dictation key or **Finish** to stop, or Esc to cancel. Instead of being pasted, the text is saved as a note, and the notes window opens on it. Holding the key while that window is in front, with no cursor in a note, makes a note too.

**Notes** opens the window: every note by day, with search. Click into a note to edit it. Each one is a Markdown file named by date, so you can also open them in any text editor. Deleted notes go to the Trash.

<img src="docs/notes.png" alt="Tal Cual's notes window: a sidebar of notes by day with search, and the selected note" width="640">

**Sync notes with iCloud**, in Settings, is off until you turn it on. It keeps the notes in a Tal Cual folder in iCloud Drive, the same on your Mac, iPhone and iPad. The notes you already have are copied there, and the originals stay on the Mac in a "Notes before iCloud" folder next to where they were. If two devices change the same note before they've synced, you get both versions as separate notes. Turning it off copies the notes back to the Mac and leaves the ones in iCloud alone.

### History

**History**, in the menu or the switch at the top of that window's sidebar, lists everything you've dictated into other apps, by day with search. Select a dictation to read it in full, save it as a note, copy it, share it or delete it. Deleting asks first, because it can't be undone. The list is read from `history.txt` (see [Files](#files)).

**Show history on iPhone and iPad**, in Settings, is off until you turn it on. It keeps a copy of this Mac's `history.txt` in iCloud Drive (Tal Cual > History), so you can read, search and copy your dictations in Tal Cual on those devices. Each Mac has its own file there. Delete dictations on the Mac they came from; the copy follows. Turning it off removes the copy.

<img src="docs/history.png" alt="Tal Cual's history: a sidebar of dictations by day with search, and the selected dictation" width="640">

### Menu

- **Status**, with the key drawn as its SF Symbol.
- **New Note**, **Notes** and **History** (see above).
- **Copy Last Dictation**: for when the paste went to the wrong place.
- **How Tal Cual Works**: the welcome window.
- **Settings…** (⌘,)

### Settings

- **General**: dictation key (Globe, right Option or right Command), the Galician model (download or remove), remove "uh" and "um" (off by default; plain removal of uh, um, erm, hmm and ehm, and of eh and hum between commas, so "¿eh?" stays), the listening panel, syncing notes with iCloud and showing history on iPhone and iPad (both off by default), open at login.
- **Replacements**: a table of what Tal Cual writes and what you want, for names it can't know ("Coruna" → "Coruña"). Whole words, capitals on the left don't matter, applies to the next dictation. It's saved to `replacements.txt`, which you can also edit by hand (Show File).

<p>
  <img src="docs/settings-general.png" alt="Tal Cual's General settings: dictation key, remove uh and um, open at login" width="420">
  <img src="docs/settings-replacements.png" alt="Tal Cual's Replacements settings: a table of what Tal Cual writes and what you want" width="420">
</p>

`open "/Applications/Tal Cual.app" --args --settings 1` opens straight to a Settings tab (0 General, 1 Replacements), `--menu` opens the menu bar menu, `--listen` shows the listening panel for a few seconds, and `--notes <folder>` opens the notes window on another folder, for checking them after changes (a `history.txt` in that folder is shown as History). `--history` opens the window on History.

## Files

Everything lives in `~/Library/Application Support/Tal Cual/`:

| File | What it is |
|---|---|
| `Models/parakeet-ultra/` | The speech model, for builds from source (a downloaded Tal Cual carries its own) |
| `Models/nos-turbo-gl/` | The Galician model, once downloaded |
| `replacements.txt` | Your find-and-replace rules |
| `Notes/` | Your notes, one `.md` file each (in iCloud Drive > Tal Cual > Notes with sync on) |
| `history.txt` | Everything you've dictated, except notes, one per line with the time |
| `talcual.log` | State changes and errors, never what you said |

## Troubleshooting

- **Nothing happens when I hold the key.** Open the menu: the first line says what's missing. "Needs Input Monitoring" or "Needs Accessibility" comes with a button to the right page of System Settings. If both switches are on and it still doesn't react, choose Restart Tal Cual, or quit and open it again.
- **The switch is on in System Settings, but Tal Cual still says it needs that permission.** The switch belongs to an older copy of Tal Cual signed differently (a build from source, say). Select Tal Cual in that list, remove it with −, then choose Restart Tal Cual and turn it on again when asked.
- **It listens, but nothing is pasted.** Check the microphone in System Settings > Sound > Input. On a MacBook with the lid closed, the built-in microphone sends only silence. `talcual.log` (see Files) shows "peak 0.000" when the mic gave silence.
- **The text went to the wrong place.** Choose Copy Last Dictation and paste it yourself.
- **Globe also switches the keyboard or opens emoji.** Quick taps go to macOS on purpose. If macOS acts after a long hold too, set System Settings > Keyboard > Press Globe key to: Do Nothing, or pick right Option or right Command in Tal Cual's Settings.
- **A name keeps coming out wrong.** Add it in Settings > Replacements.

## Uninstall

1. Quit Tal Cual from its menu and drag it from Applications to the Trash.
2. Delete `~/Library/Application Support/Tal Cual` (your notes, history, replacements and, for builds from source, the model).
3. In System Settings > Privacy & Security, remove Tal Cual from Microphone, Input Monitoring and Accessibility.

## How it works

| File | Job |
|---|---|
| `KeyWatcher.swift` | Listen-only event tap: sees the trigger key, never blocks or changes keys |
| `PressLogic.swift` | Hold, tap, double-press and cancel rules (tested) |
| `Recorder.swift` | Microphone into memory; only runs while recording |
| `Transcriber.swift` | Parakeet Ultra through FluidAudio (`loadLocal`, never downloads) |
| `GalicianTranscriber.swift` | The Galician model through WhisperKit (loaded from disk with downloading turned off) |
| `GalicianDownload.swift` | The Galician model download: only on request, checked against a SHA-256 fingerprint before it's installed |
| `TextRules.swift` | Replacements and filler removal (tested) |
| `Paster.swift` | Copy, ⌘V, then restore the old clipboard |
| `ListeningPanel.swift` | The panel with your voice level while it listens |
| `NoteStore.swift` | The note files and iCloud sync (shared with the iPhone and iPad app; tested) |
| `HistoryStore.swift` | Reads and deletes the dictations in `history.txt`, and keeps the iCloud copy (tested) |
| `HistoryEntry.swift` | The history file format and iCloud folder (shared with the iPhone and iPad app; tested) |
| `NotesWindow.swift` | The window with notes and history |
| `MainMenu.swift` | The menus while a Tal Cual window is open |
| `SettingsWindow.swift` | The Settings window |
| `WelcomeWindow.swift` | The welcome window |

The app icon is `Resources/AppIcon.icon` (light and dark; open it in Icon Composer), shared with the iPhone and iPad app in `ios/`. `Resources/AppIcon.png` is the light one, for builds made without Xcode, and macOS 15 always shows the light one.

**Network.** With both iCloud settings off, Tal Cual's only network request is the Galician model download, made when you click Download in Settings; it fetches a zip from this repo's [Galician model release](https://github.com/amongthestones/tal-cual/releases/tag/galician-model-1) and checks its fingerprint before installing it. With them on, your notes or history go through your own iCloud Drive, which macOS does the sending for. Nothing else you say or dictate is ever sent. Both speech libraries load their models from disk only. The app isn't sandboxed (an event tap and posting ⌘V need that), so the guarantee comes from the code rather than a sandbox. To check it yourself: `lsof -a -i -p $(pgrep -x TalCual)` should print nothing.

## Why Parakeet Ultra

Picked by running real dictation through three models side by side. On recordings with English, Spanish and Galician place names, Parakeet Ultra and Desert Ant's Voz (both Parakeet v3 underneath) got technical terms like "GUIDs" and "SaaS" and the Galician names right, in about 0.1 s per clip. Whisper large-v3 turbo was better with Spanish accents but split "GUIDs" in two, misspelled a Galician name, rewrote "gonna" as "going to" when given a word list, and took 1 to 1.6 s. Voz's word list changed nothing and its SDK reports each model load to Desert Ant's server, so Parakeet Ultra (Apache 2.0 library, no reporting) won.

## Later

- Galician: a faster model, if a Galician Parakeet appears; numbers as digits.
- FluidAudio's vocabulary boosting, if replacements aren't enough.

## Credits and license

Tal Cual is MIT licensed (see `LICENSE`).

- Speech recognition by [FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache 2.0).
- The model is [Parakeet Ultra](https://huggingface.co/FluidInference/parakeet-ultra-coreml) (CC BY 4.0), Moondream's post-training of NVIDIA's [Parakeet TDT 0.6B v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3). It isn't in this repository: `install-model.sh` downloads it for builds from source, and release builds include it.
- Galician is [whisper-large-v3-turbo-gl](https://huggingface.co/proxectonos/whisper-large-v3-turbo-gl-v1.0) by Proxecto Nós (Universidade de Santiago de Compostela), Apache 2.0, converted to Core ML with Argmax's [whisperkittools](https://github.com/argmaxinc/whisperkittools) and run with [WhisperKit](https://github.com/argmaxinc/WhisperKit) (MIT).
