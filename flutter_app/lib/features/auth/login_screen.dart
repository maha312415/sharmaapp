import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/routes/routes.dart';
import '../../app/theme/app_theme.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/auth_service.dart';
import '../../core/widgets/widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth});

  final AuthService auth;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  bool _loading = false;
  String? _error;

  bool get _filled =>
      _username.text.trim().isNotEmpty && _password.text.isNotEmpty;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_loading || !_filled || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await widget.auth.login(_username.text, _password.text);
      if (!mounted) return;
      TextInput.finishAutofillContext();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('வெற்றிகரமாக உள்நுழைந்தீர்கள்.')),
      );
      Navigator.pushNamedAndRemoveUntil(
        context,
        Routes.home,
        (_) => false,
        arguments: user,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.tamilMessage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FitScreen(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Logo(fraction: 0.2),
            const SizedBox(height: 12),
            Text(
              'மீண்டும் வருக!',
              textAlign: TextAlign.center,
              style: textStyle(24, weight: 700),
            ),
            const SizedBox(height: 16),
            AppCard(
              child: AutofillGroup(
                child: Form(
                  key: _form,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  onChanged: () => setState(() => _error = null),
                  child: Column(
                    children: [
                      Text(
                        'உள்நுழைவு',
                        style: textStyle(22, weight: 800, color: AppColors.red),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('username'),
                        controller: _username,
                        enabled: !_loading,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.username],
                        textInputAction: TextInputAction.next,
                        validator: validateUsername,
                        decoration: const InputDecoration(
                          labelText: 'பயனர் பெயர்',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('password'),
                        controller: _password,
                        enabled: !_loading,
                        obscureText: _hidden,
                        autocorrect: false,
                        enableSuggestions: false,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _login(),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'கடவுச்சொல்லை உள்ளிடவும்.'
                            : null,
                        decoration: InputDecoration(
                          labelText: 'கடவுச்சொல்',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _hidden
                                ? 'கடவுச்சொல்லைக் காட்டு'
                                : 'கடவுச்சொல்லை மறை',
                            icon: Icon(
                              _hidden
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setState(() => _hidden = !_hidden),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _loading
                              ? null
                              : () =>
                                  Navigator.pushNamed(context, Routes.forgot),
                          child: const Text('கடவுச்சொல் மறந்துவிட்டதா?'),
                        ),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: textStyle(14, color: AppColors.red),
                          ),
                        ),
                      PrimaryButton(
                        label: 'உள்நுழை',
                        loadingLabel: 'உள்நுழைகிறது…',
                        loading: _loading,
                        onPressed: _filled ? _login : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
