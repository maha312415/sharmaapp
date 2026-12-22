// Runs the app's API layer against a real backend with TEST accounts.
// dart run tool/live_check.dart <baseUrl> <admin> <password> <staff> <password>
// The staff password is changed to <password>x by this check.
import 'dart:io';

import 'package:varma_sharma_caters/core/api/api_exception.dart';
import 'package:varma_sharma_caters/core/api/auth_service.dart';
import 'package:varma_sharma_caters/core/api/dashboard_service.dart';
import 'package:varma_sharma_caters/core/storage/token_store.dart';

class Memory implements TokenStore {
  String? token;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String value) async => token = value;
  @override
  Future<void> clear() async => token = null;
}

void check(String name, bool ok) {
  stdout.writeln('${ok ? 'PASS' : 'FAIL'}  $name');
  if (!ok) exitCode = 1;
}

Future<ApiException?> failure(Future<Object?> f) async {
  try {
    await f;
    return null;
  } on ApiException catch (e) {
    return e;
  }
}

Future<void> main(List<String> a) async {
  final admin = AuthService(store: Memory(), baseUrl: a[0]);
  final store = Memory();
  final staff = AuthService(store: store, baseUrl: a[0]);
  var expired = 0;
  staff.onSessionExpired = () => expired++;

  check('admin role', (await admin.login(a[1], a[2])).isAdmin);
  check('staff role', !(await staff.login(a[3], a[4])).isAdmin);
  final d = await loadDashboard(staff);
  stdout.writeln(
    '      total=${d.total} upcoming=${d.upcomingTotal} '
    'today=${d.today} week=${d.week} month=${d.month} '
    'recent=${d.recent.length}',
  );
  check('dashboard loads', d.total >= d.upcomingTotal);
  check('admin lists users', (await admin.get('/api/users'))['users'] is List);
  check(
    'staff gets 403 on users',
    (await failure(staff.get('/api/users')))?.status == 403,
  );
  check(
    'food catalogue',
    (await staff.get('/api/food-catalog'))['items'] is List,
  );
  final wrong = await failure(staff.changePassword('nope1234', '${a[4]}x'));
  check(
    'wrong current password',
    wrong?.fields.contains('current_password') ?? false,
  );
  await staff.changePassword(a[4], '${a[4]}x');
  check('password changed', await staff.restoreSession() != null);
  final token = store.token!;
  await staff.logout();
  check('logout clears token', store.token == null);
  store.token = token;
  check(
    'revoked token rejected',
    (await failure(staff.get('/api/events')))?.status == 401,
  );
  check('expiry handled', expired == 1 && store.token == null);
  await admin.logout();
  exit(exitCode);
}
