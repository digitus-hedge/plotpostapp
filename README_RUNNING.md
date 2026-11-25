# PlotPost – recovery package

This package is assembled from the ZIP you uploaded. That ZIP contained the Screen 1 authentication work and backend authentication files only. It did **not** contain the original feed, post creation/editing screens, profile screens, full Flutter platform folders, or the complete backend routes/models. To make the supplied authentication flow startable, this recovery package adds a Flutter entry point, required small support classes, a temporary BrowseScreen, and placeholder brand assets.

## Run the Flutter frontend (Windows)

1. Install Flutter and Android Studio (or Chrome for web).
2. Open PowerShell and enter the frontend folder:
   ```powershell
   cd path\to\plotpost\frontend
   ```
3. Generate the missing platform runner folders (Android/Web/etc.):
   ```powershell
   flutter create .
   ```
4. Install packages and check the project:
   ```powershell
   flutter pub get
   flutter analyze
   ```
5. Start in Chrome:
   ```powershell
   flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:5000/api
   ```
   Or run on Android emulator (the standard emulator host address is 10.0.2.2):
   ```powershell
   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5000/api
   ```

## Backend

The `backend` folder contains authentication-related code only. Create a local `.env` from `.env.example`, fill in MongoDB URI and a strong JWT secret, then:

```powershell
cd path\to\plotpost\backend
npm ci
npm start
```

The backend may require additional environment values for email reset and Google sign-in. Do not commit `.env` or share secrets.

## Important limitations

- `BrowseScreen` is deliberately a temporary placeholder; it is not the original PlotPost feed.
- Google sign-in requires valid OAuth client configuration.
- Login, registration, and password reset require a working backend and correctly configured environment variables.
- This package is a recovery/startup scaffold, **not a verified full-featured build**. Flutter was not available in the packaging environment, so `flutter analyze` / device builds could not be executed here.
- To restore the actual full app, the original complete Flutter `lib/`, `assets/`, and backend source folders are still needed.
