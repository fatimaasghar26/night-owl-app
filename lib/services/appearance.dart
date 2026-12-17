import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/theme.dart';

/// Text size choices shown in Appearance settings.
enum TextSizeOption {
  small('Small', 0.9),
  normal('Default', 1.0),
  large('Large', 1.15),
  larger('Larger', 1.3);

  final String label;
  final double scale;
  const TextSizeOption(this.label, this.scale);
}

/// The user's appearance choices (theme and text size), saved on the device
/// with shared_preferences so they survive app restarts.
class AppearanceController extends ChangeNotifier with WidgetsBindingObserver {
  AppearanceController._();
  static final AppearanceController instance = AppearanceController._();

  static const _themeKey = 'appearance.theme';
  static const _textKey = 'appearance.textSize';

  ThemeMode _themeMode = ThemeMode.system;
  TextSizeOption _textSize = TextSizeOption.normal;

  ThemeMode get themeMode => _themeMode;
  TextSizeOption get textSize => _textSize;

  /// True when the app is currently drawn with the dark palette.
  bool get isDark => switch (_themeMode) {
        ThemeMode.dark => true,
        ThemeMode.light => false,
        ThemeMode.system =>
          WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark,
      };

  /// Loads the saved choices. Call once before runApp.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == prefs.getString(_themeKey),
      orElse: () => ThemeMode.system,
    );
    _textSize = TextSizeOption.values.firstWhere(
      (t) => t.name == prefs.getString(_textKey),
      orElse: () => TextSizeOption.normal,
    );
    AppColors.use(isDark ? Palette.dark : Palette.light);
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    _applyPalette();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, mode.name);
  }

  Future<void> setTextSize(TextSizeOption size) async {
    if (size == _textSize) return;
    _textSize = size;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_textKey, size.name);
  }

  /// Follows the phone's dark-mode switch when the theme is "System".
  @override
  void didChangePlatformBrightness() {
    if (_themeMode == ThemeMode.system) {
      _applyPalette();
      notifyListeners();
    }
  }

  void _applyPalette() {
    AppColors.use(isDark ? Palette.dark : Palette.light);
    // Screens read AppColors directly, so ask every widget to rebuild with
    // the new palette. Their state (scroll position, open screens) is kept.
    final root = WidgetsBinding.instance.rootElement;
    if (root != null) _rebuild(root);
  }

  static void _rebuild(Element element) {
    element.markNeedsBuild();
    element.visitChildren(_rebuild);
  }
}
