# Fluxer translated Android APK

The **Android translated APK** GitHub Actions workflow builds the translated OSS app for ARM64. It has no signing secrets: the APK uses the repository's debug certificate, installs alongside the official Fluxer app, and can be updated by installing a later artifact from the same source.

## Build and download

1. Push the changes to a GitHub branch you can run Actions on. If you do not have write access to `fluxerapp/flutter_client`, use a fork.
2. In that repository, open **Actions → Android translated APK → Run workflow** and select the branch containing these changes.
3. When the run succeeds, open it and download the **fluxer-translated-android-arm64** artifact. GitHub keeps the artifact for 30 days.
4. Extract the downloaded ZIP and use `app-translatedunifiedpush-release.apk`.

## Install and update

On a Samsung Galaxy S23 or another ARM64 device, open the APK from Downloads and allow the file manager or browser to install apps when Android prompts. The translated app has the package ID `com.fluxer.translated`, so it can sit next to the official Fluxer app. Install a newer artifact from the same branch over it to update it.

The build is signed for direct installation with the repository debug certificate. It is not a Play Store release and cannot replace the official `com.fluxer` app.
