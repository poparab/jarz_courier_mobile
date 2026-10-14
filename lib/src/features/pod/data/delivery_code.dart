import 'package:flutter/services.dart';

/// Length of the customer's delivery code (`delivery_code_for_invoice`, 4 digits).
const int deliveryCodeLength = 4;

/// Maps one UTF-16 unit to an ASCII digit, or null if it is not a digit in any
/// of the scripts a courier's keyboard produces.
int? _digitOf(int unit) {
  if (unit >= 0x30 && unit <= 0x39) return unit - 0x30; // 0-9
  if (unit >= 0x0660 && unit <= 0x0669) return unit - 0x0660; // Arabic-Indic
  if (unit >= 0x06F0 && unit <= 0x06F9) return unit - 0x06F0; // Persian/Urdu
  return null;
}

/// Normalises whatever the courier typed to plain ASCII digits.
///
/// An Arabic keyboard types Arabic-Indic digits, the customer's SMS may show
/// either script, and the server compares ASCII — so a perfectly right code typed
/// on the "wrong" keyboard would burn one of only five attempts. Spaces,
/// direction marks and any other non-digit are dropped, which also makes a paste
/// of "1 2 3 4" work. Mirrors the server's own normalisation.
String normalizeDeliveryCode(String raw) {
  final out = StringBuffer();
  for (final unit in raw.codeUnits) {
    final digit = _digitOf(unit);
    if (digit != null) out.write(digit);
  }
  return out.toString();
}

/// A code that is ready to send: exactly [deliveryCodeLength] ASCII digits.
bool isCompleteDeliveryCode(String normalized) =>
    normalized.length == deliveryCodeLength;

/// Input formatter for the code field: normalises as the courier types and caps
/// at [deliveryCodeLength], so the field never shows a digit the server would not
/// read the same way.
class DeliveryCodeInputFormatter extends TextInputFormatter {
  const DeliveryCodeInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var text = normalizeDeliveryCode(newValue.text);
    if (text.length > deliveryCodeLength) {
      text = text.substring(0, deliveryCodeLength);
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
