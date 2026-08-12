/// The three filesystem operations [PingBuffer] actually performs.
///
/// Narrow on purpose. `dart:io` does not exist in a browser, and the alternative
/// to this seam is a `dart:io` import reachable from `tracking_health.dart`, which
/// the diagnostics screen imports — so one `File` reference would pull the whole
/// UI into the native-only graph.
abstract interface class PingFile {
  /// Appends one line. The hot path: called once per fix.
  Future<void> appendLine(String line);

  /// Replaces the whole file. Used by trim and commit.
  Future<void> replaceAll(List<String> lines);

  Future<List<String>> readLines();

  /// Empties the file without deleting it.
  Future<void> truncate();
}
