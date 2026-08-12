import 'package:flutter/material.dart';

import '../../data/captured_file.dart';

/// Renders a captured proof from memory.
///
/// `Image.memory`, not `Image.network(blobUrl)`: the bytes are already in hand,
/// and a blob URL is revoked when the tab navigates, which would leave a queued
/// proof previewing as a broken image while the upload itself still worked.
Widget buildProofImage(
  CapturedFile file, {
  required double height,
  required Widget fallback,
}) {
  final data = file.data;
  if (data == null) return fallback;
  return Image.memory(
    data,
    height: height,
    width: double.infinity,
    fit: BoxFit.cover,
    errorBuilder: (_, _, _) => fallback,
  );
}
