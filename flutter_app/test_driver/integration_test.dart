import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

/// Saves the files returned by the test to build/pdf_samples on the computer.
Future<void> main() => integrationDriver(
      responseDataCallback: (data) async {
        final folder = Directory('build/pdf_samples')
          ..createSync(recursive: true);
        for (final entry in (data ?? const <String, dynamic>{}).entries) {
          File('${folder.path}/${entry.key}')
              .writeAsBytesSync(base64Decode(entry.value as String));
        }
      },
    );
