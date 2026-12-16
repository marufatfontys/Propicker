import 'package:web/web.dart' as web;

void openExternalPath(String url) {
  web.window.open(url, '_blank');
}
