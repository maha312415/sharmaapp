import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/api/api_exception.dart';
import '../core/api/auth_service.dart';
import 'routes/routes.dart';
import 'theme/app_theme.dart';

class App extends StatefulWidget {
  const App({super.key, required this.auth, this.initialRoute = Routes.splash});

  final AuthService auth;
  final String initialRoute;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    widget.auth.onSessionExpired = () {
      _messenger.currentState?.showSnackBar(
        SnackBar(
          content: Text(const ApiException('UNAUTHENTICATED').tamilMessage),
        ),
      );
      _navigator.currentState?.pushNamedAndRemoveUntil(
        Routes.login,
        (_) => false,
      );
    };
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'வர்மா & ஷர்மா',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        navigatorKey: _navigator,
        scaffoldMessengerKey: _messenger,
        locale: const Locale('ta'),
        supportedLocales: const [Locale('ta')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        initialRoute: widget.initialRoute,
        // Build only the requested screen, not '/' underneath it.
        onGenerateInitialRoutes: (name) => [
          onGenerateRoute(RouteSettings(name: name), widget.auth),
        ],
        onGenerateRoute: (s) => onGenerateRoute(s, widget.auth),
      );
}
