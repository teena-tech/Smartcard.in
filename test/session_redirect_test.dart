import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/services/dio_client.dart';
import 'package:smartcard_flutter/core/utils/auth_session_resolver.dart';
import 'package:smartcard_flutter/features/login_screen/data/repositories/auth_repository.dart';
import 'package:smartcard_flutter/features/login_screen/presentation/viewmodel/auth_viewmodel.dart';

String _buildJwt({required int expSeconds}) {
  final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'));
  final payload = base64Url.encode(utf8.encode('{"id":9,"exp":$expSeconds}'));
  return '$header.$payload.sig';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    dotenv.loadFromString(
      envString:
          'USE_LOCAL_BACKEND=false\nAPI_URL=https://thesmartcards.com\n',
    );
  });

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (MethodCall methodCall) async => null,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DioClient.resetSessionRedirectGuardForTesting();
    DioClient.onSessionExpired = null;
  });

  group('Session validation & redirect to login', () {
    test('AuthSessionResolver.isJwtExpired distinguishes expired and valid JWTs', () {
      final past = (DateTime.now().millisecondsSinceEpoch ~/ 1000) - 3600;
      final future = (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 3600;
      expect(AuthSessionResolver.isJwtExpired(_buildJwt(expSeconds: past)), isTrue);
      expect(AuthSessionResolver.isJwtExpired(_buildJwt(expSeconds: future)), isFalse);
      expect(AuthSessionResolver.isJwtExpired('opaque-token-without-exp'), isFalse);
    });

    test('AuthRepository.hasStoredSessionToken rejects missing, null, or expired tokens', () async {
      final repo = AuthRepository();

      SharedPreferences.setMockInitialValues({'user_id': '9'});
      expect(await repo.hasStoredSessionToken(), isFalse);

      SharedPreferences.setMockInitialValues({'user_id': '9', 'auth_token': 'null'});
      expect(await repo.hasStoredSessionToken(), isFalse);

      final expired = _buildJwt(
        expSeconds: (DateTime.now().millisecondsSinceEpoch ~/ 1000) - 60,
      );
      SharedPreferences.setMockInitialValues({'user_id': '9', 'auth_token': expired});
      expect(await repo.hasStoredSessionToken(), isFalse);

      final valid = _buildJwt(
        expSeconds: (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 3600,
      );
      SharedPreferences.setMockInitialValues({'user_id': '9', 'auth_token': valid});
      expect(await repo.hasStoredSessionToken(), isTrue);
    });

    test('AuthViewModel.checkAuthStatus clears stale cached user when auth_token is missing', () async {
      SharedPreferences.setMockInitialValues({
        'user_id': '9',
        'cached_user_profile': jsonEncode({
          'id': '9',
          'first_name': 'Jeena',
          'last_name': 'Remakanth',
          'email': 'jeenaremakanth@gmail.com',
          'phone': '9995655999',
        }),
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final vm = container.read(authViewModelProvider.notifier);
      await vm.checkAuthStatus();

      expect(vm.status, AuthStatus.unauthenticated);
      expect(vm.currentUser, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('user_id'), isNull);
      expect(prefs.getString('cached_user_profile'), isNull);
    });

    testWidgets(
      '401 Authorization token is required without Bearer header clears session and redirects to /login',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'user_id': '9',
          'cached_user_profile': '{"id":"9","first_name":"Jeena"}',
        });

        bool sessionExpiredCalled = false;
        DioClient.onSessionExpired = () {
          sessionExpiredCalled = true;
        };

        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: DioClient.navigatorKey,
            routes: {
              '/': (_) => const Scaffold(body: Text('HomePlaceholder')),
              '/login': (_) => const Scaffold(body: Text('LoginPlaceholder')),
            },
            initialRoute: '/',
          ),
        );

        final rejectInterceptor = InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response(
                  requestOptions: options,
                  statusCode: 401,
                  data: {'message': 'Authorization token is required'},
                ),
              ),
              true,
            );
          },
        );
        final dio = DioClient().dio;
        dio.interceptors.insert(0, rejectInterceptor);

        try {
          await tester.runAsync(() async {
            await expectLater(
              dio.put('/api/v1/users/9/profile', data: {'first_name': 'Jeena'}),
              throwsA(isA<DioException>()),
            );
          });
        } finally {
          dio.interceptors.remove(rejectInterceptor);
        }

        await tester.pumpAndSettle();

        expect(sessionExpiredCalled, isTrue);
        expect(find.text('LoginPlaceholder'), findsOneWidget);
        expect(find.text('HomePlaceholder'), findsNothing);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('user_id'), isNull);
        expect(prefs.getString('cached_user_profile'), isNull);
      },
    );
  });
}
