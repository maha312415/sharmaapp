import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varma_sharma_caters/core/api/auth_service.dart';
import 'package:varma_sharma_caters/features/users/users_screen.dart';

import 'widget_test.dart' show MemoryStore;

/// A fake server holding the given users; records every create and update.
AuthService fake(
  List<Map<String, dynamic>> users,
  List<(String, Map<String, dynamic>)> sent,
) =>
    AuthService(
      store: MemoryStore()..token = 't',
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        if (request.method != 'GET') {
          sent.add((
            '${request.method} ${request.url.path}',
            jsonDecode(request.body) as Map<String, dynamic>,
          ));
        }
        final data = switch (request.url.path) {
          '/api/users' => {'users': users},
          '/api/password-reset-requests' => {'requests': <Object>[]},
          _ => <String, Object>{},
        };
        return http.Response(
          jsonEncode({'success': true, 'data': data}),
          200,
        );
      }),
    );

void main() {
  Future<void> add(WidgetTester tester, {required bool admin}) async {
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'sample.user');
    await tester.enterText(fields.at(1), 'Sample User');
    await tester.enterText(fields.at(3), 'test-only-value-1');
    if (admin) {
      await tester.tap(find.byType(SwitchListTile));
      await tester.pump();
    }
    await tester.tap(find.widgetWithText(TextButton, 'சேமி'));
    await tester.pumpAndSettle();
  }

  testWidgets('Admin switch on is sent as admin, off as staff', (tester) async {
    final sent = <(String, Map<String, dynamic>)>[];
    await tester.pumpWidget(
      MaterialApp(home: UsersScreen(auth: fake([], sent))),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < 3; i++) {
      await add(tester, admin: true);
    }
    await add(tester, admin: false);

    expect(sent.map((s) => s.$1).toSet(), {'POST /api/users'});
    expect(
      sent.map((s) => s.$2['role']),
      ['admin', 'admin', 'admin', 'staff'],
    );
  });

  testWidgets('editing an existing Admin does not demote it', (tester) async {
    final sent = <(String, Map<String, dynamic>)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: UsersScreen(
          auth: fake([
            {
              'id': 1,
              'username': 'sample.owner',
              'full_name': 'Sample Owner',
              'phone': null,
              'role': 'admin',
              'is_active': true,
            },
          ], sent),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('திருத்து'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'சேமி'));
    await tester.pumpAndSettle();

    expect(sent.single.$1, 'PUT /api/users/1');
    expect(sent.single.$2['role'], 'admin');
    expect(sent.single.$2.containsKey('password'), isFalse);
  });
}
