import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../core/api/auth_service.dart';
import '../../core/events/event_service.dart';
import '../../core/widgets/widgets.dart';
import '../pdf/pdf_layout.dart';
import '../pdf/pdf_native.dart';
import '../pdf/pdf_screen.dart';
import 'form_widgets.dart';

/// Viewing a saved version never creates one; only the create button does.
class EventPdfActions extends StatefulWidget {
  const EventPdfActions({
    super.key,
    required this.auth,
    required this.event,
    this.canDelete = false,
  });

  final AuthService auth;
  final Map<String, dynamic> event;

  /// Administrators and the event's creator. The server checks this again.
  final bool canDelete;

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
    _reload();
  }

  void _reload() {
    // A block body: setState must not be given a Future.
    if (mounted) {
      setState(() {
        _versions = _load();
      });
    }
  }

  Future<void> _delete(Object version) async {
    if (!await ask(
      context,
      'PDF நீக்கு',
      'PDF பதிப்பு $version-ஐ நீக்கவா? இதை மீட்க முடியாது.',
    )) {
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      await widget.auth.delete('/api/events/$_id/pdfs/$version');
      message = 'PDF பதிப்பு $version நீக்கப்பட்டது.';
    } on ApiException catch (e) {
      if (e.endsSession) return;
      message = e.code == 'NOT_FOUND'
          ? 'இந்த PDF கிடைக்கவில்லை. பட்டியல் புதுப்பிக்கப்பட்டது.'
          : e.tamilMessage;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    _reload();
  }

  Widget _version(Map<dynamic, dynamic> v) {
    final open = OutlinedButton(
      onPressed: () => openPdf(
        context,
        _name,
        () => widget.auth.bytes(
          '/api/events/$_id/pdfs/${v['version']}/download',
        ),
      ),
      child: Text('சேமித்த PDF – பதிப்பு ${v['version']}'),
    );
    // The latest version has no delete button.
    if (!widget.canDelete || v['is_current'] != false) return open;
    return Row(
      children: [
        Expanded(child: open),
        IconButton(
          tooltip: 'PDF பதிப்பு ${v['version']} நீக்கு',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _delete(v['version'] as Object),
        ),
      ],
    );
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
              for (final v in list) _version(v as Map),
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
