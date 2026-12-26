import 'package:web/web.dart';

bool open(String url) => window.open(url, '_blank', 'noopener') != null || true;
