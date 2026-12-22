import 'package:flutter/material.dart';

import '../../core/api/auth_service.dart';
import '../../core/widgets/edit_dialog.dart';
import '../../core/widgets/load_view.dart';

class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key, required this.auth, required this.user});

  final AuthService auth;
  final AppUser user;

  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  int _revision = 0;
  AuthService get auth => widget.auth;

  void _reload() {
    if (mounted) setState(() => _revision++);
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final saved = await editDialog(
      context,
      title: item == null ? 'உணவு சேர்' : 'உணவைத் திருத்து',
      fields: {
        'name': '${item?['name'] ?? ''}',
        'default_unit': '${item?['default_unit'] ?? ''}',
      },
      save: (body) => item == null
          ? auth.post('/api/food-catalog', body)
          : auth.put('/api/food-catalog/${item['id']}', body),
    );
    if (saved) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final admin = widget.user.isAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('உணவுப் பட்டியல்')),
      floatingActionButton: admin
          ? FloatingActionButton.extended(
              onPressed: _edit,
              icon: const Icon(Icons.add),
              label: const Text('உணவு சேர்'),
            )
          : null,
      body: LoadView<List<dynamic>>(
        key: ValueKey(_revision),
        load: () async => (await auth.get(
          '/api/food-catalog',
          admin ? {'include_inactive': '1'} : null,
        ))['items'] as List,
        builder: (context, items) => [
          if (items.isEmpty)
            const EmptyNote('உணவுப் பட்டியலில் இன்னும் எதுவும் இல்லை.'),
          for (final item in items)
            Card(
              child: ListTile(
                title: Text('${item['name']}'),
                subtitle: Text('${item['default_unit'] ?? ''}'),
                onTap: admin ? () => _edit(item as Map<String, dynamic>) : null,
                trailing: admin
                    ? Switch(
                        value: item['is_active'] == true,
                        onChanged: (on) async {
                          await tryChange(
                            context,
                            () => auth.patch(
                              '/api/food-catalog/${item['id']}/status',
                              {'is_active': on},
                            ),
                          );
                          _reload();
                        },
                      )
                    : null,
              ),
            ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }
}
