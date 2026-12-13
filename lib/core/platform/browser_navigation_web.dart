import 'package:web/web.dart' as web;

void replaceBrowserLocation(String url) => web.window.location.replace(url);

void assignBrowserLocation(String url) => web.window.location.assign(url);

String browserUserAgent() => web.window.navigator.userAgent;
