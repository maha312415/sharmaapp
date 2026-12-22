import 'package:flutter/services.dart';

const _channel = MethodChannel('vs/pdf');

Future<Uint8List> assetBytes(String path) async {
  final data = await rootBundle.load(path);
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

Future<Uint8List> originalForm() =>
    assetBytes('assets/pdf/Varma_Sharma_Caterers_Event_Form_updated.pdf');

Future<Uint8List> buildPdf(Map<String, Object> document) async =>
    (await _channel.invokeMethod<Uint8List>('build', {
      'document': document,
      'font': await assetBytes('assets/fonts/NotoSansTamil-Regular.ttf'),
      'logo': await assetBytes('assets/images/logo.png'),
    }))!;

Future<int> pageCount(Uint8List pdf) async =>
    (await _channel.invokeMethod<int>('count', {'pdf': pdf}))!;

Future<Uint8List> pageImage(Uint8List pdf, int index) async => (await _channel
    .invokeMethod<Uint8List>('page', {'pdf': pdf, 'index': index}))!;

/// [action] is `print`, `share` or `save`.
Future<void> pdfAction(String action, Uint8List pdf, String name) =>
    _channel.invokeMethod<void>(action, {'pdf': pdf, 'name': name});
