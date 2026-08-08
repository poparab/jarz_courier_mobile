package com.jarz.courier

import io.flutter.embedding.android.FlutterActivity

/**
 * Package MUST match `namespace` in build.gradle.kts (`com.jarz.courier`).
 *
 * The manifest declares this activity as `.MainActivity`, which Android resolves
 * against the namespace — so a class sitting in any other package resolves to
 * nothing and the app dies with ClassNotFoundException the moment the launcher
 * icon is tapped. Nothing catches this at build time: the Kotlin compiles, the
 * manifest merges, and the APK installs.
 */
class MainActivity : FlutterActivity()
