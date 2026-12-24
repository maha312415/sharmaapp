import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varma_sharma_caters/app/app.dart';
import 'package:varma_sharma_caters/app/routes/routes.dart';
import 'package:varma_sharma_caters/core/api/auth_service.dart';

import 'widget_test.dart' show MemoryStore;

void main() {
  testWidgets('saving an edit keeps the time, AM changes it by 12 hours', (
    tester,
  ) async {
    final sent = <String>[];
    final auth = AuthService(
      store: MemoryStore()..token = 't',
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        if (request.method == 'PUT') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          sent.add(body['event_time'] as String);
          // Failing keeps the editing screen open for the second save.
          return http.Response(
            jsonEncode({
              'success': false,
              'error': {'code': 'SERVER_ERROR'},
            }),
            500,
          );
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'user': {'id': 1, 'role': 'admin'},
              'items': <Object>[],
              'customer_name': 'Sample',
              'customer_phone': '9876543210',
              'event_location': 'Sample place',
              'event_date': '2027-01-05',
              'event_time': '18:30',
              'row_version': 1,
            },
          }),
          200,
        );
      }),
    );
    tester.view.physicalSize = const Size(400, 9000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(App(auth: auth, initialRoute: Routes.newEvent));
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(Routes.editEvent, arguments: 1);
    await tester.pumpAndSettle();

    final save = find.widgetWithText(FilledButton, 'சேமி');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('event_time')));
    await tester.tap(find.byKey(const Key('event_time')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('சரி'));
    await tester.pumpAndSettle();
    expect(find.text('06:30 AM'), findsOneWidget);

    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(sent, ['18:30', '06:30']);
  });
}
