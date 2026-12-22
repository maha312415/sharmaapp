import 'package:flutter/material.dart';

import '../../app/routes/routes.dart';
import '../../features/profile/change_password_screen.dart';
import '../api/auth_service.dart';
import '../widgets/load_view.dart';

/// Asks the server who the user is before showing a protected screen.
/// The server still checks the role on every admin request.
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.auth,
    required this.builder,
    this.adminOnly = false,
  });

  final AuthService auth;
  final Widget Function(AppUser) builder;
  final bool adminOnly;

  @override
  Widget build(BuildContext context) => _Check(
        auth: auth,
        builder: (user) {
          if (user.mustChangePassword) {
            return ChangePasswordScreen(auth: auth, user: user);
          }
          if (adminOnly && !user.isAdmin) {
            return Scaffold(
              appBar: AppBar(),
              body: const EmptyNote('இதற்கு உங்களுக்கு அனுமதி இல்லை.'),
            );
          }
          return builder(user);
        },
      );
}

class _Check extends StatefulWidget {
  const _Check({required this.auth, required this.builder});

  final AuthService auth;
  final Widget Function(AppUser) builder;

  @override
  State<_Check> createState() => _CheckState();
}

class _CheckState extends State<_Check> {
  AppUser? _user;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final user = await widget.auth.restoreSession();
      if (!mounted) return;
      if (user == null) {
        Navigator.pushNamedAndRemoveUntil(context, Routes.login, (_) => false);
      } else {
        setState(() => _user = user);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    if (user != null) return widget.builder(user);
    final error = _error;
    return Scaffold(
      appBar: AppBar(),
      body: error == null
          ? const Center(child: CircularProgressIndicator())
          : ErrorRetry(error: error, onRetry: _load),
    );
  }
}
