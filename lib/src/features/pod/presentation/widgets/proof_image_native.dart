import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/captured_file.dart';

/// Renders a captured proof from disk.
Widget buildProofImage(
  CapturedFile file, {
  required double height,
  required Widget fallback,
}) {
  final path = file.path;
  if (path == null) return fallback;
  return Image.file(
    File(path),
    height: height,
    width: double.infinity,
    fit: BoxFit.cover,
    // A proof we cannot render is a proof we should not claim to hold.
    errorBuilder: (_, _, _) => fallback,
  );
}
