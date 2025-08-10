Drive Test Flutter App
======================

This is a ready-to-run Flutter project skeleton converted from your web UI. It:
 - Shows a dashboard for signal, speed, and location.
 - Uses Geolocator for GPS.
 - Uses Telephony to access cellular signal (Android only).
 - Uses Connectivity to read connection type.
 - Saves measurements to Firebase Firestore.

IMPORTANT: You must perform Firebase setup (google-services.json) for Android and configure AndroidManifest permissions.

Steps to use:
1. Install Flutter SDK (https://flutter.dev).
2. Copy this folder to your machine.
3. Put your Android Firebase config file at:
   android/app/google-services.json
4. Update android/build.gradle and android/app/build.gradle per Firebase docs (add google-services plugin).
5. Enable required Android permissions in android/app/src/main/AndroidManifest.xml:
   - ACCESS_FINE_LOCATION
   - ACCESS_COARSE_LOCATION
   - READ_PHONE_STATE
   - RECEIVE_SMS (if using telephony callbacks)
   - INTERNET
6. Run:
   flutter pub get
   flutter run

Building APK:
  flutter build apk --release
  The APK will be in build/app/outputs/flutter-apk/app-release.apk

Sharing:
 - Upload the APK to Google Drive, Dropbox, or GitHub Releases then share the link.
 - Or share this project zip with friends so they can build locally.

Notes:
 - Telephony plugin only works on Android and requires runtime permissions.
 - Signal metrics (RSRP/RSRQ) availability depends on device and Android API.
 - For iOS, Telephony plugin is not supported; use platform channels or native code.

Files included:
 - lib/main.dart  (main app UI & logic)
 - pubspec.yaml
 - README.md

If you want, I can add CI/build scripts or create a GitHub repo structure next.
