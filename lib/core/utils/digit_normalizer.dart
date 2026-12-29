/// Converts Eastern Arabic (٠–٩) and Extended Arabic-Indic (۰–۹) digits
/// to ASCII `0`–`9`. Leaves all other characters unchanged.
String normalizeAsciiDigits(String input) {
  final buffer = StringBuffer();
  for (final unit in input.codeUnits) {
    if (unit >= 0x0660 && unit <= 0x0669) {
      buffer.writeCharCode(0x30 + (unit - 0x0660));
    } else if (unit >= 0x06F0 && unit <= 0x06F9) {
      buffer.writeCharCode(0x30 + (unit - 0x06F0));
    } else {
      buffer.writeCharCode(unit);
    }
  }
  return buffer.toString();
}

/// Returns true when [input] consists of exactly 6 ASCII digits.
bool isSixAsciiDigits(String input) =>
    input.length == 6 && RegExp(r'^\d{6}$').hasMatch(input);
