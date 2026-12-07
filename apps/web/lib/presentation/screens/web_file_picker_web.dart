import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'web_picked_file.dart';

Future<WebPickedFile?> pickWebDocumentFile() {
  final completer = Completer<WebPickedFile?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.pdf,.png,.jpg,.jpeg';

  void complete(WebPickedFile? result) {
    if (!completer.isCompleted) {
      completer.complete(result);
    }
    input.remove();
  }

  input.onChange.listen((_) async {
    final files = input.files;
    if (files == null || files.length == 0) {
      complete(null);
      return;
    }
    final file = files.item(0);
    if (file == null) {
      complete(null);
      return;
    }
    try {
      final buffer = await file.arrayBuffer().toDart;
      final bytes = buffer.toDart.asUint8List();
      complete(
        WebPickedFile(
          fileName: file.name,
          bytes: bytes,
          contentType: file.type,
        ),
      );
    } catch (e) {
      if (!completer.isCompleted) {
        completer.completeError(e);
      }
      input.remove();
    }
  });

  input.addEventListener(
    'cancel',
    ((web.Event _) => complete(null)).toJS,
  );

  input.style.display = 'none';
  web.document.body?.append(input);
  input.click();
  return completer.future;
}
