import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varma_sharma_caters/core/api/auth_service.dart';
import 'package:varma_sharma_caters/features/food/food_screen.dart';
import 'package:varma_sharma_caters/features/users/users_screen.dart';

import 'widget_test.dart' show MemoryStore;

/// Records every change sent to a fake server.
AuthService fake(List<String> sent) => AuthService(
      store: MemoryStore()..token = 't',
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        if (request.method != 'GET') {
          sent.add('${request.method} ${request.url.path}');
        }
        final data = switch (request.url.path) {
          '/api/users' => {'users': <Object>[]},
          '/api/password-reset-requests' => {
              'requests': [
                {'id': 7, 'full_name': 'Ravi', 'username': 'ravi'},
              ],
            },
          '/api/food-catalog' => {
              'items': [
                {'id': 3, 'name': 'Idli', 'is_active': true},
              ],
            },
          _ => <String, Object>{},
        };
        return http.Response(
          jsonEncode({'success': true, 'data': data}),
          200,
        );
      }),
    );

AppUser user(String role) =>
    AppUser(fullName: 'A', mustChangePassword: false, role: role);

void main() {
  testWidgets('rejecting a reset request asks first', (tester) async {
    final sent = <String>[];
    await tester.pumpWidget(MaterialApp(home: UsersScreen(auth: fake(sent))));
    await tester.pumpAndSettle();

    await tester.tap(find.text('நிராகரி'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('இல்லை'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);

    await tester.tap(find.text('நிராகரி'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ஆம்'));
    await tester.pumpAndSettle();
    expect(sent, ['POST /api/password-reset-requests/7/reject']);
  });

  testWidgets('staff see the catalogue without edit controls', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: FoodScreen(auth: fake([]), user: user('staff'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Idli'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('admin can deactivate a food item', (tester) async {
    final sent = <String>[];
    await tester.pumpWidget(
      MaterialApp(home: FoodScreen(auth: fake(sent), user: user('admin'))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(sent, ['PATCH /api/food-catalog/3/status']);
  });
}
