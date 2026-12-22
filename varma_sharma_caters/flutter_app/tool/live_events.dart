// Event operations against a real backend with TEST accounts (creates data).
// dart run tool/live_events.dart <baseUrl> <admin> <password> <staff> <password>
import 'dart:convert';
import 'dart:io';

import 'package:varma_sharma_caters/core/api/auth_service.dart';
import 'package:varma_sharma_caters/core/events/event_form.dart';
import 'package:varma_sharma_caters/core/events/event_service.dart';

import 'live_check.dart' show Memory, check, failure;

String data(EventForm f) => jsonEncode(f.toJson());

Future<void> main(List<String> a) async {
  final admin = AuthService(store: Memory(), baseUrl: a[0]);
  final staff = AuthService(store: Memory(), baseUrl: a[0]);
  await admin.login(a[1], a[2]);
  await staff.login(a[3], a[4]);
  final item = (await admin.post('/api/food-catalog', {
    'name': 'இட்லி ${newEventUid().substring(0, 8)}',
  }));
  final itemId = (item['item'] ?? item)['id'] as int;

  final form = EventForm()
    ..name = 'ராமசாமி'
    ..phone = '98765 43210'
    ..location = 'கோயம்புத்தூர்'
    ..date = '2027-01-15'
    ..time = '09:30';
  for (final row in form.staff.values) {
    row
      ..value = 'குமார்'
      ..contact = '9123456780';
  }
  for (var i = 0; i < foodRowCount; i++) {
    form.food[i]
      ..item = 'உணவு ${i + 1}'
      ..quantity = '${i + 1} கிலோ'
      ..notes = 'குறிப்பு ${i + 1}';
  }
  form.food[0].catalogId = itemId;
  check('form is valid', form.validate().isEmpty);

  final uid = newEventUid();
  final made = await saveEvent(staff, form, uid: uid);
  final id = made['id'] as int;
  final read = EventForm.fromJson(await getEvent(staff, id));
  check(
    'all 20 rows, 6 staff and Tamil text read back',
    data(read) == data(form),
  );

  read.location = 'மதுரை';
  read.food[19].item = '';
  read.food[19].quantity = '';
  read.food[19].notes = '';
  final edited = await saveEvent(staff, read, id: id, uid: uid);
  check('edit saved', data(EventForm.fromJson(edited)) == data(read));
  check(
    'lost-reply edit retry succeeds',
    (await saveEvent(staff, read, id: id, uid: uid))['id'] == id,
  );
  check(
    'lost-reply create retry makes no duplicate',
    (await saveEvent(staff, read, uid: uid))['id'] == id,
  );

  read.name = 'பழைய பதிப்பு';
  check(
    'stale edit is a conflict',
    (await failure(saveEvent(staff, read, id: id, uid: uid)))?.code ==
        'VERSION_CONFLICT',
  );

  final bad = EventForm.fromJson(await getEvent(staff, id))
    ..food[2].catalogId = 999999;
  final error = await failure(saveEvent(staff, bad, id: id, uid: uid));
  check(
    'server field error maps to row 3',
    error?.fields.map(bad.localKey).contains('food.2.item') ?? false,
  );
  final after = EventForm.fromJson(await getEvent(staff, id));
  check('rejected save changed nothing', after.location == 'மதுரை');

  final other = await saveEvent(admin, form, uid: newEventUid());
  final theirs = EventForm.fromJson(other);
  check(
    'staff cannot edit another user\'s event',
    (await failure(saveEvent(staff, theirs, id: other['id'] as int, uid: uid)))
            ?.status ==
        403,
  );
  check(
    'staff cannot cancel',
    (await failure(cancelEvent(staff, id)))?.status == 403,
  );
  await cancelEvent(admin, id);
  check(
    'cancelled event is gone',
    (await failure(getEvent(staff, id)))?.code == 'NOT_FOUND',
  );
  await staff.logout();
  await admin.logout();
  exit(exitCode);
}
