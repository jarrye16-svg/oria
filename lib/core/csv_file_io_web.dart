import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;

Future<void> downloadCsv(String filename, String contents) async {
  final blob =
      html.Blob([utf8.encode('\ufeff$contents')], 'text/csv;charset=utf-8');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)..download = filename;
  anchor.click();
  html.Url.revokeObjectUrl(url);
}

Future<String?> pickCsv() {
  final completer = Completer<String?>();
  final input = html.FileUploadInputElement()
    ..accept = '.csv,text/csv,text/plain';
  input.onChange.listen((_) async {
    final files = input.files;
    final file = files == null || files.isEmpty ? null : files.first;
    if (file == null) {
      if (!completer.isCompleted) completer.complete(null);
      return;
    }
    final reader = html.FileReader()..readAsText(file, 'utf-8');
    await reader.onLoad.first;
    if (!completer.isCompleted) completer.complete(reader.result as String?);
  });
  input.click();
  return completer.future;
}
