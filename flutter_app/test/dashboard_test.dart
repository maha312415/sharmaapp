import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varma_sharma_caters/app/app.dart';
import 'package:varma_sharma_caters/app/routes/routes.dart';
import 'package:varma_sharma_caters/core/api/auth_service.dart';

import 'widget_test.dart' show MemoryStore;

/// Fake server for widget tests only.
AuthService server(
  MemoryStore store, {
  String role = 'staff',
  bool expired = false,
  bool offline = false,
}) =>
    AuthService(
      store: store,
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        if (offline) throw http.ClientException('offline');
        final path = request.url.path;
        if (expired && path != '/api/auth/me') {
          return http.Response(
            jsonEncode({
              'success': false,
              'error': {'code': 'UNAUTHENTICATED'},
            }),
            401,
          );
        }
        final Map<String, Object> data = path == '/api/auth/me'
            ? {
                'user': {'full_name': 'A', 'username': 'a', 'role': role},
              }
            : {
                'period': {'from': '2026-12-22', 'event_count': 0},
                'pagination': {'total': 0, 'total_pages': 0},
                'events': <Object>[],
              };
        return http.Response(jsonEncode({'success': true, 'data': data}), 200);
      }),
    );

void main() {
  Future<void> open(WidgetTester tester, AuthService auth, String route) async {
    tester.view.physicalSize = const Size(320, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(App(auth: auth, initialRoute: route));
    await tester.pumpAndSettle();
  }

  for (final role in ['admin', 'staff']) {
    testWidgets('$role menu and navigation', (tester) async {
      await open(
        tester,
        server(MemoryStore()..token = 't', role: role),
        Routes.home,
      );
      expect(
        find.text('பயனர் மேலாண்மை'),
        role == 'admin' ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.text('நிகழ்வு வரலாறு'));
      await tester.pumpAndSettle();
      expect(find.text('தினசரி வரலாறு'), findsOneWidget);
    });
  }

  testWidgets('staff cannot open the users route', (tester) async {
    await open(tester, server(MemoryStore()..token = 't'), Routes.users);
    expect(find.text('இதற்கு உங்களுக்கு அனுமதி இல்லை.'), findsOneWidget);
  });

  testWidgets('no session goes to login', (tester) async {
    await open(tester, server(MemoryStore()), Routes.home);
    expect(find.text('உள்நுழைவு'), findsOneWidget);
  });

  testWidgets('expired session clears the token', (tester) async {
    final store = MemoryStore()..token = 't';
    await open(tester, server(store, expired: true), Routes.home);
    expect(store.token, isNull);
    expect(find.text('உள்நுழைவு'), findsOneWidget);
  });

  testWidgets('offline shows retry and keeps the session', (tester) async {
    final store = MemoryStore()..token = 't';
    await open(tester, server(store, offline: true), Routes.home);
    expect(find.text('மீண்டும் முயற்சி'), findsOneWidget);
    expect(store.token, 't');
  });

  testWidgets('logout asks first, then clears the token', (tester) async {
    final store = MemoryStore()..token = 't';
    await open(tester, server(store), Routes.home);
    await tester.tap(find.text('வெளியேறவும்'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ஆம், வெளியேறு'));
    await tester.pumpAndSettle();
    expect(store.token, isNull);
  });
}
