import '../../core/events/event_form.dart';

/// Heading of the Veg / Non-Veg count cell.
const packsHeading = 'Number of Packs / நபர்கள்';

/// Tables drawn by the Android renderer. `widths` are relative.
Map<String, Object> _table(
  String title,
  List<int> widths,
  List<String> head,
  List<List<String>> rows,
) =>
    {'title': title, 'widths': widths, 'head': head, 'rows': rows};

String _peopleCell((String, String, String) row) {
  final (label, value, contact) = row;
  return [
    value.isEmpty ? label : '$label: $value',
    if (contact.isNotEmpty) contact,
  ].join('\n');
}

Map<String, Object> eventDocument(Map<String, dynamic> json) {
  final f = EventForm.fromJson(json);
  // Name and event date are not repeated here: they have their own columns.
  final left = [
    ('போன் நம்பர்', f.phone),
    ('இடம்', f.location),
    ('நிகழ்ச்சி நேரம்', time12(f.time)),
    ('குறிப்பு', f.notes),
  ];
  // Only selected categories appear; together they form one labelled cell.
  final packs = [
    for (final type in dietTypes.entries)
      if (f.diet[type.key] != null) '${type.value}: ${f.diet[type.key]}',
  ];
  final people = [
    if (packs.isNotEmpty) [packsHeading, ...packs].join('\n'),
    // peopleRows starts with the selected categories, already listed above.
    for (final row in f.peopleRows.skip(packs.length)) _peopleCell(row),
  ];
  return {
    'title': 'வர்மா சர்மா கேட்டர்ஸ்',
    'subtitle': 'நிகழ்ச்சி தொகுப்பு படிவம் • ${json['event_code']}',
    'tables': [
      _table(
        'நிகழ்ச்சி விவரம் / உணவு மற்றும் பணியாளர்கள் விவரம்',
        [16, 27, 26, 16, 15],
        ['விவரம்', '', 'பணியாளர் வகை / எண்ணிக்கை', 'பெயர்', 'தேதி'],
        [
          // Name and event date fill the two right-hand columns of the first
          // row, so each count and contact sits under its category.
          for (final (i, (label, value)) in left.indexed)
            [
              label,
              value,
              i < people.length ? people[i] : '',
              i == 0 ? f.name : '',
              i == 0 ? tamilDate(f.date) : '',
            ],
        ],
      ),
      _table(
        'உணவு விவரங்கள்',
        [10, 48, 16, 26],
        ['எண்', 'உணவு பொருட்கள்', 'அளவு', 'குறிப்பு'],
        [
          for (final (i, r) in f.food.indexed)
            ['${i + 1}', r.item, r.quantity, r.notes],
        ],
      ),
    ],
  };
}

Map<String, Object> reportDocument(
  String title,
  String range,
  List<Map<String, dynamic>> events,
) =>
    {
      'title': 'வர்மா சர்மா கேட்டர்ஸ்',
      'subtitle': '$title • $range',
      'tables': [
        _table(
          'நிகழ்வுகள் எண்ணிக்கை: ${events.length}',
          [16, 12, 21, 17, 24, 10],
          ['தேதி', 'நேரம்', 'பெயர்', 'போன் நம்பர்', 'இடம்', 'உணவு'],
          [
            for (final e in events)
              [
                '${e['event_date']}',
                time12('${e['event_time']}'),
                '${e['customer_name']}',
                '${e['customer_phone']}',
                '${e['event_location']}',
                '${e['food_item_count']}',
              ],
          ],
        ),
      ],
    };
