import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// shared_preferences 薄封装（对应原版 StorageMgr：getItem/setItem/removeItem）。
///
/// main() 里先 await SharedPreferences.getInstance() 并通过
/// [sharedPrefsProvider.overrideWithValue] 注入，之后全 App 同步读内存缓存。
class PrefsService {
  PrefsService(this._prefs);

  final SharedPreferences _prefs;

  // ---- bool ----
  bool getBool(String key, {bool fallback = false}) =>
      _prefs.getBool(key) ?? fallback;

  Future<void> setBool(String key, bool value) => _prefs.setBool(key, value);

  // ---- String ----
  String getString(String key, {String fallback = ''}) =>
      _prefs.getString(key) ?? fallback;

  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);

  // ---- int ----
  int getInt(String key, {int fallback = 0}) => _prefs.getInt(key) ?? fallback;

  Future<void> setInt(String key, int value) => _prefs.setInt(key, value);

  // ---- StringList ----
  List<String> getStringList(String key) =>
      _prefs.getStringList(key) ?? const [];

  Future<void> setStringList(String key, List<String> value) =>
      _prefs.setStringList(key, value);

  Future<void> remove(String key) => _prefs.remove(key);
}

/// Provider：由 main() override 注入实例。
final sharedPrefsProvider = Provider<PrefsService>((ref) {
  throw UnimplementedError('请在 main() 中 override sharedPrefsProvider');
});
