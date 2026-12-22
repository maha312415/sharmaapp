import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/auth_service.dart';
import '../../core/widgets/widgets.dart';

/// Sends a reset request to the administrator (users have no e-mail).
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.auth});

  final AuthService auth;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  bool _loading = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    String? error;
    try {
      await widget.auth.forgotPassword(_username.text);
    } on ApiException catch (e) {
      error = e.tamilMessage;
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
      _sent = error == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('கடவுச்சொல் மீட்பு')),
      body: FitScreen(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Logo(fraction: 0.18),
            const SizedBox(height: 16),
            AppCard(
              child: _sent
                  ? Column(
                      children: [
                        const Icon(
                          Icons.check_circle_outline,
                          size: 48,
                          color: AppColors.gold,
                        ),
                        const SizedBox(height: 12),
                        // Same text whether or not the account exists.
                        Text(
                          'இந்தக் கணக்கு இருந்தால், நிர்வாகிக்குத் தகவல் அனுப்பப்பட்டுள்ளது. தற்காலிகக் கடவுச்சொல்லுக்கு நிர்வாகியைத் தொடர்பு கொள்ளவும்.',
                          textAlign: TextAlign.center,
                          style: textStyle(15),
                        ),
                        const SizedBox(height: 16),
                        PrimaryButton(
                          label: 'உள்நுழைவுக்குத் திரும்பு',
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    )
                  : Form(
                      key: _form,
                      child: Column(
                        children: [
                          Text(
                            'உங்கள் பயனர் பெயரை உள்ளிடவும். கடவுச்சொல்லை மாற்ற நிர்வாகிக்குக் கோரிக்கை அனுப்பப்படும்.',
                            textAlign: TextAlign.center,
                            style: textStyle(15),
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _username,
                            enabled: !_loading,
                            autocorrect: false,
                            validator: validateUsername,
                            onFieldSubmitted: (_) => _submit(),
                            decoration: const InputDecoration(
                              labelText: 'பயனர் பெயர்',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                          ),
                          const SizedBox(height: 16),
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
                            label: 'கோரிக்கை அனுப்பு',
                            loadingLabel: 'அனுப்பப்படுகிறது…',
                            loading: _loading,
                            onPressed: _submit,
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
