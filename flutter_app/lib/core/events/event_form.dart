import 'dart:math';

/// Form data and rules. Plain Dart, so it can be checked against the server.
const staffTypes = {
  'service_students': 'சர்வீஸ் ஸ்டூடெண்ட்ஸ்',
  'cleaning': 'கிளீனிங்',
};

/// Person categories, keyed by their server field.
const dietTypes = {
  'veg_count': 'சைவம் (Veg)',
  'non_veg_count': 'அசைவம் (Non-Veg)',
};
const maxPersons = 100000;

/// Label of the unsplit count kept by records saved before Veg / Non-Veg.
const legacyPersonsLabel = 'நபர்கள்';
const foodRowCount = 20;

/// YYYY-MM-DD as typed, shown as DD-MM-YYYY with the Tamil weekday.
String tamilDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return '';
  const days = [
    'திங்கள்',
    'செவ்வாய்',
    'புதன்',
    'வியாழன்',
    'வெள்ளி',
    'சனி',
    'ஞாயிறு',
  ];
  return '${iso.split('-').reversed.join('-')} (${days[d.weekday - 1]})';
}

/// A stored 24-hour "HH:MM" shown as "hh:MM AM/PM". For display only: the value
/// that is saved and sent to the server stays 24-hour. Other text is unchanged.
String time12(String value) {
  final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)(:[0-5]\d)?$').firstMatch(value);
  if (m == null) return value;
  final h = int.parse(m[1]!);
  final hour = '${h % 12 == 0 ? 12 : h % 12}'.padLeft(2, '0');
  return '$hour:${m[2]} ${h < 12 ? 'AM' : 'PM'}';
}

class StaffRow {
  String value = '', contact = '';
}

class FoodRow {
  String item = '', quantity = '', notes = '';
  int? catalogId;
}

String cleanPhone(String v) => v.replaceAll(RegExp(r'[\s()\-]+'), '');

bool validPhone(String v) => RegExp(r'^\+?\d{10,14}$').hasMatch(cleanPhone(v));

