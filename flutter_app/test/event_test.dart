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
    form.staff['cleaning']!.contact = '12';
    expect(
      form.validate().keys,
      containsAll([
        'food.4.item',
        'food.6.quantity',
        'staff.cleaning.value',
        'staff.cleaning.contact',
      ]),
    );
  });

  test('veg only, non-veg only and both are sent and read back', () {
    for (final (veg, nonVeg) in [('40', null), (null, '25'), ('40', '25')]) {
      final form = valid()
        ..diet['veg_count'] = veg
        ..diet['non_veg_count'] = nonVeg;
      expect(form.validate(), isEmpty);
      final json = form.toJson();
      expect(json['veg_count'], veg == null ? null : int.parse(veg));
      expect(json['non_veg_count'], nonVeg == null ? null : int.parse(nonVeg));
      final back = EventForm.fromJson(Map<String, dynamic>.from(json));
      expect(back.diet, form.diet);
    }
  });

  test('a ticked category needs a count from 1 to 100000', () {
    for (final bad in ['', '0', 'abc', '1.5', '100001', '+5', '0x10', '-1']) {
      final form = valid()..diet['veg_count'] = bad;
      expect(form.validate().keys, ['veg_count'], reason: bad);
    }
  });

  test('old persons count shows only until a category is ticked', () {
    final form = EventForm.fromJson({
      'legacy_persons': {'name_or_count': '150', 'contact_number': null},
    });
    expect(form.legacyPersons, '150');
    form.diet['veg_count'] = '10';
    expect(form.legacyPersons, '');
  });

  testWidgets('ticking a category shows only its count field', (tester) async {
    final auth = AuthService(
      store: MemoryStore()..token = 't',
      baseUrl: 'https://example.test',
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'user': {'id': 1, 'role': 'staff'},
              'items': <Object>[],
            },
          }),
          200,
        ),
      ),
    );
    tester.view.physicalSize = const Size(400, 9000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(App(auth: auth, initialRoute: Routes.newEvent));
    await tester.pumpAndSettle();
    const veg = Key('veg_count'), nonVeg = Key('non_veg_count');
    expect(find.byKey(veg), findsNothing);
    expect(find.byKey(nonVeg), findsNothing);
    await tester.tap(find.byKey(const Key('check.veg_count')));
    await tester.pumpAndSettle();
    expect(find.byKey(veg), findsOneWidget);
    expect(find.byKey(nonVeg), findsNothing);
    await tester.tap(find.byKey(const Key('check.non_veg_count')));
    await tester.pumpAndSettle();
    expect(find.byKey(veg), findsOneWidget);
    expect(find.byKey(nonVeg), findsOneWidget);
    await tester.tap(find.byKey(const Key('check.veg_count')));
    await tester.pumpAndSettle();
    expect(find.byKey(veg), findsNothing);
    expect(find.byKey(nonVeg), findsOneWidget);
    expect(find.text('டிரைவர்'), findsNothing);
  });

  test('12-hour display; the stored 24-hour value is not changed', () {
    for (final (stored, shown) in [
      ('00:00', '12:00 AM'),
      ('00:05', '12:05 AM'),
      ('09:00', '09:00 AM'),
      ('11:59', '11:59 AM'),
      ('12:00', '12:00 PM'),
      ('13:00', '01:00 PM'),
      ('18:30', '06:30 PM'),
      ('23:59', '11:59 PM'),
      ('18:30:00', '06:30 PM'),
      ('', ''),
      ('25:00', '25:00'),
    ]) {
      expect(time12(stored), shown, reason: stored);
    }
    final form = valid()..time = '18:30';
    expect(form.toJson()['event_time'], '18:30');
    expect(EventForm.fromJson({'event_time': '18:30'}).time, '18:30');
  });

  testWidgets('editing shows 12-hour time and the picker offers AM / PM', (
    tester,
  ) async {
    final auth = AuthService(
      store: MemoryStore()..token = 't',
      baseUrl: 'https://example.test',
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'user': {'id': 1, 'role': 'admin'},
              'items': <Object>[],
              'event_time': '18:30',
              'row_version': 1,
            },
          }),
          200,
        ),
      ),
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
    expect(find.text('06:30 PM'), findsOneWidget);
    await tester.tap(find.byKey(const Key('event_time')));
    await tester.pumpAndSettle();
    expect(find.text('AM'), findsOneWidget);
    expect(find.text('PM'), findsOneWidget);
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
