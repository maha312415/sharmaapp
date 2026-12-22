import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/load_view.dart';

class FormSection extends StatelessWidget {
  const FormSection(this.title, this.children, {super.key});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.gold),
        ),
        // Lets ink effects inside paint above the white background.
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: textStyle(17, weight: 800, color: AppColors.red),
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      );
}

/// Two fields in a row, stacked on narrow phones or with large text.
class SideBySide extends StatelessWidget {
  const SideBySide(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) <
        360;
    // Flex keeps the same widget tree in both layouts, so text is not lost.
    return Flex(
      direction: narrow ? Axis.vertical : Axis.horizontal,
      crossAxisAlignment:
          narrow ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, child) in children.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Flexible(
            flex: narrow ? 0 : 1,
            fit: narrow ? FlexFit.loose : FlexFit.tight,
            child: child,
          ),
        ],
      ],
    );
  }
}

/// YYYY-MM-DD as typed, shown as DD-MM-YYYY with the Tamil weekday.
String tamilDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return '';
  const days = [
    'திங்கள்',
    'செவ்வாய்',
    'புதன்',
    'வியாழன்',
    'வெள்ளி',
    'சனி',
    'ஞாயிறு',
  ];
  return '${iso.split('-').reversed.join('-')} (${days[d.weekday - 1]})';
}

Future<bool> ask(BuildContext context, String title, String text) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('இல்லை'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('ஆம்'),
          ),
        ],
      ),
    ) ??
    false;

Future<Map<String, dynamic>?> pickFood(
  BuildContext context,
  List<dynamic> items,
) {
  var query = '';
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setState) {
        final shown = items
            .where((i) => '${i['name']}'.toLowerCase().contains(query))
            .toList();
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'தேடு',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) =>
                      setState(() => query = v.trim().toLowerCase()),
                ),
              ),
              Expanded(
                child: shown.isEmpty
                    ? const EmptyNote(
                        'பட்டியலில் எதுவும் இல்லை. படிவத்தில் நேரடியாகத் தட்டச்சு செய்யலாம்.',
                      )
                    : ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (_, i) => ListTile(
                          title: Text('${shown[i]['name']}'),
                          subtitle: Text('${shown[i]['default_unit'] ?? ''}'),
                          onTap: () => Navigator.pop(
                            sheet,
                            shown[i] as Map<String, dynamic>,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
