import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:jippymart_customer/utils/production_logger.dart';
import 'package:jippymart_customer/utils/utils/app_constant.dart';
import 'package:jippymart_customer/utils/utils/common.dart';

/// Shared HTTP client for JippyMart backend calls.
///
/// Responsibilities:
///  * always attach the latest stored JWT to the request,
///  * when the backend answers `401`/`403` (expired or invalid JWT), call the
///    refresh API, persist the new JWT **and** the rotated refresh token, then
///    retry the original request once,
///  * make sure only one refresh request is in flight at a time (many APIs can
///    fail with `403` simultaneously).
///
/// Call sites only need to swap `http.get(...)` for `authHttp.get(...)`; the
/// headers they pass (including an older `Authorization`) are preserved except
/// for `Authorization`, which is replaced with the freshest token.
class AuthHttpClient {
  AuthHttpClient({http.Client? inner}) : _inner = inner ?? http.Client();

  final http.Client _inner;

  /// Optional client used for the refresh call. Overridden in tests.
  static http.Client? refreshClientOverride;

  /// Clears static refresh state between tests.
  static void resetForTesting() {
    _refreshInFlight = null;
    _refreshRetryAfter = null;
    _lastRefreshedToken = null;
    _lastRefreshedAt = null;
    refreshClientOverride = null;
  }

  /// A single in-flight refresh shared by every request/client instance.
  static Future<String?>? _refreshInFlight;

  /// When refreshing fails (for example the network is down or the refresh
  /// token is temporarily rejected) back off briefly instead of hammering the
  /// refresh endpoint on every subsequent `403`.
  static DateTime? _refreshRetryAfter;

  /// Token produced by the last successful refresh. If a request using that
  /// brand-new token is still rejected we do not refresh again immediately
  /// (that means the resource itself is forbidden, not the token).
  static String? _lastRefreshedToken;
  static DateTime? _lastRefreshedAt;

  static const Duration _defaultTimeout = Duration(seconds: 30);
  static const Duration _refreshTimeout = Duration(seconds: 20);
  static const Duration _refreshBackoff = Duration(seconds: 20);

  /// Refresh endpoints, tried in order. `fm` is the shared auth service used by
  /// the app; `co` is kept as a fallback for customer-module deployments.
  static const List<String> _refreshPaths = [
    'fm/auth/refresh',
    'co/auth/refresh',
  ];

  // ---------------------------------------------------------------------------
  // Public API (mirrors the top-level functions from package:http)
  // ---------------------------------------------------------------------------

  Future<http.Response> get(
    Uri url, {
    Map<String, String>? headers,
    Duration? timeout,
    bool retryOnAuthFailure = true,
  }) {
    return _send(
      'GET',
      url,
      headers: headers,
      timeout: timeout,
      retryOnAuthFailure: retryOnAuthFailure,
    );
  }

  Future<http.Response> head(
    Uri url, {
    Map<String, String>? headers,
    Duration? timeout,
    bool retryOnAuthFailure = true,
  }) {
    return _send(
      'HEAD',
      url,
      headers: headers,
      timeout: timeout,
      retryOnAuthFailure: retryOnAuthFailure,
    );
  }

