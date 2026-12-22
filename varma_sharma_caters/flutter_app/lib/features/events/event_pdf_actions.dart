import 'package:flutter/material.dart';

import '../../core/api/auth_service.dart';
import '../../core/events/event_service.dart';
import '../../core/widgets/widgets.dart';
import '../pdf/pdf_layout.dart';
import '../pdf/pdf_native.dart';
import '../pdf/pdf_screen.dart';

/// Viewing a saved version never creates one; only the create button does.
class EventPdfActions extends StatefulWidget {
  const EventPdfActions({super.key, required this.auth, required this.event});

  final AuthService auth;
  final Map<String, dynamic> event;

  @override
  State<EventPdfActions> createState() => _EventPdfActionsState();
}

class _EventPdfActionsState extends State<EventPdfActions> {
  late Future<List<dynamic>> _versions = _load();

  int get _id => widget.event['id'] as int;
  String get _name => '${widget.event['event_code']}.pdf';

  Future<List<dynamic>> _load() async =>
      (await widget.auth.get('/api/events/$_id/pdfs'))['versions'] as List;

  Future<void> _create() async {
    await openPdf(context, _name, () async {
      final saved = await getEvent(widget.auth, _id);
      final pdf = await buildPdf(eventDocument(saved));
      await widget.auth.uploadPdf(_id, pdf, saved['row_version'] as Object);
      return pdf;
    });
    if (mounted) setState(() => _versions = _load());
  }

  bool _stale(Map<dynamic, dynamic> latest) {
    final made = DateTime.tryParse('${latest['created_at']}');
    final edited = DateTime.tryParse('${widget.event['updated_at']}');
    return made != null && edited != null && edited.isAfter(made);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
        future: _versions,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data ?? const [];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (snap.hasError)
                const Text('சேமித்த PDF பட்டியலைப் பெற முடியவில்லை.'),
              if (list.isNotEmpty && _stale(list.first as Map))
                const Text(
                  'நிகழ்வு திருத்தப்பட்டது. PDF-ஐ மீண்டும் உருவாக்கவும்.',
                ),
              for (final v in list)
                OutlinedButton(
                  onPressed: () => openPdf(
                    context,
                    _name,
                    () => widget.auth.bytes(
                      '/api/events/$_id/pdfs/${v['version']}/download',
                    ),
                  ),
                  child: Text('சேமித்த PDF – பதிப்பு ${v['version']}'),
                ),
              PrimaryButton(
                label:
                    list.isEmpty ? 'PDF உருவாக்கு' : 'PDF மீண்டும் உருவாக்கு',
                onPressed: _create,
              ),
            ],
          );
        },
      );
}
