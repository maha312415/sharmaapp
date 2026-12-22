import 'package:flutter/material.dart';

import '../../core/api/auth_service.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../core/navigation/auth_gate.dart';
import '../../features/common/coming_soon_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/events/event_detail_screen.dart';
import '../../features/events/event_form_screen.dart';
import '../../features/food/food_screen.dart';
import '../../features/history/history_query.dart';
import '../../features/history/history_screen.dart';
import '../../features/pdf/pdf_native.dart';
import '../../features/pdf/pdf_screen.dart';
import '../../features/profile/change_password_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/users/users_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/welcome/welcome_screen.dart';

abstract final class Routes {
  static const splash = '/';
  static const welcome = '/welcome';
  static const login = '/login';
  static const forgot = '/forgot';
  static const home = '/home';
  static const newEvent = '/events/new';
  static const viewEvent = '/events/view';
  static const editEvent = '/events/edit';
  static const history = '/history';
  static const daily = '/history/daily';
  static const weekly = '/history/weekly';
  static const monthly = '/history/monthly';
  static const formPdf = '/form-pdf';
  static const reports = '/reports';
  static const food = '/food';
  static const users = '/users';
  static const profile = '/profile';
  static const password = '/password';

  /// Screens that arrive in later parts.
  static const pending = {
    history: 'நிகழ்வு வரலாறு',
    daily: 'தினசரி வரலாறு',
    weekly: 'வாராந்திர வரலாறு',
    monthly: 'மாதாந்திர வரலாறு',
    formPdf: 'நிகழ்வு படிவம் PDF',
    reports: 'PDF அறிக்கைகள்',
  };
}

Route<void> onGenerateRoute(RouteSettings settings, AuthService auth) {
  // Every signed-in screen is built only after the server confirms the user.
  Widget guard(Widget Function(AppUser) builder, {bool adminOnly = false}) =>
      AuthGate(auth: auth, adminOnly: adminOnly, builder: builder);
  final name = settings.name;
  final pending = Routes.pending[name];

  return MaterialPageRoute<void>(
    settings: settings,
    builder: (_) => switch (name) {
      Routes.welcome => const WelcomeScreen(),
      Routes.login => LoginScreen(auth: auth),
      Routes.forgot => ForgotPasswordScreen(auth: auth),
      Routes.home => guard((u) => DashboardScreen(auth: auth, user: u)),
      Routes.profile => guard((u) => ProfileScreen(auth: auth, user: u)),
      Routes.password => guard(
          (u) => ChangePasswordScreen(auth: auth, user: u),
        ),
      Routes.newEvent => guard((_) => EventFormScreen(auth: auth)),
      Routes.editEvent => guard(
          (_) =>
              EventFormScreen(auth: auth, eventId: settings.arguments! as int),
        ),
      Routes.viewEvent => guard(
          (u) => EventDetailScreen(
            auth: auth,
            user: u,
            eventId: settings.arguments! as int,
          ),
        ),
      Routes.history || Routes.daily => guard((_) => HistoryScreen(auth: auth)),
      Routes.weekly => guard(
          (_) => HistoryScreen(auth: auth, initial: Period.weekly),
        ),
      Routes.monthly => guard(
          (_) => HistoryScreen(auth: auth, initial: Period.monthly),
        ),
      Routes.formPdf => guard(
          (_) => const PdfScreen(
            name: 'Varma_Sharma_Caterers_Event_Form_updated.pdf',
            load: originalForm,
          ),
        ),
      Routes.reports => guard((_) => HistoryScreen(auth: auth)),
      Routes.food => guard((u) => FoodScreen(auth: auth, user: u)),
      Routes.users => guard((_) => UsersScreen(auth: auth), adminOnly: true),
      _ when pending != null => guard((_) => ComingSoonScreen(title: pending)),
      _ => SplashScreen(auth: auth),
    },
  );
}