  Future<http.Response> post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration? timeout,
    bool retryOnAuthFailure = true,
  }) {
    return _send(
      'POST',
      url,
      headers: headers,
      body: body,
      encoding: encoding,
      timeout: timeout,
      retryOnAuthFailure: retryOnAuthFailure,
    );
  }

  Future<http.Response> put(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration? timeout,
    bool retryOnAuthFailure = true,
  }) {
    return _send(
      'PUT',
      url,
      headers: headers,
      body: body,
      encoding: encoding,
      timeout: timeout,
      retryOnAuthFailure: retryOnAuthFailure,
    );
  }

  Future<http.Response> patch(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration? timeout,
    bool retryOnAuthFailure = true,
  }) {
    return _send(
      'PATCH',
      url,
      headers: headers,
      body: body,
      encoding: encoding,
      timeout: timeout,
      retryOnAuthFailure: retryOnAuthFailure,
    );
  }

  Future<http.Response> delete(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration? timeout,
    bool retryOnAuthFailure = true,
  }) {
    return _send(
      'DELETE',
      url,
      headers: headers,
      body: body,
      encoding: encoding,
      timeout: timeout,
      retryOnAuthFailure: retryOnAuthFailure,
    );
  }

  // ---------------------------------------------------------------------------
  // Request pipeline
  // ---------------------------------------------------------------------------

  /// Manually refreshes the stored JWT. Useful for non-replayable requests
  /// (for example multipart uploads) that handle their own retry.
  Future<String?> refreshAccessToken(Uri requestUrl) async {
    final tokens = await getAuthTokens();
    return _refreshAccessToken(
      requestUrl: requestUrl,
      usedToken: tokens?['accessToken'] ?? '',
      refreshToken: tokens?['refreshToken'] ?? '',
    );
  }

  Future<http.Response> _send(
    String method,
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration? timeout,
    bool retryOnAuthFailure = true,
  }) async {
    final tokens = await getAuthTokens();
    final usedToken = tokens?['accessToken'] ?? '';

    final response = await _execute(
      method,
      url,
      headers: _buildHeaders(headers, usedToken),
      body: body,
      encoding: encoding,
    ).timeout(timeout ?? _defaultTimeout);

    if (!retryOnAuthFailure || !_isAuthFailure(response.statusCode)) {
      return response;
    }

    final refreshedToken = await _refreshAccessToken(
      requestUrl: url,
      usedToken: usedToken,
      refreshToken: tokens?['refreshToken'] ?? '',
    );
    if (refreshedToken == null || refreshedToken.isEmpty) {
      return response;
    }

    // Another request may have refreshed while this one was waiting; either way
    // retrying with the newest token is safe.
    final retryResponse = await _execute(
      method,
      url,
      headers: _buildHeaders(headers, refreshedToken),
      body: body,
      encoding: encoding,
    ).timeout(timeout ?? _defaultTimeout);

    if (retryResponse.statusCode != response.statusCode) {
      ProductionLogger.info(
        'AUTH_HTTP',
        'Retry after refresh: ${response.statusCode} -> '
            '${retryResponse.statusCode} $method $url',
      );
    }
    return retryResponse;
  }

  Future<http.Response> _execute(
    String method,
    Uri url, {
    required Map<String, String> headers,
    Object? body,
    Encoding? encoding,
  }) {
    switch (method) {
      case 'GET':
        return _inner.get(url, headers: headers);
      case 'HEAD':
        return _inner.head(url, headers: headers);
      case 'POST':
        return _inner.post(
          url,
          headers: headers,
          body: body,
          encoding: encoding,
        );
      case 'PUT':
        return _inner.put(
          url,
          headers: headers,
          body: body,
          encoding: encoding,
        );
      case 'PATCH':
        return _inner.patch(
          url,
          headers: headers,
          body: body,
          encoding: encoding,
        );
      case 'DELETE':
        return _inner.delete(
          url,
          headers: headers,
          body: body,
          encoding: encoding,
        );
      default:
        throw ArgumentError('Unsupported method: $method');
    }
  }

  static bool _isAuthFailure(int statusCode) =>
      statusCode == 401 || statusCode == 403;

  static Map<String, String> _buildHeaders(
    Map<String, String>? headers,
    String token,
  ) {
    final result = <String, String>{};
    if (headers != null) {
      for (final entry in headers.entries) {
        if (entry.key.toLowerCase() == 'authorization') continue;
        result[entry.key] = entry.value;
      }
    }
    if (token.trim().isNotEmpty) {
      result['Authorization'] = formatAuthToken(token);
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // Token refresh
  // ---------------------------------------------------------------------------

  /// Returns the newly stored access token (with `Bearer ` prefix) or `null`
  /// when the token could not be refreshed.
  static Future<String?> _refreshAccessToken({
    required Uri requestUrl,
    required String usedToken,
    required String refreshToken,
  }) async {
    // If another request (or the user logging in again) already replaced the
    // token we used, there is no need to hit the refresh endpoint.
    final stored = await getAuthTokens();
    final currentToken = stored?['accessToken'] ?? '';
    if (currentToken.isNotEmpty && currentToken != usedToken) {
      return currentToken;
    }

    final pending = _refreshInFlight;
    if (pending != null) {
      return pending;
    }

    final retryAfter = _refreshRetryAfter;
    if (retryAfter != null && DateTime.now().isBefore(retryAfter)) {
      return null;
    }

    // The current token was just obtained from a refresh and still failed:
    // refreshing again would only loop.
    final lastRefreshedAt = _lastRefreshedAt;
    if (usedToken.isNotEmpty &&
        usedToken == _lastRefreshedToken &&
        lastRefreshedAt != null &&
        DateTime.now().difference(lastRefreshedAt) <
            const Duration(seconds: 10)) {
      return null;
    }

    final effectiveRefreshToken = (stored?['refreshToken']?.isNotEmpty ?? false)
        ? stored!['refreshToken']!
        : refreshToken;

    final future = _performRefresh(effectiveRefreshToken, requestUrl);
    _refreshInFlight = future;
    try {
      return await future;
    } finally {
      _refreshInFlight = null;
    }
  }

  /// Uses the same API origin as the rejected request, so the refresh token is
  /// sent to the server that issued it (the app occasionally mixes
  /// `defaultBaseUrl` and the Remote-Config `baseUrl`).
  ///
  /// Returns `null` for any other host so a refresh token can never leak to a
  /// third-party endpoint.
  static String? _apiBaseFrom(Uri requestUrl) {
    final knownHosts = <String>{};
    for (final candidate in [AppConst.baseUrl, AppConst.defaultBaseUrl]) {
      final host = Uri.tryParse(candidate)?.host;
      if (host != null && host.isNotEmpty) {
        knownHosts.add(host);
      }
    }

    if (requestUrl.host.isEmpty || !knownHosts.contains(requestUrl.host)) {
      return null;
    }

    final path = requestUrl.path;
    final apiIndex = path.indexOf('/api/');
    if (requestUrl.hasAuthority && apiIndex >= 0) {
      return '${requestUrl.scheme}://${requestUrl.authority}'
          '${path.substring(0, apiIndex + '/api/'.length)}';
    }
    return AppConst.baseUrl;
  }

  static Future<String?> _performRefresh(
    String refreshToken,
    Uri requestUrl,
  ) async {
    if (refreshToken.trim().isEmpty) {
      ProductionLogger.warning(
        'AUTH_HTTP',
        '401/403 received but no refresh token is stored',
      );
      return null;
    }

    final apiBase = _apiBaseFrom(requestUrl);
    if (apiBase == null) {
      ProductionLogger.warning(
        'AUTH_HTTP',
        'Refusing to send refresh token to non-app host ${requestUrl.host}',
      );
      return null;
    }

    var authRejected = false;
    final refreshClient = refreshClientOverride ?? http.Client();
    final ownsRefreshClient = refreshClientOverride == null;

    try {
      for (final path in _refreshPaths) {
        final url = Uri.parse('$apiBase$path');
        try {
          final response = await refreshClient
              .post(
                url,
                headers: const {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
                body: jsonEncode({'refreshToken': refreshToken}),
              )
              .timeout(_refreshTimeout);

          if (response.statusCode == 200) {
            final refreshed = await _persistRefreshedTokens(
              response.body,
              refreshToken,
            );
            if (refreshed != null) {
              _refreshRetryAfter = null;
              _lastRefreshedToken = refreshed;
              _lastRefreshedAt = DateTime.now();
              ProductionLogger.info('AUTH_HTTP', 'Token refreshed via $path');
              return refreshed;
            }
            ProductionLogger.warning(
              'AUTH_HTTP',
              'Refresh response via $path did not contain a JWT',
            );
            continue;
          }

          if (_isAuthFailure(response.statusCode) ||
              response.statusCode == 400) {
            authRejected = true;
          }

          ProductionLogger.warning(
            'AUTH_HTTP',
            'Refresh via $path failed with HTTP ${response.statusCode}',
          );
        } on SocketException catch (e) {
          ProductionLogger.error('AUTH_HTTP', 'Refresh network error', e);
        } on TimeoutException catch (e) {
          ProductionLogger.error('AUTH_HTTP', 'Refresh timed out', e);
        } catch (e) {
          ProductionLogger.error('AUTH_HTTP', 'Refresh error', e);
        }
      }
    } finally {
      if (ownsRefreshClient) {
        refreshClient.close();
      }
    }

    _refreshRetryAfter = DateTime.now().add(_refreshBackoff);

    // The refresh token itself was rejected by every endpoint: the session can
    // no longer be recovered, so clear it and let the app require a new login.
    if (authRejected) {
      await clearAuthToken();
      ProductionLogger.warning(
        'AUTH_HTTP',
        'Refresh token rejected; stored tokens cleared',
      );
    }

    return null;
  }

  /// Saves the JWT/refresh token pair returned by the refresh API.
  ///
  /// The backend may rotate the refresh token; when it does not return a new
  /// one we must keep the existing value instead of wiping it.
  static Future<String?> _persistRefreshedTokens(
    String responseBody,
    String previousRefreshToken,
  ) async {
    final decoded = _decodeJsonObject(responseBody);
    if (decoded == null) return null;

    final accessToken = _readString(decoded, const [
      'jwtToken',
      'accessToken',
      'access_token',
      'jwt',
      'token',
    ]);
    if (accessToken == null || accessToken.trim().isEmpty) {
      return null;
    }

    final newRefreshToken =
        _readString(decoded, const ['refreshToken', 'refresh_token']) ??
        previousRefreshToken;

    final tokenType =
        _readString(decoded, const ['tokenType', 'token_type']) ?? 'Bearer';

    await saveAuthToken(
      accessToken: accessToken,
      refreshToken: newRefreshToken,
      tokenType: tokenType,
    );

    return formatAuthToken(accessToken, tokenType: tokenType);
  }

  static Map<String, dynamic>? _decodeJsonObject(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  /// Looks for [keys] on the root object first and then in common envelopes
  /// (`data`, `result`, `payload`).
  static String? _readString(Map<String, dynamic> json, List<String> keys) {
    final sources = <Map<String, dynamic>>[json];
    for (final envelope in const ['data', 'result', 'payload']) {
      final nested = json[envelope];
      if (nested is Map) {
        sources.add(Map<String, dynamic>.from(nested));
      }
    }

    for (final source in sources) {
      for (final key in keys) {
        final value = source[key];
        if (value != null && value.toString().trim().isNotEmpty) {
          return value.toString().trim();
        }
      }
    }
    return null;
  }
}

/// App-wide instance. Import this file and use `authHttp.get(...)` etc. for
/// backend endpoints so JWT refresh is handled transparently.
final AuthHttpClient authHttp = AuthHttpClient();
