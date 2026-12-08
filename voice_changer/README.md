# مغيّر الصوت (Voice Changer)

Android app that changes the voice in a video into another person's voice. You talk in the video, and the app swaps your voice for theirs, keeping your words and timing. Use it only with the voice of someone who has agreed to it.

## Two services

- **Free (default):** [Seed-VC](https://huggingface.co/spaces/Plachta/Seed-VC), an open-source voice conversion model, through its free demo on Hugging Face. It needs just one 10–25 second recording of the target voice. Free GPU time per day is limited. A free Hugging Face access token (Settings → Access Tokens on huggingface.co) gives more. The demo can be asleep, busy or changed by its owner, and quality is below the paid option. Recordings are uploaded to that public demo.
- **ElevenLabs (paid):** best quality. Needs a plan with voice cloning and an API key.

The app reads the free service's API from the service itself when it first connects. It looks for the endpoint that takes two audio files (your speech and the voice sample) and uses the service's defaults for the other settings. Another Gradio voice conversion Space can be used by putting its URL in the advanced settings.

## How it works

1. Choose the service and give it the voice: a recording for the free service, or an API key and voice for ElevenLabs.
2. Pick a video from the gallery or record one. Short videos (under a minute) work best on the free service.
3. Tap "غيّر صوتي". The app takes the sound out of the video (FFmpeg), sends it to the service, and puts the new voice back on the video.
4. Watch the result and save it to the gallery.

## Files

- `lib/free_voice.dart`: the free service (Gradio API on Hugging Face Spaces)
- `lib/eleven_labs.dart`: ElevenLabs API calls
- `lib/media_tools.dart`: FFmpeg commands to take out and replace a video's sound
- `lib/settings.dart`: saved settings
- `lib/main.dart`: the screen

GitHub Actions builds an APK on every push to `main` that changes this folder (workflow `Build Voice Changer APK`).

## Firebase App Distribution

Pushes to `main` (and manual runs of the **Build Voice Changer APK** workflow) upload the APK to
Firebase App Distribution. It needs:

- The `FIREBASE_SERVICE_ACCOUNT` secret: the service account JSON key (role *Firebase App Distribution Admin*).
- An Android app registered in that Firebase project with package `com.example.voice_changer`.
- Optional repo variables: `FIREBASE_APP_ID` (skips the lookup by package name),
  `FIREBASE_TESTER_GROUPS` (e.g. `testers`) and `FIREBASE_TESTERS` (comma-separated emails).
