# Car playback checks

Android Auto and CarPlay share the app's media handler. The root offers Live Radio, Continue Listening, Favourites and Downloads. Media IDs use the existing encoded episode URLs and the live session uses `live_stream`. Download metadata supports browsing without an archive request. Library editing stays on the phone.

## Provisioning for io.maido.bassdrive

Apple approval and a compatible profile remain unverified. Follow [Apple's CarPlay provisioning instructions](https://developer.apple.com/documentation/carplay/preparing-your-ios-app-for-carplay-development) to request the audio entitlement for the existing App ID, enable it and regenerate development and distribution profiles. Set the Runner target's Code Signing Entitlements to `Runner/CarPlay.entitlements` for approved local builds. The signed release workflow selects this file only if the supplied provisioning profile grants `com.apple.developer.carplay-audio`.

Android declares the [Android Auto media capability](https://developer.android.com/training/cars/media/auto) and uses the existing exported audio_service media browser.

## Results and remaining checks

- Passed automated media handler checks for a cold library, live selection, empty downloads, favourites, resume from an offline file and pause. The player suite also covers seek, reconnect and source changes.
- Passed unsigned iOS compilation and iPhone 18 Pro simulator launch on iOS 27.2. The phone showed the live title, schedule and transport controls.
- Pending [CarPlay Simulator](https://developer.apple.com/documentation/carplay/testing-your-app-in-carplay-simulator) checks with an entitled build.
- Pending Android build and [Desktop Head Unit](https://developer.android.com/training/cars/testing/dhu) checks. The validation host had no Android SDK or head unit.

On each car display, start with the phone app closed. Browse each section, select live, pause and resume at the live edge. Switch to a partially played favourite and seek from both displays. Check the title, position and pause state on the phone, lock screen and car. Interrupt playback, disconnect and reconnect the car and confirm a single session. Repeat with no network, an empty library and a downloaded set. Check that failed streams recover when connectivity returns. Track the results in [issue 55](https://github.com/v3rm0n/bassdrive-app/issues/55).
