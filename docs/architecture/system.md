# System integrations

## Diagnostics

| Id | Decision | Reason |
|---|---|---|
| ARQ-70 | The app log (`appLog`) is written to a fourth database, `log`, separate from `user`. It is not part of Export/Import (AJU-05) or of the system backup. In v1, `appLog` only writes to the console; the `log` database comes in v1.1, with Send diagnostics. | A corrupted `user` does not take the log down with it, and the log does not mix with the user data. |
| ARQ-71 | `log` keeps the last 30 days. Older rows are deleted on write. | Covers the usual gap between a problem and the user deciding to report it. |
| ARQ-72 | The log only leaves the device if the user sends it: Settings › About › Send diagnostics (AJU-06) opens the system email with the `log` attached. | No telemetry (OFF-03). The user sees the email before sending it. |

## System

| Id | Decision | Reason |
|---|---|---|
| ARQ-73 | Everything the app asks of the system goes through its own platform channel, in Swift and Kotlin: narration audio (ARQ-28), TTS, email, share sheet, file picker and opening a URL. No plugin packages. On Android the `audio` channel plays with ExoPlayer inside a Media3 `MediaSessionService` (`FOREGROUND_SERVICE_MEDIA_PLAYBACK`), exposing lock-screen/notification controls (−10 s, Play/Pause, +10 s, scrubber, story metadata and app icon), handling audio focus (pause without auto-resume on loss, duck on transient prompts) and becoming-noisy route changes, without `POST_NOTIFICATIONS`, from which Android 13+ exempts media sessions; on iOS, `AVAudioFile` decodes the Ogg Opus narration and an `AVAudioPlayerNode` plays it from the exact sample ([ADR 0004](../adr/0004-ios-narration-avaudioengine.md)), with `UIBackgroundModes: audio`, `MPNowPlayingInfoCenter`, `MPRemoteCommandCenter` (−10 s, Play/Pause, +10 s, scrubber), and interruption/disconnection pause without auto-resume (another route or format change plays on from the same position); the `.playback` session is in the default mode, so navigation prompts duck the narration (`.spokenAudio` lets them interrupt it). | A single mechanism for the system, with no dependencies, and each native call stays visible in the code. |
| ARQ-74 | Pronunciation (OFF-40) uses `AVSpeechSynthesizer` on iOS and `TextToSpeech` on Android, with an `it-IT` voice. The channel lists the voices with each system's offline flag. With no offline Italian voice, the button is disabled (OFF-41). | The system voice works without a network. |
| ARQ-75 | The email of Report error (LEI-09) and Send diagnostics (AJU-06) opens through the channel: `MFMailComposeViewController` on iOS and `Intent.ACTION_SEND` with an attachment through `FileProvider` on Android. On iOS with no account in the Mail app, the app warns that it needs a configured email app. | A `mailto:` link does not attach a file, and diagnostics need the attachment. A single mechanism for both emails. |
| ARQ-76 | The exported file (AJU-05) and the diagnostics attachment (ARQ-72) are generated with `VACUUM INTO` into a temporary file, deleted after sharing. | A consistent, compact copy with the database open, with no pending WAL or deleted rows. |
| ARQ-77 | `user` writes a fixed Postilla `PRAGMA application_id`. On import, the app opens the file read-only, checks the id, accepts a `user_version` lower than or equal to its own and runs the missing migrations (ARQ-32). A file from a newer app is refused with a notice. | Refuses any SQLite that is not Postilla's and accepts exports from old versions. |
| ARQ-78 | Before importing, the app keeps a copy of the current `user` (`VACUUM INTO`) in the app folder. Only the latest one stays, replaced on each import. Undo swaps `user` for it. | Covers the AJU-05 undo without the space growing. |
| ARQ-79 | Only `user` goes into the system backup (OFF-33). `dict`, `stories` with its story and audio folders, `tmp/`, the staging file, `log` and the undo copy stay out (`NSURLIsExcludedFromBackupKey` on iOS, backup rules on Android). | Content comes back from the seed and the next sync, and the user's iCloud does not get ~90 MB. Android Auto Backup has a 25 MB limit. |
