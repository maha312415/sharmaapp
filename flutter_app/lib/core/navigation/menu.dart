import 'package:flutter/material.dart';

import '../../app/routes/routes.dart';
import '../api/auth_service.dart';

typedef MenuItem = ({String label, IconData icon, String route, bool admin});

const _items = <MenuItem>[
  (
    label: 'புதிய நிகழ்வு',
    icon: Icons.add_circle_outline,
    route: Routes.newEvent,
    admin: false,
  ),
  (
    label: 'நிகழ்வு வரலாறு',
    icon: Icons.history,
    route: Routes.history,
    admin: false,
  ),
  (
    label: 'தினசரி வரலாறு',
    icon: Icons.today,
    route: Routes.daily,
    admin: false,
  ),
  (
    label: 'வாராந்திர வரலாறு',
    icon: Icons.date_range,
    route: Routes.weekly,
    admin: false,
  ),
  (
    label: 'மாதாந்திர வரலாறு',
    icon: Icons.calendar_month,
    route: Routes.monthly,
    admin: false,
  ),
  (
    label: 'நிகழ்வு படிவம் PDF',
    icon: Icons.description_outlined,
    route: Routes.formPdf,
    admin: false,
  ),
  (
    label: 'PDF அறிக்கைகள்',
    icon: Icons.picture_as_pdf_outlined,
    route: Routes.reports,
    admin: false,
  ),
  (
    label: 'உணவுப் பட்டியல்',
    icon: Icons.restaurant_menu,
    route: Routes.food,
    admin: false,
  ),
  (
    label: 'பயனர் மேலாண்மை',
    icon: Icons.group_outlined,
    route: Routes.users,
    admin: true,
  ),
  (
    label: 'சுயவிவரம்',
    icon: Icons.person_outline,
    route: Routes.profile,
    admin: false,
  ),
];

List<MenuItem> menuFor(AppUser user) => [
      for (final item in _items)
        if (!item.admin || user.isAdmin) item,
    ];

Future<void> confirmLogout(BuildContext context, AuthService auth) async {
  final navigator = Navigator.of(context);
  final yes = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('வெளியேறவும்'),
      content: const Text('உங்கள் கணக்கிலிருந்து வெளியேற விரும்புகிறீர்களா?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('ரத்து'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('ஆம், வெளியேறு'),
        ),
      ],
    ),
  );
  if (yes != true) return;
  await auth.logout();
  navigator.pushNamedAndRemoveUntil(Routes.login, (_) => false);
}