/// Random version 4 UUID; lets a create be retried without duplicates.
String newEventUid() {
  final r = Random.secure();
  final b = List.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-'
      '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class EventForm {
  EventForm();

  EventForm.fromJson(Map<String, dynamic> j) {
    String s(Object? v) => v == null ? '' : '$v';
    name = s(j['customer_name']);
    phone = s(j['customer_phone']);
    location = s(j['event_location']);
    date = s(j['event_date']);
    time = s(j['event_time']);
    // Not on the printed form, but kept so that an edit never erases it.
    notes = s(j['notes']);
    rowVersion = j['row_version'] as int?;
    for (final key in dietTypes.keys) {
      if (j[key] != null) diet[key] = s(j[key]);
    }
    final old = j['legacy_persons'] as Map?;
    _legacyValue = s(old?['name_or_count']);
    _legacyContact = s(old?['contact_number']);
    for (final r in (j['staff'] as List? ?? const [])) {
      final row = staff[r['staff_type']];
      row?.value = s(r['name_or_count']);
      row?.contact = s(r['contact_number']);
    }
    for (final r in (j['food_items'] as List? ?? const [])) {
      final row = food[(r['row_no'] as int) - 1];
      row.item = s(r['item_name']);
      row.quantity = s(r['quantity']);
      row.notes = s(r['notes']);
      row.catalogId = r['catalog_item_id'] as int?;
    }
  }

  String name = '', phone = '', location = '', date = '', time = '';
  String notes = '';
  int? rowVersion;
  final staff = {for (final type in staffTypes.keys) type: StaffRow()};

  /// Count text for each category; null means the category is not ticked.
  final diet = <String, String?>{for (final key in dietTypes.keys) key: null};
  String _legacyValue = '', _legacyContact = '';

  /// The old count and contact, only while neither category is ticked.
  String get legacyPersons => diet.values.any((v) => v != null)
      ? ''
      : [_legacyValue, _legacyContact].where((v) => v.isNotEmpty).join(' • ');

  /// Rows of (label, value, contact) for the generated PDF.
  List<(String, String, String)> get peopleRows => [
        for (final type in dietTypes.entries)
          if (diet[type.key] != null) (type.value, diet[type.key]!, ''),
        if (legacyPersons.isNotEmpty)
          (legacyPersonsLabel, _legacyValue, _legacyContact),
        for (final type in staffTypes.entries)
          (type.value, staff[type.key]!.value, staff[type.key]!.contact),
      ];
  final food = List.generate(foodRowCount, (_) => FoodRow());

  List<String> get _sentStaff => [
        for (final e in staff.entries)
          if (e.value.value.trim().isNotEmpty ||
              e.value.contact.trim().isNotEmpty)
            e.key,
      ];

  List<int> get _sentFood => [
        for (var i = 0; i < foodRowCount; i++)
          if (food[i].item.trim().isNotEmpty) i,
      ];

  /// Field name to Tamil message, in screen order.
  Map<String, String> validate() {
    final errors = <String, String>{};
    void text(String key, String v, int max, [String? required]) {
      if (required != null && v.trim().isEmpty) {
        errors[key] = required;
      } else if (v.trim().runes.length > max) {
        errors[key] = '$max எழுத்துகளுக்குள் இருக்க வேண்டும்.';
      }
    }

    const badPhone = 'சரியான தொலைபேசி எண்ணை (10–14 இலக்கங்கள்) உள்ளிடவும்.';
    text('customer_name', name, 120, 'பெயரை உள்ளிடவும்.');
    if (!validPhone(phone)) errors['customer_phone'] = badPhone;
    text('event_location', location, 255, 'இடத்தை உள்ளிடவும்.');
    if (date.isEmpty) errors['event_date'] = 'தேதியைத் தேர்ந்தெடுக்கவும்.';
    if (time.isEmpty) errors['event_time'] = 'நேரத்தைத் தேர்ந்தெடுக்கவும்.';
    for (final e in diet.entries) {
      final count = e.value;
      if (count == null) continue;
      // Digits only: int.tryParse alone would also take "0x10" or "+5".
      final digits = RegExp(r'^\d{1,6}$').hasMatch(count.trim());
      final n = digits ? int.parse(count.trim()) : null;
      if (n == null || n < 1 || n > maxPersons) {
        errors[e.key] = 'எண்ணிக்கையை (1 முதல் $maxPersons வரை) உள்ளிடவும்.';
      }
    }
    for (final e in staff.entries) {
      text('staff.${e.key}.value', e.value.value, 100);
      if (e.value.contact.trim().isNotEmpty) {
        if (!validPhone(e.value.contact)) {
          errors['staff.${e.key}.contact'] = badPhone;
        }
        if (e.value.value.trim().isEmpty) {
          errors['staff.${e.key}.value'] = 'எண்ணிக்கை / பெயரை உள்ளிடவும்.';
        }
      }
    }
    for (var i = 0; i < foodRowCount; i++) {
      final r = food[i];
      final hasItem = r.item.trim().isNotEmpty;
      if (!hasItem &&
          (r.quantity.trim().isNotEmpty || r.notes.trim().isNotEmpty)) {
        errors['food.$i.item'] = 'உணவுப் பொருளை உள்ளிடவும்.';
      }
      if (hasItem && !RegExp(r'[1-9]').hasMatch(r.quantity)) {
        errors['food.$i.quantity'] = 'அளவை எண்ணுடன் உள்ளிடவும்.';
      }
      text('food.$i.item', r.item, 150, errors['food.$i.item']);
      text('food.$i.quantity', r.quantity, 50, errors['food.$i.quantity']);
      text('food.$i.notes', r.notes, 255);
    }
    return errors;
  }

  /// Maps a server field (indexed by position in the sent list) to a form key.
  String localKey(String serverKey) {
    final p = serverKey.split('.');
    if (p.length < 2) return serverKey;
    final i = int.tryParse(p[1]) ?? -1;
    final last = p.length > 2 ? p[2] : '';
    if (p[0] == 'staff' && i >= 0 && i < _sentStaff.length) {
      final part = last == 'contact_number' ? 'contact' : 'value';
      return 'staff.${_sentStaff[i]}.$part';
    }
    if (p[0] == 'food_items' && i >= 0 && i < _sentFood.length) {
      final part = last == 'quantity' || last == 'notes' ? last : 'item';
      return 'food.${_sentFood[i]}.$part';
    }
    return serverKey;
  }

  Map<String, Object?> toJson() => {
        'customer_name': name.trim(),
        'customer_phone': cleanPhone(phone),
        'event_location': location.trim(),
        'event_date': date,
        'event_time': time,
        'notes': notes.trim(),
        // Always sent: null tells the server the category is not selected.
        for (final e in diet.entries)
          e.key: e.value == null ? null : int.tryParse(e.value!.trim()),
        'staff': [
          for (final type in _sentStaff)
            {
              'staff_type': type,
              'name_or_count': staff[type]!.value.trim(),
              'contact_number': cleanPhone(staff[type]!.contact),
            },
        ],
        'food_items': [
          for (final i in _sentFood)
            {
              'row_no': i + 1,
              'item_name': food[i].item.trim(),
              'quantity': food[i].quantity.trim(),
              'notes': food[i].notes.trim(),
              if (food[i].catalogId != null)
                'catalog_item_id': food[i].catalogId,
            },
        ],
      };
}
