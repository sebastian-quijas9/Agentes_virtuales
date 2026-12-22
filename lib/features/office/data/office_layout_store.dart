import 'package:shared_preferences/shared_preferences.dart';

abstract interface class OfficeLayoutStore {
  Future<String?> read();
  Future<void> write(String value);
}

class PreferencesOfficeLayoutStore implements OfficeLayoutStore {
  static const _key = 'nexus.office.layout.3d.v1';
  final _preferences = SharedPreferencesAsync();

  @override
  Future<String?> read() => _preferences.getString(_key);

  @override
  Future<void> write(String value) => _preferences.setString(_key, value);
}
