import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<bool> downloadCsvFile(String filename, String csvContent) async {
  final parts = <JSAny>[csvContent.toJS].toJS;
  final options = web.BlobPropertyBag(type: 'text/csv;charset=utf-8');
  final blob = web.Blob(parts, options);
  final url = web.URL.createObjectURL(blob);

  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = url;
  anchor.download = filename;
  anchor.style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
  return true;
}
