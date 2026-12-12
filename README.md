# iBook Android

Application source for iBook, separate from the [learning library](https://github.com/mh313-2/iBook-s-Library).

Version 0.6.1. The source distribution is `iBook-Android-v0.6.1.zip`. Extract it before building locally. It includes the Android project, demo library, and validation tools.

Build locally with JDK 17, Android SDK 35 and Gradle 8.9: from the extracted `android` directory run `gradle :app:assembleDebug`. The APK is at `app/build/outputs/apk/debug/app-debug.apk`.

Cloud builds will be configured under Actions. Debug APKs are for personal testing; native build and device validation are pending. The library repository is public and no credentials belong in either repository.
