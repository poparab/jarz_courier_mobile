import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'ping_file.dart';

/// JSONL file in the app's support directory — the durable buffer the foreground
/// service appends to and the UI isolate drains.
class _NativePingFile implements PingFile {
  _NativePingFile(this._file);

  final File _file;

  @override
  Future<void> appendLine(String line) =>
      _file.writeAsString('$line\n', mode: FileMode.writeOnlyAppend);

  @override
  Future<void> replaceAll(List<String> lines) =>
      _file.writeAsString(lines.isEmpty ? '' : '${lines.join('\n')}\n');

  @override
  Future<List<String>> readLines() => _file.readAsLines();

  @override
  Future<void> truncate() => _file.writeAsString('');
}

/// Opens (creating if needed) the ping file. Throws on failure — the caller
/// degrades to memory and reports it.
Future<PingFile?> openPingFile(String fileName) async {
  final dir = await getApplicationSupportDirectory();
  final file = File('${dir.path}${Platform.pathSeparator}$fileName');
  if (!file.existsSync()) {
    await file.create(recursive: true);
  }
  return _NativePingFile(file);
}
