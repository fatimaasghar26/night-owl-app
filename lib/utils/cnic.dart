import 'package:flutter/services.dart';

/// Helpers for Pakistani CNIC numbers (format 12345-1234567-1).
///
/// The last digit encodes gender: odd = male, even = female. Night Owl uses
/// this to match women with women and men with men. Only the last four digits
/// are ever stored; the full number never leaves the device.
class Cnic {
  Cnic._();

  static const female = 'female';
  static const male = 'male';

  static String digits(String input) => input.replaceAll(RegExp(r'\D'), '');

  /// 13 digits, starting with a valid region code (1-7), not all identical.
  static String? validate(String? input) {
    final d = digits(input ?? '');
    if (d.isEmpty) return 'Enter your CNIC number';
    if (d.length != 13) return 'A CNIC has 13 digits (12345-1234567-1)';
    if (!RegExp(r'^[1-7]').hasMatch(d)) return 'This does not look like a valid CNIC';
    if (RegExp(r'^(\d)\1{12}$').hasMatch(d)) return 'This does not look like a valid CNIC';
    return null;
  }

  /// 'female' or 'male', or null if the number is not valid.
  static String? genderOf(String input) {
    if (validate(input) != null) return null;
    final last = int.parse(digits(input)[12]);
    return last.isEven ? female : male;
  }

  static String last4(String input) {
    final d = digits(input);
    return d.length >= 4 ? d.substring(d.length - 4) : d;
  }

  /// Masked display from the stored last four digits, e.g. •••••-••••567-8.
  static String masked(String last4) {
    if (last4.length != 4) return '';
    return '•••••-••••${last4.substring(0, 3)}-${last4[3]}';
  }

  static String format(String input) {
    final d = digits(input);
    final b = StringBuffer();
    for (var i = 0; i < d.length && i < 13; i++) {
      if (i == 5 || i == 12) b.write('-');
      b.write(d[i]);
    }
    return b.toString();
  }

  static String genderLabel(String gender) => switch (gender) {
        female => 'Female',
        male => 'Male',
        _ => 'Not set',
      };
}

/// Formats CNIC input as the user types: 12345-1234567-1.
class CnicInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = Cnic.format(newValue.text);
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
