import 'package:flutter/material.dart';

import '../../app/routes/routes.dart';
import '../../app/theme/app_theme.dart';
import '../../core/widgets/widgets.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: FitScreen(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Logo(fraction: 0.36),
              const SizedBox(height: 32),
              Text(
                'வரவேற்கிறோம்!',
                textAlign: TextAlign.center,
                style: textStyle(30, weight: 800, color: AppColors.red),
              ),
              const SizedBox(height: 8),
              Text(
                'சுவையான உணவு, சிறப்பான நிகழ்ச்சி',
                textAlign: TextAlign.center,
                style: textStyle(16),
              ),
              const SizedBox(height: 48),
              PrimaryButton(
                label: 'தொடங்குங்கள்',
                onPressed: () => Navigator.pushNamed(context, Routes.login),
              ),
            ],
          ),
        ),
      );
}
