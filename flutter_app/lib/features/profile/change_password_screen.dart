import 'dart:convert';

import 'package:flutter/material.dart';

import '../../app/routes/routes.dart';
import '../../app/theme/app_theme.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/auth_service.dart';
import '../../core/navigation/menu.dart';
import '../../core/widgets/widgets.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({
    super.key,
    required this.auth,
    required this.user,
  });

  final AuthService auth;
  final AppUser user;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// Mirrors the server rules; the server has the final say.
  String? _newRule(String? value) {
    final v = value ?? '';
    if (v.runes.length < 8) return 'குறைந்தது 8 எழுத்துகள் தேவை.';
    if (utf8.encode(v).length > 72) return 'கடவுச்சொல் மிக நீளமானது.';
    if (!RegExp(r'\p{L}', unicode: true).hasMatch(v) ||
        !RegExp(r'\d').hasMatch(v)) {
      return 'ஒரு எழுத்தும் ஓர் எண்ணும் தேவை.';
    }
    if (v.toLowerCase() == widget.user.username.toLowerCase()) {
      return 'பயனர் பெயரைக் கடவுச்சொல்லாகப் பயன்படுத்த முடியாது.';
    }
    if (v == _current.text) return 'வேறு கடவுச்சொல்லைத் தேர்ந்தெடுக்கவும்.';
    return null;
  }

  Future<void> _submit() async {
    if (_loading || !_form.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.auth.changePassword(_current.text, _next.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('கடவுச்சொல் மாற்றப்பட்டது.')),
      );
      Navigator.pushNamedAndRemoveUntil(context, Routes.home, (_) => false);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.fields.contains('current_password')
            ? 'தற்போதைய கடவுச்சொல் தவறானது.'
            : e.tamilMessage;
      });
    }
  }

  Widget _field(
    String key,
    String label,
    TextEditingController controller,
    String? Function(String?) validator,
  ) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          key: Key(key),
          controller: controller,
          enabled: !_loading,
          obscureText: true,
          validator: validator,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: const Icon(Icons.lock_outline),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('கடவுச்சொல் மாற்றம்')),
        body: FitScreen(
          child: AppCard(
            child: Form(
              key: _form,
              child: Column(
                children: [
                  if (widget.user.mustChangePassword)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Text(
                        'தற்காலிகக் கடவுச்சொல்லை மாற்றிய பிறகே தொடர முடியும்.',
                        textAlign: TextAlign.center,
                        style: textStyle(14),
                      ),
                    ),
                  _field(
                    'current',
                    'தற்போதைய கடவுச்சொல்',
                    _current,
                    (v) =>
                        (v ?? '').isEmpty ? 'கடவுச்சொல்லை உள்ளிடவும்.' : null,
                  ),
                  _field('next', 'புதிய கடவுச்சொல்', _next, _newRule),
                  _field(
                    'confirm',
                    'புதிய கடவுச்சொல்லை உறுதிசெய்',
                    _confirm,
                    (v) =>
                        v == _next.text ? null : 'கடவுச்சொற்கள் பொருந்தவில்லை.',
                  ),
                  if (_error != null)
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: textStyle(14, color: AppColors.red),
                    ),
                  const SizedBox(height: 8),
                  PrimaryButton(
                    label: 'சேமி',
                    loadingLabel: 'சேமிக்கப்படுகிறது…',
                    loading: _loading,
                    onPressed: _submit,
                  ),
                  if (widget.user.mustChangePassword)
                    TextButton(
                      onPressed: () => confirmLogout(context, widget.auth),
                      child: const Text('வெளியேறவும்'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
}
