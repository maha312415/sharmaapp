import 'package:flutter/material.dart';

import '../../core/widgets/load_view.dart';

class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const EmptyNote('இந்த வசதி அடுத்த பகுதியில் சேர்க்கப்படும்.'),
      );
}
