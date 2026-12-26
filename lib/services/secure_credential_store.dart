import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SiteCredentials {
  const SiteCredentials({this.username = '', this.password = ''});

  final String username;
  final String password;

  bool get isEmpty => username.isEmpty && password.isEmpty;

  Map<String, String> toJson() => {
    'username': username,
    'password': password,
  };

  factory SiteCredentials.fromJson(Object? value) {
    if (value is! Map) return const SiteCredentials();
    return SiteCredentials(
      username: (value['username'] ?? '').toString(),
      password: (value['password'] ?? '').toString(),
    );
  }
}

class SecureCredentialStore {
  SecureCredentialStore()
      : _storage = const FlutterSecureStorage(
          aOptions: AndroidOptions(encryptedSharedPreferences: true),
        );

  final FlutterSecureStorage _storage;

  String _key(String linkId) => 'linkhub.credentials.$linkId';

  Future<Map<String, SiteCredentials>> read(String linkId) async {
    final raw = await _storage.read(key: _key(linkId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map((key, value) =>
        MapEntry(key.toString(), SiteCredentials.fromJson(value)));
    } catch (_) {
      return {};
    }
  }

  Future<void> write(
    String linkId,
    Map<String, SiteCredentials> credentials,
  ) async {
    final cleaned = credentials.map((key, value) =>
      MapEntry(key, value.toJson()));
    if (cleaned.values.every((value) =>
        (value['username'] ?? '').isEmpty &&
        (value['password'] ?? '').isEmpty)) {
      await delete(linkId);
      return;
    }
    await _storage.write(key: _key(linkId), value: jsonEncode(cleaned));
  }

  Future<void> delete(String linkId) =>
      _storage.delete(key: _key(linkId));
}
