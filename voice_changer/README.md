# مغيّر الصوت (Voice Changer)

Android app that changes the voice in a video into another person's voice. You talk in the video, and the app swaps your voice for theirs, keeping your words and timing. Use it only with the voice of someone who has agreed to it.

## How it works

The app uses [Seed-VC](https://huggingface.co/spaces/Plachta/Seed-VC), an open-source voice conversion model, through its free demo on Hugging Face. It needs one 10–25 second recording of the target voice. Free GPU time per day is limited; a free Hugging Face access token (Settings → Access Tokens on huggingface.co) gives more. The demo can be asleep, busy or changed by its owner. Recordings are uploaded to that public demo. Another Gradio voice conversion Space can be used by putting its URL in the advanced settings.

1. **The new voice:** pick a recording of the person and confirm they agree.
2. **The video:** pick one from the gallery or record one. Short videos (under a minute) work best.
3. **The magic:** tap "Change my voice". The app takes the sound out of the video (FFmpeg), sends it to the service, and puts the new voice back on the video. Then save it to the gallery.

## Features

- **Two modes.** *Effects* (the default) works on the phone with no internet and no limit: robot, chipmunk, monster, cave echo, radio, underwater, alien, stadium and reverse. *AI voice* turns your voice into the voice in a short sample, through the free online service.
- **Noise cleanup.** An optional switch removes background noise before the change.
- **Before and after.** Once done, switch the player between the original and the new voice.
- **Save and share.** Save to the gallery, or share straight to any app.
- **My videos.** Every finished video is kept in the app (top button) to play, share, save or delete.
- **Intro.** Three short pages on first launch; settings can show them again.
- **Privacy and rating.** Settings explain what leaves the phone, and open the store page. After the second good result the app asks once for a rating (Google Play decides whether to show it).

## Look and language

- 25 languages: Arabic, English, Spanish, Portuguese, French, German, Italian, Russian, Turkish, Persian, Urdu, Hindi, Bengali, Indonesian, Malay, Chinese, Japanese, Korean, Vietnamese, Thai, Dutch, Polish, Ukrainian, Filipino and Swahili. Arabic, Persian and Urdu are right to left. The app follows the phone's language (English if it doesn't have it); the 🌐 button opens a searchable list. The name under the icon is also translated.
- Texts are in `lib/l10n/translations.dart`. To add a language, add a block with every key, add its name to `languageNames`, and run the tests: they check that every language has every text and that the screen fits in each one.
- Light, dark or automatic theme: the sun/moon button or the settings sheet.
- Violet, pink and aqua colours that match the launcher icon.

## Files

- `lib/main.dart`: the screen and its widgets
- `lib/l10n.dart` and `lib/l10n/translations.dart`: all text in 25 languages
- `tool/android_app_names.dart`: writes the app's name in every language for Android (run by the APK workflow)
- `lib/theme.dart`: colours and the light and dark themes
- `lib/free_voice.dart`: the voice service (Gradio API on Hugging Face Spaces)
- `lib/effects.dart`: the offline effects (FFmpeg filters)
- `lib/history.dart`: My videos
- `lib/media_tools.dart`: FFmpeg commands to take out and replace a video's sound
- `lib/settings.dart`: saved settings
- `assets/icon/`: the launcher icon

GitHub Actions builds an APK on every push to `main` that changes this folder (workflow `Build Voice Changer APK`).

## Firebase App Distribution

Pushes to `main` (and manual runs of the **Build Voice Changer APK** workflow) upload the APK to
Firebase App Distribution. It needs:

- The `FIREBASE_SERVICE_ACCOUNT` secret: the service account JSON key (role *Firebase App Distribution Admin*).
- An Android app registered in that Firebase project with package `com.example.voice_changer`.
- Optional repo variables: `FIREBASE_APP_ID` (skips the lookup by package name),
  `FIREBASE_TESTER_GROUPS` (e.g. `testers`) and `FIREBASE_TESTERS` (comma-separated emails).
