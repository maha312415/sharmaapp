import 'package:flutter_test/flutter_test.dart';
import 'package:varma_sharma_caters/core/events/event_form.dart';
import 'package:varma_sharma_caters/features/pdf/pdf_layout.dart';

void main() {
  test('event PDF has single left-hand column and twenty food rows', () {
    final doc = eventDocument({
      'event_code': 'EV-1',
      'customer_name': 'ராமு',
      'food_items': [
        {'row_no': 20, 'item_name': 'இட்லி', 'quantity': '10', 'notes': ''},
      ],
    });
    final tables = doc['tables']! as List<Map<String, Object>>;
    expect(tables[0]['widths']! as List, hasLength(2));
    final food = tables[1]['rows']! as List<List<String>>;
    expect(food, hasLength(20));
    expect(food.last, ['20', 'இட்லி', '10', '']);
  });

  test('every detail is listed down the left, in order', () {
    final doc = eventDocument({
      'customer_name': 'ராமு',
      'customer_phone': '9876500000',
      'event_location': 'சேலம்',
      'event_date': '2027-01-05',
      'event_time': '18:30',
      'notes': 'குறிப்புரை',
      'veg_count': 40,
      'non_veg_count': 10,
      'staff': [
        {
          'staff_type': 'cleaning',
          'name_or_count': '2',
          'contact_number': '9876543210'
        },
      ],
    });
    final table = (doc['tables']! as List<Map<String, Object>>)[0];
    expect(table['head']! as List<String>, ['விவரம்', '']);
    expect(table['rows']! as List<List<String>>, [
      ['பெயர்', 'ராமு'],
      ['போன் நம்பர்', '9876500000'],
      ['இடம்', 'சேலம்'],
      ['தேதி / கிழமை', '05-01-2027 (செவ்வாய்)'],
      ['நிகழ்ச்சி நேரம்', '06:30 PM'],
      ['குறிப்பு', 'குறிப்புரை'],
      ['பணியாளர் வகை / எண்ணிக்கை', ''],
      [packsHeading, 'சைவம் (Veg): 40\nஅசைவம் (Non-Veg): 10'],
      ['சர்வீஸ் ஸ்டூடெண்ட்ஸ்', ''],
      ['Cleaning', '2\n9876543210'],
    ]);
  });

  List<List<String>> peopleTable(Map<String, dynamic> json) =>
      (eventDocument(json)['tables']! as List<Map<String, Object>>)[0]['rows']!
          as List<List<String>>;

  test('packs row shows exactly the selected categories', () {
    for (final (veg, nonVeg, expected) in [
      (150, null, 'சைவம் (Veg): 150'),
      (null, 60, 'அசைவம் (Non-Veg): 60'),
      (150, 60, 'சைவம் (Veg): 150\nஅசைவம் (Non-Veg): 60'),
    ]) {
      final rows = peopleTable({'veg_count': veg, 'non_veg_count': nonVeg});
      expect(rows[7], [packsHeading, expected]);
    }
  });

  test('no packs row when neither category is selected', () {
    final rows = peopleTable({'veg_count': null, 'non_veg_count': null});
    expect(rows.skip(7).map((r) => r[0]), ['சர்வீஸ் ஸ்டூடெண்ட்ஸ்', 'Cleaning']);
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
    expect(peopleTable({'event_time': '18:30'})[4][1], '06:30 PM');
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

  test('payment status is shown in Tamil', () {
    expect(paymentLabel('PAID'), 'செலுத்தப்பட்டது');
    expect(paymentLabel('UNPAID'), 'செலுத்தப்படவில்லை');
  });
}
