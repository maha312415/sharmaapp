import 'package:flutter/material.dart';

import '../../app/routes/routes.dart';
import '../../app/theme/app_theme.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/auth_service.dart';
import '../../core/events/event_form.dart';
import '../../core/events/event_service.dart';
import '../../core/events/events_revision.dart';
import '../../core/widgets/load_view.dart';
import '../../core/widgets/widgets.dart';
import 'event_pdf_actions.dart';
import 'form_widgets.dart';

class EventDetailScreen extends StatelessWidget {
  const EventDetailScreen({
    super.key,
    required this.auth,
    required this.user,
    required this.eventId,
  });

  final AuthService auth;
  final AppUser user;
  final int eventId;

  Future<void> _cancel(BuildContext context) async {
    if (!await ask(
      context,
      'நிகழ்வை ரத்துசெய்',
      'இந்த நிகழ்வை ரத்து செய்யவா? அது பட்டியல்களில் இருந்து நீங்கும்.',
    )) {
      return;
    }
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await cancelEvent(auth, eventId);
      messenger.showSnackBar(
        const SnackBar(content: Text('நிகழ்வு ரத்து செய்யப்பட்டது.')),
      );
      // Leave first, so this screen does not reload a cancelled event.
      navigator.pop();
      eventsRevision.value++;
    } on ApiException catch (e) {
      if (!e.endsSession) {
        messenger.showSnackBar(SnackBar(content: Text(e.tamilMessage)));
      }
    }
  }

  static Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: SizedBox(
          width: double.infinity,
          child: Text(
            '$label: ${value.isEmpty ? '—' : value}',
            style: textStyle(15),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('நிகழ்வு விவரம்')),
        body: ValueListenableBuilder<int>(
          valueListenable: eventsRevision,
          builder: (_, revision, __) => LoadView<Map<String, dynamic>>(
            key: ValueKey(revision),
            load: () => getEvent(auth, eventId),
            builder: (context, json) {
              final form = EventForm.fromJson(json);
              // The server enforces the same two rules.
              final canEdit = user.isAdmin || json['created_by'] == user.id;
              return [
                Text(
                  '${json['event_code']}',
                  textAlign: TextAlign.center,
                  style: textStyle(18, weight: 800, color: AppColors.red),
                ),
                FormSection('வாடிக்கையாளர் விவரம்', [
                  _line('பெயர்', form.name),
                  _line('போன் நம்பர்', form.phone),
                ]),
                FormSection('நிகழ்ச்சி விவரம்', [
                  _line('இடம்', form.location),
                  _line('தேதி / கிழமை', tamilDate(form.date)),
                  _line('நிகழ்ச்சி நேரம்', time12(form.time)),
                  if (form.notes.isNotEmpty) _line('குறிப்பு', form.notes),
                ]),
                FormSection('உணவு மற்றும் பணியாளர்கள் விவரம்', [
                  for (final type in dietTypes.entries)
                    if (form.diet[type.key] != null)
                      _line('${type.value} நபர்கள்', form.diet[type.key]!),
                  if (form.legacyPersons.isNotEmpty)
                    _line(
                      '$legacyPersonsLabel (பழைய பதிவு)',
                      form.legacyPersons,
                    ),
                  for (final type in staffTypes.entries)
                    _line(
                      type.value,
                      [
                        form.staff[type.key]!.value,
                        form.staff[type.key]!.contact,
                      ].where((v) => v.isNotEmpty).join(' • '),
                    ),
                ]),
                FormSection('உணவு விவரங்கள்', [
                  for (final (i, row) in form.food.indexed)
                    _line(
                      '${i + 1}',
                      [
                        row.item,
                        if (row.quantity.isNotEmpty) 'அளவு: ${row.quantity}',
                        if (row.notes.isNotEmpty) 'குறிப்பு: ${row.notes}',
                      ].where((v) => v.isNotEmpty).join(' • '),
                    ),
                ]),
                FormSection('பதிவு விவரம்', [
                  _line('உருவாக்கியவர்', '${json['created_by_name'] ?? ''}'),
                  if (json['updated_by_name'] != null)
                    _line(
                      'கடைசியாகத் திருத்தியவர்',
                      '${json['updated_by_name']}',
                    ),
                ]),
                const SizedBox(height: 16),
                EventPdfActions(
                  auth: auth,
                  event: json,
                  canDelete: canEdit,
                ),
                if (canEdit)
                  PrimaryButton(
                    label: 'திருத்து',
                    onPressed: () => Navigator.pushNamed(
                      context,
                      Routes.editEvent,
                      arguments: eventId,
                    ),
                  ),
                if (user.isAdmin)
                  TextButton(
                    onPressed: () => _cancel(context),
                    child: const Text('நிகழ்வை ரத்துசெய்'),
                  ),
              ];
            },
          ),
        ),
      );
}
