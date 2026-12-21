import 'package:flutter/foundation.dart';

/// True only for the native iPhone app.
///
/// `defaultTargetPlatform` is `iOS` for Safari too, so the web guard is not
/// optional: the web build on an iPhone must keep the OwnTracks fallback and the
/// "no native tracking" behaviour, while the native build replaces both.
bool get isNativeIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
