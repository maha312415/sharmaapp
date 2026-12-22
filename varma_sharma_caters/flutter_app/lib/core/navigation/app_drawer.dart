import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../api/auth_service.dart';
import '../widgets/widgets.dart';
import 'menu.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key, required this.auth, required this.user});

  final AuthService auth;
  final AppUser user;

  @override
  Widget build(BuildContext context) => Drawer(
        backgroundColor: AppColors.cream,
        child: SafeArea(
          child: ListView(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Logo(fraction: 0.15),
              ),
              for (final item in menuFor(user))
                ListTile(
                  leading: Icon(item.icon, color: AppColors.red),
                  title: Text(item.label),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, item.route);
                  },
                ),
              const Divider(color: AppColors.lightGold),
              ListTile(
                leading: const Icon(Icons.logout, color: AppColors.red),
                title: const Text('வெளியேறவும்'),
                onTap: () => confirmLogout(context, auth),
              ),
            ],
          ),
        ),
      );
}
