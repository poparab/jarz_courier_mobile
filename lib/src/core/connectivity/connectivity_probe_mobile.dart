import 'dart:io';

/// Native probe: a DNS lookup, not `connectivity_plus`.
///
/// "Attached to a cell tower" and "packets reach the ERP" are different facts and
/// only the second one matters here. Egyptian mobile data routinely reports a live
/// connection while nothing gets through.
Future<bool> probeConnectivity() async {
  try {
    final result = await InternetAddress.lookup('one.one.one.one')
        .timeout(const Duration(seconds: 5));
    return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
  } catch (_) {
    return false;
  }
}
