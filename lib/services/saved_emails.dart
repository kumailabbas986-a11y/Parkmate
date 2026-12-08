import 'package:shared_preferences/shared_preferences.dart';

abstract final class SavedEmails {
  static const _savedKey = 'remembered_emails';
  static const _declinedKey = 'declined_emails';

  static Future<List<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_savedKey) ?? const [];
  }

  static Future<bool> shouldPrompt(String email) async {
    final normalized = email.trim().toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_savedKey) ?? const [];
    final declined = prefs.getStringList(_declinedKey) ?? const [];
    return !saved.any((e) => e.toLowerCase() == normalized) &&
        !declined.any((e) => e.toLowerCase() == normalized);
  }

  static Future<void> remember(String email) async {
    final value = email.trim();
    final normalized = value.toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_savedKey) ?? const [];
    await prefs.setStringList(_savedKey, [
      value,
      ...saved.where((e) => e.toLowerCase() != normalized),
    ]);
    final declined = prefs.getStringList(_declinedKey) ?? const [];
    await prefs.setStringList(
      _declinedKey,
      declined.where((e) => e.toLowerCase() != normalized).toList(),
    );
  }

  static Future<void> decline(String email) async {
    final value = email.trim();
    final normalized = value.toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    final declined = prefs.getStringList(_declinedKey) ?? const [];
    if (declined.any((e) => e.toLowerCase() == normalized)) return;
    await prefs.setStringList(_declinedKey, [...declined, value]);
  }
}
