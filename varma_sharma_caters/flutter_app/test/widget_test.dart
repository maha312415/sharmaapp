import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varma_sharma_caters/app/app.dart';
import 'package:varma_sharma_caters/app/routes/routes.dart';
import 'package:varma_sharma_caters/core/api/api_exception.dart';
import 'package:varma_sharma_caters/core/api/auth_service.dart';
import 'package:varma_sharma_caters/core/storage/token_store.dart';

class MemoryStore implements TokenStore {
  String? token;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String value) async => token = value;
  @override
  Future<void> clear() async => token = null;
}

AuthService service(MemoryStore store, int status, Object body) => AuthService(
      store: store,
      baseUrl: 'https://example.test',
      client: MockClient((_) async => http.Response(jsonEncode(body), status)),
    );

Map<String, Object> failure(String code) => {
      'success': false,
      'error': {'code': code, 'message': 'x'},
    };

void main() {
  test('login stores the token', () async {
    final store = MemoryStore();
    await service(store, 200, {
      'success': true,
      'data': {
        'token': 'abc',
        'user': {'full_name': 'A', 'must_change_password': false},
      },
    }).login('a', 'b');
    expect(store.token, 'abc');
  });

  test('wrong password throws and stores nothing', () async {
    final store = MemoryStore();
    await expectLater(
      service(store, 401, failure('INVALID_CREDENTIALS')).login('a', 'b'),
      throwsA(isA<ApiException>()),
    );
    expect(store.token, isNull);
  });

  test('server error keeps the session, 401 clears it', () async {
    final store = MemoryStore()..token = 'old';
    await expectLater(
      service(store, 500, failure('SERVER_ERROR')).restoreSession(),
      throwsA(isA<ApiException>()),
    );
    expect(store.token, 'old');
    expect(
      await service(store, 401, failure('UNAUTHENTICATED')).restoreSession(),
      isNull,
    );
    expect(store.token, isNull);
  });

  testWidgets('splash goes to welcome without a session', (tester) async {
    await tester.pumpWidget(App(auth: service(MemoryStore(), 200, {})));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('தொடங்குங்கள்'), findsOneWidget);
  });

  testWidgets('login button enables and shows a Tamil error', (tester) async {
    await tester.pumpWidget(
      App(
        auth: service(MemoryStore(), 401, failure('INVALID_CREDENTIALS')),
        initialRoute: Routes.login,
      ),
    );
    await tester.pumpAndSettle();
    FilledButton button() => tester.widget(find.byType(FilledButton));
    expect(button().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('username')), 'a');
    await tester.enterText(find.byKey(const Key('password')), 'b');
    await tester.pump();
    expect(button().onPressed, isNotNull);
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(
      find.text(const ApiException('INVALID_CREDENTIALS').tamilMessage),
      findsOneWidget,
    );
  });

  for (final size in const [Size(320, 568), Size(412, 915), Size(800, 1280)]) {
    for (final route in [Routes.welcome, Routes.login, Routes.forgot]) {
      testWidgets('$route has no overflow at $size', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await tester.pumpWidget(
          App(auth: service(MemoryStore(), 200, {}), initialRoute: route),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
