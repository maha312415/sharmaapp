import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varma_sharma_caters/app/app.dart';
import 'package:varma_sharma_caters/app/routes/routes.dart';
import 'package:varma_sharma_caters/core/api/auth_service.dart';
import 'package:varma_sharma_caters/core/events/event_form.dart';

import 'widget_test.dart' show MemoryStore;

EventForm valid() => EventForm()
  ..name = 'ராமு'
  ..phone = '98765 43210'
  ..location = 'கோவை'
  ..date = '2027-01-05'
  ..time = '09:30';

void main() {
  test('required fields, quantity and staff rules', () {
    expect(EventForm().validate().keys, [
      'customer_name',
      'customer_phone',
      'event_location',
      'event_date',
      'event_time',
    ]);
    final form = valid();
    expect(form.validate(), isEmpty);
    form.food[4].quantity = '10';
    form.food[6].item = 'இட்லி';
    form.staff['driver']!.contact = '12';
    expect(
      form.validate().keys,
      containsAll([
        'food.4.item',
        'food.6.quantity',
        'staff.driver.value',
        'staff.driver.contact',
      ]),
    );
  });

  test('server field positions map back to form rows', () {
    final form = valid();
    form.food[7].item = 'சாதம்';
    expect(form.localKey('food_items.0.quantity'), 'food.7.quantity');
    expect((form.toJson()['food_items']! as List).single['row_no'], 8);
  });

  testWidgets('form has 20 rows, shows Tamil errors and sends a valid event', (
    tester,
  ) async {
    Map<String, dynamic>? sent;
    final auth = AuthService(
      store: MemoryStore()..token = 't',
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        if (request.method == 'POST') {
          sent = jsonDecode(request.body) as Map<String, dynamic>;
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
              'user': {'id': 1, 'role': 'staff'},
              'items': <Object>[],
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
    expect(find.text('உணவு பொருட்கள்'), findsNWidgets(20));

    final save = find.widgetWithText(FilledButton, 'சேமி');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('பெயரை உள்ளிடவும்.'), findsOneWidget);
    expect(sent, isNull);

    Future<void> type(String key, String text) async {
      await tester.enterText(find.byKey(Key(key)), text);
    }

    await type('customer_name', 'ராமு');
    await type('customer_phone', '98765 43210');
    await type('event_location', 'கோவை');
    for (final key in ['event_date', 'event_time']) {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextButton).last); // Confirm the picker.
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(sent?['customer_phone'], '9876543210');
    expect(sent?['event_uid'], isNotNull);
    // A failed save keeps what was typed.
    expect(find.text('ராமு'), findsOneWidget);
  });
}
