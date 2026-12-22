import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/api_exception.dart';
import 'pdf_native.dart';

class PdfScreen extends StatefulWidget {
  const PdfScreen({super.key, required this.name, required this.load});

  final String name;
  final Future<Uint8List> Function() load;

  @override
  State<PdfScreen> createState() => _PdfScreenState();
}

class _PdfScreenState extends State<PdfScreen> {
  Uint8List? _pdf;
  Uint8List? _image;
  String? _error;
  int _page = 0;
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _run(() async {
      _pdf = await widget.load();
      _count = await pageCount(_pdf!);
      _image = await pageImage(_pdf!, 0);
    });
  }

  Future<void> _run(Future<void> Function() work) async {
    String? error;
    try {
      await work();
    } on ApiException catch (e) {
      error = e.tamilMessage;
    } catch (_) {
      error = 'PDF செயல்பாடு தோல்வியடைந்தது.';
    }
    if (!mounted) return;
    setState(() => _error = _image == null ? error : null);
    if (error != null && _image != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  }

  void _go(int page) => _run(() async {
        _image = await pageImage(_pdf!, page);
        _page = page;
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('PDF'),
          actions: [
            for (final (action, icon, label) in const [
              ('save', Icons.download, 'பதிவிறக்கு'),
              ('share', Icons.share, 'பகிர்'),
              ('print', Icons.print, 'அச்சிடு'),
            ])
              IconButton(
                tooltip: label,
                icon: Icon(icon),
                onPressed: _image == null
                    ? null
                    : () => _run(() => pdfAction(action, _pdf!, widget.name)),
              ),
          ],
        ),
        body: Center(
          child: _image != null
              ? InteractiveViewer(
                  key: ValueKey(_page),
                  maxScale: 5,
                  child: Image.memory(_image!, gaplessPlayback: true),
                )
              : _error != null
                  ? Text(_error!)
                  : const CircularProgressIndicator(),
        ),
        bottomNavigationBar: _count < 2
            ? null
            : SafeArea(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: 'முந்தையது',
                      icon: const Icon(Icons.chevron_left),
                      onPressed: _page > 0 ? () => _go(_page - 1) : null,
                    ),
                    Text('பக்கம் ${_page + 1} / $_count'),
                    IconButton(
                      tooltip: 'அடுத்தது',
                      icon: const Icon(Icons.chevron_right),
                      onPressed:
                          _page < _count - 1 ? () => _go(_page + 1) : null,
                    ),
                  ],
                ),
              ),
      );
}

Future<void> openPdf(
  BuildContext context,
  String name,
  Future<Uint8List> Function() load,
) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PdfScreen(name: name, load: load),
      ),
    );
