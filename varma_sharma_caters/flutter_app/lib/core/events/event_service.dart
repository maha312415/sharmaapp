import 'dart:convert';

import '../api/api_exception.dart';
import '../api/auth_service.dart';
import 'event_form.dart';

Future<Map<String, dynamic>> getEvent(AuthService auth, Object id) =>
    auth.get('/api/events/$id');

/// Creates when [id] is null, otherwise updates. Safe to press again after a
/// network failure. The server writes each save in one transaction.
Future<Map<String, dynamic>> saveEvent(
  AuthService auth,
  EventForm form, {
  int? id,
  required String uid,
}) async {
  if (id == null) {
    try {
      return await auth.post('/api/events', {
        ...form.toJson(),
        'event_uid': uid,
      });
    } on ApiException catch (e) {
      if (e.code != 'EVENT_EXISTS') rethrow;
      // An earlier attempt arrived but its reply was lost. Apply any changes.
      final saved = await getEvent(auth, uid);
      return auth.put('/api/events/$uid', {
        ...form.toJson(),
        'row_version': saved['row_version'],
      });
    }
  }
  try {
    return await auth.put('/api/events/$id', {
      ...form.toJson(),
      'row_version': form.rowVersion,
    });
  } on ApiException catch (e) {
    if (e.code != 'VERSION_CONFLICT') rethrow;
    // If the server already holds exactly this data, our own save succeeded.
    final saved = await getEvent(auth, id);
    if (jsonEncode(EventForm.fromJson(saved).toJson()) !=
        jsonEncode(form.toJson())) {
      rethrow;
    }
    return saved;
  }
}

/// Soft delete on the server; administrators only.
Future<void> cancelEvent(AuthService auth, int id) =>
    auth.delete('/api/events/$id');
