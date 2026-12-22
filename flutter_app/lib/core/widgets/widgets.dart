import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';

/// Fills the screen and scrolls only when the content cannot fit
/// (small phones, large text or an open keyboard).
class FitScreen extends StatelessWidget {
  const FitScreen({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child:
                      Padding(padding: const EdgeInsets.all(24), child: child),
                ),
              ),
            ),
          ),
        ),
      );
}

class Logo extends StatelessWidget {
  const Logo({super.key, this.fraction = 0.28});

  /// Share of the screen height the logo may use.
  final double fraction;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * fraction,
        ),
        child: Image.asset(
          'assets/images/logo.png',
          fit: BoxFit.contain,
          semanticLabel: 'நிறுவனச் சின்னம்',
        ),
      );
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: AppColors.paleGold),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: child,
      );
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loadingLabel,
    this.loading = false,
  });

  final String label;
  final String? loadingLabel;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: loading ? null : onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading) ...[
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Text(
                loading ? loadingLabel ?? label : label,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      );
}

String? validateUsername(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'பயனர் பெயரை உள்ளிடவும்.';
  if (v.length > 50) return 'பயனர் பெயர் 50 எழுத்துகளுக்குள் இருக்க வேண்டும்.';
  return null;
}
