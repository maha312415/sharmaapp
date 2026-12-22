import 'package:flutter/material.dart';

import '../../app/routes/routes.dart';
import '../../app/theme/app_theme.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/auth_service.dart';
import '../../core/widgets/widgets.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.auth});

  final AuthService auth;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    final minimum = Future<void>.delayed(const Duration(seconds: 2));
    AppUser? user;
    String? error;
    try {
      user = await widget.auth.restoreSession();
    } on ApiException catch (e) {
      error = e.tamilMessage;
    } catch (_) {
      error = const ApiException('STORAGE').tamilMessage;
    }
    await minimum;
    if (!mounted) return;
    if (error != null) {
      setState(() => _error = error);
    } else {
      Navigator.pushReplacementNamed(
        context,
        user == null ? Routes.welcome : Routes.home,
        arguments: user,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const line = SizedBox(
      width: 60,
      child: Divider(color: AppColors.lightGold),
    );
    return Scaffold(
      body: FitScreen(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Logo(fraction: 0.32),
            const SizedBox(height: 16),
            Text(
              'வர்மா & ஷர்மா',
              textAlign: TextAlign.center,
              style: textStyle(28, weight: 800, color: AppColors.red),
            ),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                line,
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.diamond, size: 14, color: AppColors.gold),
                ),
                line,
              ],
            ),
            Text(
              'சமையல் மற்றும் நிகழ்ச்சி மேலாண்மை',
              textAlign: TextAlign.center,
              style: textStyle(16, weight: 500),
            ),
            const SizedBox(height: 48),
            if (_error == null) ...[
              const SizedBox(
                width: 200,
                child: LinearProgressIndicator(
                  color: AppColors.red,
                  backgroundColor: AppColors.track,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'உங்களுக்காகத் தயாராகிறது…',
                textAlign: TextAlign.center,
                style: textStyle(13),
              ),
            ] else ...[
              Text(_error!, textAlign: TextAlign.center, style: textStyle(15)),
              const SizedBox(height: 12),
              PrimaryButton(label: 'மீண்டும் முயற்சி', onPressed: _start),
              TextButton(
                onPressed: () =>
                    Navigator.pushReplacementNamed(context, Routes.login),
                child: const Text('உள்நுழைவுப் பக்கம்'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
