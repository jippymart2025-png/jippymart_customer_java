import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_storage/get_storage.dart';
import 'package:jippymart_customer/utils/production_logger.dart';

const FlutterSecureStorage storage = FlutterSecureStorage();

Map<String, String> get headers => {
  'Content-Type': 'application/json',
  'Accept': 'application/json',
};

String formatAuthToken(String token, {String tokenType = 'Bearer'}) {
  final trimmed = token.trim();

  if (trimmed.isEmpty) return trimmed;

  if (trimmed.startsWith('Bearer ')) {
    return trimmed;
  }

  return '$tokenType $trimmed';
}

/// Save token after login
Future<void> saveAuthToken({
  required String accessToken,
  required String refreshToken,
  String tokenType = 'Bearer',
}) async {
  if (accessToken.trim().isEmpty) return;

  final formatted = formatAuthToken(accessToken, tokenType: tokenType);

  // A refresh response may not rotate the refresh token. Never erase a valid
  // refresh token just because the caller passed an empty value.
  var effectiveRefreshToken = refreshToken;
  if (effectiveRefreshToken.trim().isEmpty) {
    final existing = await getAuthTokens();
    effectiveRefreshToken = existing?['refreshToken'] ?? '';
  }

  final tokenMap = {
    'accessToken': formatted,
    'refreshToken': effectiveRefreshToken,
  };

  await writeSecureStorage('auth_token_map', jsonEncode(tokenMap));
  await writeSecureStorage('api_token', formatted);
}

/// Get saved tokens.
///
/// Falls back to the legacy `api_token` entry so sessions created before the
/// refresh-token support was added still send an `Authorization` header.
Future<Map<String, String>?> getAuthTokens() async {
  final mapString = await readSecureStorage('auth_token_map');
  if (mapString != null && mapString.isNotEmpty) {
    try {
      final map = jsonDecode(mapString) as Map<String, dynamic>;
      final accessToken = map['accessToken']?.toString() ?? '';
      final refreshToken = map['refreshToken']?.toString() ?? '';
      if (accessToken.trim().isNotEmpty) {
        return {'accessToken': accessToken, 'refreshToken': refreshToken};
      }
    } catch (_) {
      // Fall through to the legacy token below.
    }
  }

  final legacyToken = await readSecureStorage('api_token');
  if (legacyToken != null && legacyToken.trim().isNotEmpty) {
    return {'accessToken': legacyToken.trim(), 'refreshToken': ''};
  }

  return null;
}

/// Remove token on logout
Future<void> clearAuthToken() async {
  await deleteSecureStorage('auth_token_map');
  await deleteSecureStorage('api_token');
  try {
    final box = GetStorage();
    box.remove('cached_auth_check');
  } catch (_) {}
}

/// Reads a value from secure storage, automatically recovering when the stored
/// value cannot be decrypted. A corrupt entry (throws
/// `javax.crypto.BadPaddingException: BAD_DECRYPT`) happens when the Android
/// Keystore key no longer matches the ciphertext, e.g. after a reinstall or
/// switching between debug/release signing. The affected storage is reset so
/// later reads/writes work again.
Future<String?> readSecureStorage(String key) async {
  try {
    return await storage.read(key: key);
  } on PlatformException catch (e) {
    ProductionLogger.error('SECURE_STORAGE', 'read failed for key $key', e);
    await _resetSecureStorage();
    return null;
  } catch (_) {
    return null;
  }
}

/// Writes a value to secure storage, recovering from corrupt data first.
Future<void> writeSecureStorage(String key, String? value) async {
  try {
    if (value == null) {
      await storage.delete(key: key);
    } else {
      await storage.write(key: key, value: value);
    }
  } on PlatformException catch (e) {
    ProductionLogger.error('SECURE_STORAGE', 'write failed for key $key', e);
    await _resetSecureStorage();
    if (value == null) return;
    try {
      await storage.write(key: key, value: value);
    } catch (_) {}
  } catch (_) {}
}

/// Deletes a value from secure storage, ignoring corruption errors.
Future<void> deleteSecureStorage(String key) async {
  try {
    await storage.delete(key: key);
  } catch (_) {}
}

Future<void> _resetSecureStorage() async {
  try {
    await storage.deleteAll();
    ProductionLogger.info(
      'SECURE_STORAGE',
      'Storage reset after decryption failure',
    );
  } catch (_) {}
}

/// Common headers for all API calls
Future<Map<String, String>> getHeaders() async {
  final tokens = await getAuthTokens();

  final accessToken = tokens != null ? tokens['accessToken'] : null;
  return {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    if (accessToken != null && accessToken.isNotEmpty)
      'Authorization': accessToken,
  };
}
