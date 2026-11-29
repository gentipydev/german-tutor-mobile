# german_tutor_mobile

## Running

```sh
cp .env.example .env   # once, then fill in the values
flutter run
```

All settings (backend URL, Supabase, Google client IDs, the expression
tour's options) live in `.env`. The file is bundled as an asset and read at
startup by `lib/config/env.dart` (flutter_dotenv). After editing it, stop the
app and run it again.

The app won't start if a required key is missing or empty; the console names
the key. Without a `.env` at all, the build fails with
"No file or variants found for asset: .env".

`.env` ships inside the app, so put only public values in it, never server
secrets.
