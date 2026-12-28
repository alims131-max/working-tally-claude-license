# UltraGBT

Your own AI robot. Chat with it, talk with it out loud, or ask it about a photo or PDF. Its face listens, thinks and talks along.

![The home screen, the voice chat and an answer about a PDF](docs/screens.webp)

## Run it

1. Install Flutter, if you don't have it yet:

   ```sh
   git clone https://github.com/flutter/flutter.git -b stable
   export PATH="$PWD/flutter/bin:$PATH"
   flutter doctor
   ```

2. Make a free Gemini API key in [Google AI Studio](https://aistudio.google.com/apikey).

3. Start the app from this folder:

   ```sh
   flutter pub get
   flutter run --dart-define=GEMINI_API_KEY=your_key
   ```

You can leave out `--dart-define` and paste the key into the app instead. Either way the key stays out of the source code.

`flutter build apk --release` makes an app file for Android phones. You find it in `build/app/outputs/flutter-apk`.

## Keep your key safe

- A key given with `--dart-define` is built into the app, and anyone who has the app file can dig it out. Use it only for yourself.
- To share the app, build it without a key. Each person can paste their own, or you can run the backend below.
- A key typed into the app is stored on the phone in the app's private storage. It is not encrypted. It is left out of Android backups.

## Your own backend

`backend/server.mjs` lets the app use OpenAI, any OpenAI-compatible open-source model, and web search. Those keys stay on your server. It needs Node 20.6 or newer and no packages.

```sh
cd backend
cp .env.example .env    # then fill in the keys you have
node --env-file=.env server.mjs
```

Set `APP_TOKEN` to a long random password before you put it online. Without it, anyone who finds the address can spend your credit. Use an `https://` address too.

In the app, open Settings, then "Keys and backend", and enter the address and the token. Then choose who answers under "Who answers". On a real phone, `localhost` means the phone itself, so use your computer's address, such as `http://192.168.1.5:3000`.

## Settings for `flutter run` and `flutter build`

| `--dart-define` | What it does |
|---|---|
| `GEMINI_API_KEY` | Your Gemini key |
| `GEMINI_MODEL` | Another Gemini model. The default is `gemini-flash-latest` |
| `ULTRAGBT_BACKEND` | The address of your backend |
| `ULTRAGBT_BACKEND_TOKEN` | The backend's `APP_TOKEN` |

## Good to know

- Photos and PDFs always go to Gemini, because the backend takes text only. Files can be up to 20 MB, and each question sends the chat's files again.
- The voice chat uses the phone's own speech services and listens in the phone's language. Answers in Hindi, Bengali, Punjabi, Gujarati, Tamil, Telugu, Kannada and Malayalam are read in that language if the phone has a voice for it.
- Google no longer updates the `google_generative_ai` package. `lib/ai/gemini_compat.dart` keeps it working with today's models.
- Before you publish the app in a store, change `com.example.ultra_gbt` to a name of your own and [set up signing](https://docs.flutter.dev/deployment/android).

## Tests

```sh
flutter test
cd backend && npm test
```
