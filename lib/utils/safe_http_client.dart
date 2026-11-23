import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:jippymart_customer/core/network/auth_http_client.dart';
import 'package:jippymart_customer/services/network_connectivity_service.dart';
import 'package:jippymart_customer/utils/production_logger.dart';

/// Safe HTTP client that handles network errors gracefully.
///
/// Authentication (JWT injection, automatic refresh on `401`/`403` and retry)
/// is handled by [AuthHttpClient]. This wrapper only adds connectivity checks
/// and converts transport failures into `null` unless [throwOnError] is set.
class SafeHttpClient {
  static final AuthHttpClient _client = AuthHttpClient();

  /// Make a safe GET request with network error handling and auto token refresh
  static Future<http.Response?> safeGet(
    Uri url, {
    Map<String, String>? headers,
    Duration? timeout,
    bool checkConnectivity = true,
    bool throwOnError = false,
    bool allowTokenRefresh = true,
  }) {
    return _run(
      () => _client.get(
        url,
        headers: headers,
        timeout: timeout,
        retryOnAuthFailure: allowTokenRefresh,
      ),
      url: url,
      checkConnectivity: checkConnectivity,
      throwOnError: throwOnError,
    );
  }

  /// Make a safe POST request with network error handling and auto token refresh
  static Future<http.Response?> safePost(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Duration? timeout,
    bool checkConnectivity = true,
    bool throwOnError = false,
    bool allowTokenRefresh = true,
  }) {
    return _run(
      () => _client.post(
        url,
        headers: headers,
        body: body,
        timeout: timeout,
        retryOnAuthFailure: allowTokenRefresh,
      ),
      url: url,
      checkConnectivity: checkConnectivity,
      throwOnError: throwOnError,
    );
  }

  /// Make a safe PUT request with network error handling and auto token refresh
  static Future<http.Response?> safePut(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Duration? timeout,
    bool checkConnectivity = true,
    bool throwOnError = false,
    bool allowTokenRefresh = true,
  }) {
    return _run(
      () => _client.put(
        url,
        headers: headers,
        body: body,
        timeout: timeout,
        retryOnAuthFailure: allowTokenRefresh,
      ),
      url: url,
      checkConnectivity: checkConnectivity,
      throwOnError: throwOnError,
    );
  }

  /// Make a safe DELETE request with network error handling and auto token refresh
  static Future<http.Response?> safeDelete(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Duration? timeout,
    bool checkConnectivity = true,
    bool throwOnError = false,
    bool allowTokenRefresh = true,
  }) {
    return _run(
      () => _client.delete(
        url,
        headers: headers,
        body: body,
        timeout: timeout,
        retryOnAuthFailure: allowTokenRefresh,
      ),
      url: url,
      checkConnectivity: checkConnectivity,
      throwOnError: throwOnError,
    );
  }

  static Future<http.Response?> _run(
    Future<http.Response> Function() request, {
    required Uri url,
    required bool checkConnectivity,
    required bool throwOnError,
  }) async {
    try {
      if (checkConnectivity) {
        final isConnected = await NetworkConnectivityService()
            .checkConnectivity();
        if (!isConnected) {
          ProductionLogger.error(
            'SAFE_HTTP',
            'Connectivity check failed for ${url.host}',
          );
          if (throwOnError) {
            throw const SocketException('No internet connection');
          }
          return null;
        }
      }

      return await request();
    } on SocketException catch (e) {
      ProductionLogger.error('SAFE_HTTP', 'SocketException: ${e.message}', e);
      if (throwOnError) rethrow;
      return null;
    } on TimeoutException catch (e) {
      ProductionLogger.error('SAFE_HTTP', 'TimeoutException: ${e.message}', e);
      if (throwOnError) rethrow;
      return null;
    } on HttpException catch (e) {
      ProductionLogger.error('SAFE_HTTP', 'HttpException: ${e.message}', e);
      if (throwOnError) rethrow;
      return null;
    } catch (e) {
      ProductionLogger.error('SAFE_HTTP', 'Unexpected error', e);
      if (throwOnError) rethrow;
      return null;
    }
  }
}
