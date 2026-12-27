import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varma_sharma_caters/core/api/auth_service.dart';
import 'package:varma_sharma_caters/features/events/event_pdf_actions.dart';

import 'widget_test.dart' show MemoryStore;

/// A fake server with three PDF versions; records every delete.
AuthService fake(List<int> versions, List<String> deleted) => AuthService(
      store: MemoryStore()..token = 't',
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        if (request.method == 'DELETE') {
          deleted.add(request.url.path);
          versions.remove(int.parse(request.url.pathSegments.last));
        }
        final data = {
          'versions': [
            for (final v in versions) {'version': v, 'is_current': v == 3},
          ],
        };
        return http.Response(jsonEncode({'success': true, 'data': data}), 200);
      }),
    );

Future<void> show(
  WidgetTester tester,
  AuthService auth, {
  required bool canDelete,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: EventPdfActions(
          auth: auth,
          event: const {'id': 7, 'event_code': 'EV-7'},
          canDelete: canDelete,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final trash = find.byIcon(Icons.delete_outline);

  testWidgets('only old versions can be deleted, after confirmation', (
    tester,
  ) async {
    final deleted = <String>[];
    await show(tester, fake([3, 2, 1], deleted), canDelete: true);
    expect(trash, findsNWidgets(2));

    await tester.tap(trash.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('இல்லை'));
    await tester.pumpAndSettle();
    expect(deleted, isEmpty);

    await tester.tap(trash.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ஆம்'));
    await tester.pumpAndSettle();
    expect(deleted, ['/api/events/7/pdfs/2']);
    expect(find.textContaining('பதிப்பு 2'), findsOneWidget); // the message
    expect(find.byType(OutlinedButton), findsNWidgets(2));
    expect(trash, findsOneWidget);
  });

  testWidgets('no delete buttons without permission', (tester) async {
    await show(tester, fake([3, 2, 1], []), canDelete: false);
    expect(trash, findsNothing);
    expect(find.byType(OutlinedButton), findsNWidgets(3));
  });
}
