// Makes sample PDFs with the app's own code and Android renderer.
// Needs a device or emulator:
//   flutter drive --driver=test_driver/integration_test.dart \
//     --target=integration_test/pdf_samples_test.dart
// The event data below is sample data. Nothing is read from or sent to a server.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:varma_sharma_caters/features/pdf/pdf_layout.dart';
import 'package:varma_sharma_caters/features/pdf/pdf_native.dart';

Map<String, dynamic> _event(
  String code,
  String name,
  String date,
  Map<String, dynamic> extra,
) =>
    {
      'event_code': code,
      'customer_name': name,
      'customer_phone': '9876543210',
      'event_location': 'கோயம்புத்தூர்',
      'event_date': date,
      'event_time': '18:30',
      'food_items': [
        for (var i = 1; i <= 13; i++)
          {
            'row_no': i,
            'item_name': 'நெய் மிளகு பொங்கல்',
            'quantity': '110 நபர்',
            'notes': 'ஹாட் பாக்ஸ்',
          },
      ],
      'staff': [
        {
          'staff_type': 'service_students',
          'name_or_count': '8',
          'contact_number': '9876500001',
        },
        {'staff_type': 'cleaning', 'name_or_count': '2'},
      ],
      ...extra,
    };

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('real PDFs: new, old and long-name events', (tester) async {
    final events = {
      'new_event': _event('VS-SAMPLE-1', 'கார்த்திக் குமார்', '2027-01-15', {
        'veg_count': 120,
        'non_veg_count': 80,
      }),
      'veg_only': _event('VS-SAMPLE-5', 'அருண்', '2027-01-18', {
        'veg_count': 60,
        'event_time': '09:00',
      }),
      'non_veg_only': _event('VS-SAMPLE-4', 'பிரியா', '2027-01-20', {
        'non_veg_count': 75,
        'event_time': '12:00',
      }),
      'old_event': _event('VS-SAMPLE-2', 'Dr மோகன் ராஜ்', '2026-12-25', {
        'event_time': '09:00',
        'legacy_persons': {'name_or_count': '100'},
      }),
      'long_name': _event(
        'VS-SAMPLE-3',
        'ஸ்ரீமதி விஜயலட்சுமி வெங்கடசுப்பிரமணியன் மற்றும் '
            'திரு ராமகிருஷ்ணன் குடும்பத்தினர்',
        '2027-02-03',
        {'veg_count': 100000, 'event_time': '13:00'},
      ),
    };
    events['midnight_empty_optionals'] = {
      'event_code': 'VS-SAMPLE-6',
      'customer_name': 'ரவி',
      'event_date': '2027-02-05',
      'event_time': '00:00',
    };
    final documents = {
      for (final e in events.entries) e.key: eventDocument(e.value),
      'history_report': reportDocument('வரலாறு', 'SAMPLE', [
        for (var i = 0; i < 90; i++)
          _event('VS-R-$i', 'மாதிரி $i', '2027-01-15', {
            'event_time': i.isEven ? '00:00' : '12:00',
            'food_item_count': 13,
          }),
      ]),
    };
    final files = <String, dynamic>{};
    for (final entry in documents.entries) {
      final pdf = await buildPdf(entry.value);
      expect(ascii.decode(pdf.sublist(0, 5)), '%PDF-');
      files['${entry.key}.pdf'] = base64Encode(pdf);
      final pages = await pageCount(pdf);
      expect(pages, greaterThan(entry.key == 'history_report' ? 1 : 0));
      for (var i = 0; i < pages; i++) {
        final image = await pageImage(pdf, i);
        files['${entry.key}_page${i + 1}.png'] = base64Encode(image);
      }
    }
    binding.reportData = files;
  });
}
