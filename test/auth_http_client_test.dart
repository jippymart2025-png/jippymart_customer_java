import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jippymart_customer/core/network/auth_http_client.dart';
import 'package:jippymart_customer/utils/utils/app_constant.dart';
import 'package:jippymart_customer/utils/utils/common.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const storedTokens = {
    'accessToken': 'Bearer old-token',
    'refreshToken': 'refresh-1',
  };

  setUp(() {
    AuthHttpClient.resetForTesting();
    FlutterSecureStorage.setMockInitialValues({
      'auth_token_map': jsonEncode(storedTokens),
    });
    AppConst.baseUrl = 'https://example.test/api/';
  });

  test(
    'refreshes the JWT on 403, persists rotated tokens and retries once',
    () async {
      final requests = <http.Request>[];

      final inner = MockClient((request) async {
        requests.add(request);
        if (request.headers['Authorization'] == 'Bearer old-token') {
          return http.Response('expired', 403);
        }
        return http.Response('{"ok":true}', 200);
      });

      final refreshClient = MockClient((request) async {
        expect(
          request.url.toString(),
          'https://example.test/api/fm/auth/refresh',
        );
        expect(jsonDecode(request.body)['refreshToken'], 'refresh-1');
        return http.Response(
          '{"jwtToken":"new-jwt","refreshToken":"refresh-2"}',
          200,
        );
      });

      AuthHttpClient.refreshClientOverride = refreshClient;

      final client = AuthHttpClient(inner: inner);
      final response = await client.get(
        Uri.parse(
          'https://example.test/api/co/customers/'
          'getCustomerDeliveryAddresses?customerId=3403',
        ),
        headers: const {'Authorization': 'Bearer old-token'},
      );

      expect(response.statusCode, 200);
      expect(requests, hasLength(2));
      expect(requests[1].headers['Authorization'], 'Bearer new-jwt');

      final tokens = await getAuthTokens();
      expect(tokens?['accessToken'], 'Bearer new-jwt');
      expect(tokens?['refreshToken'], 'refresh-2');
    },
  );

  test(
    'keeps the previous refresh token when the server does not rotate it',
    () async {
      final inner = MockClient((request) async {
        if (request.headers['Authorization'] == 'Bearer old-token') {
          return http.Response('expired', 403);
        }
        return http.Response('{"ok":true}', 200);
      });

      AuthHttpClient.refreshClientOverride = MockClient(
        (request) async => http.Response('{"jwtToken":"new-jwt"}', 200),
      );

      final client = AuthHttpClient(inner: inner);
      final response = await client.get(
        Uri.parse('https://example.test/api/co/customers/1'),
      );

      expect(response.statusCode, 200);
      final tokens = await getAuthTokens();
      expect(tokens?['accessToken'], 'Bearer new-jwt');
      expect(tokens?['refreshToken'], 'refresh-1');
    },
  );

  test(
    'does not call the refresh API when no refresh token is stored',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'auth_token_map': jsonEncode({'accessToken': 'Bearer old-token'}),
      });

      var requestCount = 0;
      final inner = MockClient((request) async {
        requestCount++;
        return http.Response('forbidden', 403);
      });

      AuthHttpClient.refreshClientOverride = MockClient((request) async {
        fail('Refresh API must not be called without a refresh token');
      });

      final client = AuthHttpClient(inner: inner);
      final response = await client.get(
        Uri.parse('https://example.test/api/co/customers/1'),
      );

      expect(response.statusCode, 403);
      expect(requestCount, 1);
    },
  );
}
