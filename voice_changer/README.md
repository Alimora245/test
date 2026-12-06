# مغيّر الصوت (Voice Changer)

Android app that changes the voice in a video into a cloned voice. You talk in the video, and the app swaps your voice for the cloned one, keeping your words, timing and tone.

It uses [ElevenLabs](https://elevenlabs.io) for the voice: their voice cloning makes the voice from a few minutes of recordings, and their speech-to-speech model turns your speech into that voice. Clone only the voice of someone who has agreed to it.

## What you need

1. An ElevenLabs account on a plan that includes voice cloning.
2. An API key: on elevenlabs.io, open Settings → API Keys.
3. Clear recordings of the person's voice, 1 to 5 minutes in total, with no music or noise.

## How it works

1. Paste the API key, then either pick a voice already in your account or clone a new one from recordings.
2. Pick a video from the gallery or record one.
3. Tap "غيّر صوتي". The app takes the sound out of the video (FFmpeg), sends it to ElevenLabs, and puts the new voice back on the video.
4. Watch the result and save it to the gallery.

The API key is stored on the phone (shared preferences). ElevenLabs charges per character/minute of audio converted, so long videos use more credit.

## Files

- `lib/eleven_labs.dart`: ElevenLabs API calls (list voices, clone a voice, speech to speech)
- `lib/media_tools.dart`: FFmpeg commands to take out and replace a video's sound
- `lib/settings.dart`: saved API key and chosen voice
- `lib/main.dart`: the screen

GitHub Actions builds an APK on every push to `main` that changes this folder (workflow `Build Voice Changer APK`).
