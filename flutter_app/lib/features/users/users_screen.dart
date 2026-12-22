import 'package:flutter/material.dart';

import '../../core/api/auth_service.dart';
import '../../core/widgets/edit_dialog.dart';
import '../../core/widgets/load_view.dart';
import '../events/form_widgets.dart';

/// Administrators only; the server enforces this on every request.
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key, required this.auth});

  final AuthService auth;

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  int _revision = 0;
  AuthService get auth => widget.auth;

  void _reload() {
    if (mounted) setState(() => _revision++);
  }

  Future<void> _edit([Map<String, dynamic>? u]) async {
    final saved = await editDialog(
      context,
      title: u == null ? 'பயனர் சேர்' : 'பயனரைத் திருத்து',
      fields: {
        if (u == null) 'username': '',
        'full_name': '${u?['full_name'] ?? ''}',
        'phone': '${u?['phone'] ?? ''}',
        if (u == null) 'password': '',
      },
      admin: u?['role'] == 'admin',
      save: (body) => u == null
          ? auth.post('/api/users', body)
          : auth.put('/api/users/${u['id']}', body),
    );
    if (saved) _reload();
  }

  Future<void> _password(String path) async {
    final saved = await editDialog(
      context,
      title: 'கடவுச்சொல்லை மீட்டமை',
      fields: {'temporary_password': ''},
      save: (body) => auth.post(path, body),
    );
    if (saved) _reload();
  }

  Future<void> _complete(Map<String, dynamic> r) async {
    if (!await ask(
      context,
      'கோரிக்கையை நிறைவேற்று',
      '${r['full_name']} அவர்களுக்குத் தற்காலிகக் கடவுச்சொல் அமைக்கவா?',
    )) {
      return;
    }
    if (!mounted) return;
    await _password('/api/password-reset-requests/${r['id']}/complete');
    // Also refreshes if another administrator handled it meanwhile.
    _reload();
  }

  Future<void> _reject(Map<String, dynamic> r) async {
    if (!await ask(
      context,
      'கோரிக்கையை நிராகரி',
      '${r['full_name']} அவர்களின் கடவுச்சொல் கோரிக்கையை நிராகரிக்கவா?',
    )) {
      return;
    }
    if (!mounted) return;
    await tryChange(
      context,
      () => auth.post('/api/password-reset-requests/${r['id']}/reject', {}),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('பயனர் மேலாண்மை')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _edit,
          icon: const Icon(Icons.person_add),
          label: const Text('பயனர் சேர்'),
        ),
        body: LoadView<(List<dynamic>, List<dynamic>)>(
          key: ValueKey(_revision),
          load: () async => (
            (await auth.get('/api/users'))['users'] as List,
            (await auth.get('/api/password-reset-requests'))['requests']
                as List,
          ),
          builder: (context, data) => [
            for (final r in data.$2)
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.lock_reset),
                      title: Text('கடவுச்சொல் கோரிக்கை: ${r['full_name']}'),
                      subtitle: Text('${r['username']}'),
                    ),
                    OverflowBar(
                      alignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => _reject(r as Map<String, dynamic>),
                          child: const Text('நிராகரி'),
                        ),
                        TextButton(
                          onPressed: () => _complete(r as Map<String, dynamic>),
                          child: const Text('நிறைவேற்று'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            if (data.$1.isEmpty) const EmptyNote('பயனர்கள் இல்லை.'),
            for (final u in data.$1)
              Card(
                child: ListTile(
                  title: Text('${u['full_name']}'),
                  subtitle: Text(
                    '${u['username']} • ${u['role'] == 'admin' ? 'நிர்வாகி' : 'பணியாளர்'}'
                    ' • ${u['is_active'] == true ? 'செயலில்' : 'முடக்கம்'}',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) async {
                      if (action == 'edit') {
                        await _edit(u as Map<String, dynamic>);
                      } else if (action == 'password') {
                        await _password('/api/users/${u['id']}/reset-password');
                      } else {
                        await tryChange(
                          context,
                          () => auth.patch('/api/users/${u['id']}/status', {
                            'is_active': u['is_active'] != true,
                          }),
                        );
                        _reload();
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('திருத்து'),
                      ),
                      const PopupMenuItem(
                        value: 'password',
                        child: Text('கடவுச்சொல்லை மீட்டமை'),
                      ),
                      PopupMenuItem(
                        value: 'status',
                        child: Text(
                          u['is_active'] == true ? 'முடக்கு' : 'செயல்படுத்து',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 80),
          ],
        ),
      );
}
