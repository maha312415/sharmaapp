import 'package:flutter_test/flutter_test.dart';
import 'package:varma_sharma_caters/core/events/event_form.dart';
import 'package:varma_sharma_caters/features/pdf/pdf_layout.dart';

void main() {
  test('event PDF has four detail rows and twenty food rows', () {
    final doc = eventDocument({
      'event_code': 'EV-1',
      'customer_name': 'ராமு',
      'food_items': [
        {'row_no': 20, 'item_name': 'இட்லி', 'quantity': '10', 'notes': ''},
      ],
    });
    final tables = doc['tables']! as List<Map<String, Object>>;
    expect(tables[0]['rows']! as List, hasLength(4));
    final food = tables[1]['rows']! as List<List<String>>;
    expect(food, hasLength(20));
    expect(food.last, ['20', 'இட்லி', '10', '']);
  });

  test('people column lists selected categories and two staff types', () {
    final doc = eventDocument({
      'customer_name': 'ராமு',
      'event_date': '2027-01-05',
      'veg_count': 40,
      'non_veg_count': null,
    });
    final tables = doc['tables']! as List<Map<String, Object>>;
    final rows = tables[0]['rows']! as List<List<String>>;
    expect(rows.map((r) => r[2]).where((v) => v.isNotEmpty), [
      'Number of Packs / நபர்கள்\nசைவம் (Veg): 40',
      'சர்வீஸ் ஸ்டூடெண்ட்ஸ்',
      'Cleaning',
    ]);
    expect(rows[0][3], 'ராமு');
    expect(rows[0][4], '05-01-2027 (செவ்வாய்)');
  });

  test('name and event date columns follow each record', () {
    final longName = 'ஸ்ரீ வெங்கடேஸ்வரா ' * 5;
    final doc = eventDocument({
      'customer_name': longName,
      'event_date': '2026-12-25',
      'created_at': '2026-01-01T00:00:00Z',
      'staff': [
        {
          'staff_type': 'cleaning',
          'name_or_count': '2',
          'contact_number': '9876543210',
        },
      ],
    });
    final table = (doc['tables']! as List<Map<String, Object>>)[0];
    expect((table['head']! as List<String>).sublist(3), ['பெயர்', 'தேதி']);
    final rows = table['rows']! as List<List<String>>;
    expect(rows[0][3], longName);
    expect(rows[0][4], '25-12-2026 (வெள்ளி)');
    expect(rows[1][2], 'Cleaning: 2\n9876543210');
    expect(rows.skip(1).every((r) => r[3].isEmpty && r[4].isEmpty), isTrue);
  });

  List<List<String>> peopleTable(Map<String, dynamic> json) =>
      (eventDocument(json)['tables']! as List<Map<String, Object>>)[0]['rows']!
          as List<List<String>>;

  test('packs cell shows exactly the selected categories', () {
    for (final (veg, nonVeg, expected) in [
      (150, null, 'சைவம் (Veg): 150'),
      (null, 60, 'அசைவம் (Non-Veg): 60'),
      (150, 60, 'சைவம் (Veg): 150\nஅசைவம் (Non-Veg): 60'),
    ]) {
      final rows = peopleTable({'veg_count': veg, 'non_veg_count': nonVeg});
      expect(rows[0][2], '$packsHeading\n$expected');
      expect(rows[1][2], 'சர்வீஸ் ஸ்டூடெண்ட்ஸ்');
      expect(rows[2][2], 'Cleaning');
    }
  });

  test('no packs cell when neither category is selected', () {
    final rows = peopleTable({'veg_count': null, 'non_veg_count': null});
    expect(rows.map((r) => r[2]).where((v) => v.isNotEmpty), [
      'சர்வீஸ் ஸ்டூடெண்ட்ஸ்',
      'Cleaning',
    ]);
  });

  test('Ladies never reaches the PDF, even from an old record', () {
    final doc = eventDocument({
      'staff': [
        {'staff_type': 'ladies', 'name_or_count': '4'},
      ],
    });
    expect('$doc', isNot(contains('லேடிஸ்')));
    expect('$doc', isNot(contains('Ladies')));
  });

  test('times print as 12-hour in the event PDF and the report', () {
    expect(peopleTable({'event_time': '18:30'})[2][1], '06:30 PM');
    final report = reportDocument('r', 'x', [
      {'event_time': '13:00'},
    ]);
    final table = (report['tables']! as List<Map<String, Object>>)[0];
    expect((table['rows']! as List<List<String>>)[0][1], '01:00 PM');
  });

  test('name and event date are printed only once', () {
    final cells = peopleTable({
      'customer_name': 'ராமு',
      'event_date': '2027-01-05',
      'veg_count': 40,
    }).expand((row) => row);
    expect(cells.where((c) => c == 'ராமு'), hasLength(1));
    expect(cells.where((c) => c == '05-01-2027 (செவ்வாய்)'), hasLength(1));
  });

  test('the cleaning category is labelled Cleaning; Veg names are unchanged',
      () {
    expect(staffTypes['cleaning'], 'Cleaning');
    expect(dietTypes.values, ['சைவம் (Veg)', 'அசைவம் (Non-Veg)']);
  });
}
