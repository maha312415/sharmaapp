import 'package:flutter/material.dart';

import '../../app/routes/routes.dart';
import '../../app/theme/app_theme.dart';
import '../../core/api/auth_service.dart';
import '../../core/navigation/menu.dart';
import '../../core/widgets/widgets.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.auth, required this.user});

  final AuthService auth;
  final AppUser user;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('சுயவிவரம்')),
        body: FitScreen(
          child: Column(
            children: [
              AppCard(
                child: Column(
                  children: [
                    for (final (label, value) in [
                      ('முழுப் பெயர்', user.fullName),
                      ('பயனர் பெயர்', user.username),
                      ('தொலைபேசி', user.phone.isEmpty ? '—' : user.phone),
                      ('பொறுப்பு', user.isAdmin ? 'நிர்வாகி' : 'பணியாளர்'),
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            Text(label, style: textStyle(12)),
                            Text(
                              value,
                              textAlign: TextAlign.center,
                              style: textStyle(16, weight: 600),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'கடவுச்சொல்லை மாற்று',
                onPressed: () => Navigator.pushNamed(context, Routes.password),
              ),
              TextButton(
                onPressed: () => confirmLogout(context, auth),
                child: const Text('வெளியேறவும்'),
              ),
            ],
          ),
        ),
      );
}
