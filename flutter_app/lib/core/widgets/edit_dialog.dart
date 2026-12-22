import 'package:flutter/material.dart';

import '../api/api_exception.dart';

const _fieldNames = {
  'username': 'பயனர் பெயர் (ஆங்கில எழுத்துகள்)',
  'full_name': 'முழுப் பெயர்',
  'phone': 'போன் நம்பர்',
  'password': 'கடவுச்சொல்',
  'temporary_password': 'தற்காலிகக் கடவுச்சொல்',
  'name': 'உணவின் பெயர்',
  'default_unit': 'அளவு அலகு',
};

/// A small form that stays open until the server accepts it. True when saved.
Future<bool> editDialog(
  BuildContext context, {
  required String title,
  required Map<String, String> fields,
  required Future<void> Function(Map<String, dynamic>) save,
  bool? admin,
}) async {
  final values = Map<String, String>.of(fields);
  var isAdmin = admin ?? false;
  var busy = false;
  String? error;
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setState) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Column(
          children: [
            for (final key in fields.keys)
              TextFormField(
                initialValue: fields[key],
                obscureText: key.contains('password'),
                decoration: InputDecoration(labelText: _fieldNames[key]),
                onChanged: (v) => values[key] = v,
              ),
            if (admin != null)
              SwitchListTile(
                title: const Text('நிர்வாகி'),
                value: isAdmin,
                onChanged: (v) => setState(() => isAdmin = v),
              ),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(dialog, false),
            child: const Text('ரத்து'),
          ),
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    try {
                      await save({
                        for (final e in values.entries)
                          e.key: e.key.contains('password')
                              ? e.value
                              : e.value.trim(),
                        if (admin != null) 'role': isAdmin ? 'admin' : 'staff',
                      });
                      if (dialog.mounted) Navigator.pop(dialog, true);
                    } on ApiException catch (e) {
                      if (!dialog.mounted) return;
                      final bad = e.fields
                          .map((f) => _fieldNames[f])
                          .nonNulls
                          .join(', ');
                      setState(() {
                        busy = false;
                        error = '${e.tamilMessage} $bad';
                      });
                    }
                  },
            child: const Text('சேமி'),
          ),
        ],
      ),
    ),
  );
  return saved ?? false;
}

/// Runs a one-tap change and reports a failure in Tamil.
Future<void> tryChange(
  BuildContext context,
  Future<void> Function() change,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await change();
  } on ApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.tamilMessage)));
  }
}
