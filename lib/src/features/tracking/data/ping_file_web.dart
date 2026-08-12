import 'ping_file.dart';

/// Web: there is no ping file, and there is nothing to buffer.
///
/// The buffer exists to hold fixes captured by the foreground service while the
/// handset has no signal. A browser tab captures no fixes at all — the web
/// courier's positions come from OwnTracks, which does its own buffering and
/// posts straight to the backend.
///
/// Returning `null` puts [PingBuffer] into the memory-only mode it already has for
/// tests and for a failed filesystem, so nothing downstream needs a web branch.
/// The buffer simply stays empty.
Future<PingFile?> openPingFile(String fileName) async => null;
