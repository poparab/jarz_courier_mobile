# Firebase config per flavor

The iOS app reads push (FCM) settings from `GoogleService-Info.plist`. The real
files are **git-ignored** (`ios/.gitignore`) and never committed. Put them here:

    ios/config/staging/GoogleService-Info.plist      bundle ID com.orderjarz.courier.staging
    ios/config/production/GoogleService-Info.plist   bundle ID com.orderjarz.courier

Create them in the Firebase console: Project settings -> Your apps -> Add app ->
iOS, using the bundle ID above, then download the plist. The BUNDLE_ID inside the
plist must equal the flavor's bundle ID or FCM registration fails.

## How it gets into the app

The "Copy GoogleService-Info.plist" Run Script build phase (Runner target) copies
`ios/config/<flavor>/GoogleService-Info.plist` into the app bundle. The flavor is
taken from the build configuration name (`Release-staging` -> `staging`); plain
`Debug`/`Release`/`Profile` use `production`.

If the file is missing the phase prints a **warning, not an error** and the build
continues. The app then starts without push: `lib/main.dart` asks the native side
whether the plist is bundled and skips Firebase if not, so a missing file never
crashes the app.

## CI

Write the plist from a secret before building, for example:

    mkdir -p ios/config/staging
    echo "$GOOGLE_SERVICE_INFO_STAGING_B64" | base64 --decode > ios/config/staging/GoogleService-Info.plist

## APNs

FCM on iPhone also needs the APNs authentication key (.p8) uploaded under Firebase
console -> Project settings -> Cloud Messaging -> Apple app configuration, once the
Apple Developer account exists. Without it tokens are issued but no push arrives.
