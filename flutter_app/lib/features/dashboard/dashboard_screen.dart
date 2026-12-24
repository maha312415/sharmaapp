import 'package:flutter/material.dart';

import '../../app/routes/routes.dart';
import '../../app/theme/app_theme.dart';
import '../../core/api/auth_service.dart';
import '../../core/api/dashboard_service.dart';
import '../../core/events/event_form.dart';
import '../../core/events/events_revision.dart';
import '../../core/navigation/app_drawer.dart';
import '../../core/navigation/menu.dart';
import '../../core/widgets/load_view.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.auth, required this.user});

  final AuthService auth;
  final AppUser user;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('முகப்பு')),
        drawer: AppDrawer(auth: auth, user: user),
        // Reloads after an event is saved or cancelled.
        body: ValueListenableBuilder<int>(
          valueListenable: eventsRevision,
          builder: (_, revision, __) => LoadView<DashboardData>(
            key: ValueKey(revision),
            load: () => loadDashboard(auth),
            builder: (context, data) => [
              Text('வணக்கம், ${user.fullName}',
                  style: textStyle(20, weight: 700)),
              Text(
                user.isAdmin ? 'நிர்வாகி' : 'பணியாளர்',
                style: textStyle(13, color: AppColors.red),
              ),
              const SizedBox(height: 12),
              _Grid(
                children: [
                  _stat('மொத்த நிகழ்வுகள்', data.total),
                  _stat('வரவிருப்பவை', data.upcomingTotal),
                  _stat('இன்று', data.today),
                  _stat('இந்த வாரம்', data.week),
                  _stat('இந்த மாதம்', data.month),
                ],
              ),
              ..._section(
                context,
                'வரவிருக்கும் நிகழ்வுகள்',
                data.upcoming,
                'வரவிருக்கும் நிகழ்வுகள் இல்லை.',
              ),
              ..._section(
                context,
                'சமீபத்தில் நடந்த நிகழ்வுகள்',
                data.recent,
                'முந்தைய நிகழ்வுகள் இல்லை.',
              ),
              const SizedBox(height: 20),
              _Grid(
                children: [
                  for (final item in menuFor(user))
                    _tile(
                      item.icon,
                      item.label,
                      () => Navigator.pushNamed(context, item.route),
                    ),
                  _tile(
                    Icons.logout,
                    'வெளியேறவும்',
                    () => confirmLogout(context, auth),
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  static Widget _stat(String label, int value) => _box(
        Column(
          children: [
            Text('$value',
                style: textStyle(26, weight: 800, color: AppColors.red)),
            Text(label, textAlign: TextAlign.center, style: textStyle(13)),
          ],
        ),
      );

  static Widget _tile(IconData icon, String label, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: _box(
          Column(
            children: [
              Icon(icon, size: 30, color: AppColors.gold),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: textStyle(14, weight: 600),
              ),
            ],
          ),
        ),
      );

  static Widget _box(Widget child) => Ink(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.paleGold),
        ),
        child: child,
      );

  static List<Widget> _section(
    BuildContext context,
    String title,
    List<EventSummary> events,
    String empty,
  ) =>
      [
        const SizedBox(height: 20),
        Text(title, style: textStyle(17, weight: 700, color: AppColors.red)),
        if (events.isEmpty) EmptyNote(empty),
        for (final e in events)
          Card(
            color: Colors.white,
            child: ListTile(
              onTap: () => Navigator.pushNamed(context, Routes.viewEvent,
                  arguments: e.id),
              title: Text(e.customer, style: textStyle(15, weight: 700)),
              subtitle: Text(
                '${e.location}\n${e.date.split('-').reversed.join('-')} • ${time12(e.time)} • ${e.code}',
              ),
            ),
          ),
      ];
}

/// Equal-width columns whose height follows the text, so nothing overflows.
class _Grid extends StatelessWidget {
  const _Grid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth >= 600 ? 4 : 2;
          final width = (box.maxWidth - 10 * (columns - 1)) / columns;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final child in children)
                SizedBox(width: width, child: child),
            ],
          );
        },
      );
}
