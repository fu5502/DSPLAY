import 'dart:convert';
import 'dart:io';

/// Multiple routes to the same directory tree, with independently controllable outages.
class WebDavOrigin {
  WebDavOrigin._(this.server);
  final HttpServer server;
  final routes = {'backup2'};
  final files = <String, int>{};
  final requests = <String>[];
  bool incomplete = false;
  String url(String route) => 'http://127.0.0.1:${server.port}/$route';

  static Future<WebDavOrigin> start() async {
    final origin = WebDavOrigin._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    origin.server.listen(origin._respond);
    return origin;
  }

  Future<void> _respond(HttpRequest request) async {
    await request.drain<void>();
    final path = request.uri.pathSegments.where((p) => p.isNotEmpty).toList();
    final route = path.first;
    final dir = path.skip(1).join('/');
    requests.add('$route/$dir');
    final res = request.response;
    if (!routes.contains(route)) {
      res.statusCode = HttpStatus.serviceUnavailable;
    } else if ((request.method == 'GET' || request.method == 'HEAD') && files.containsKey(dir)) {
      final size = files[dir]!;
      res.contentLength = size;
      if (request.method == 'GET') res.add(List<int>.generate(size, (i) => i % 256));
    } else if (request.method == 'PROPFIND') {
      res.statusCode = HttpStatus.multiStatus;
      res.headers.contentType = ContentType('application', 'xml', charset: 'utf-8');
      final entries = <String, int?>{};
      for (final entry in files.entries) {
        final parts = entry.key.split('/');
        if (dir.isEmpty && parts.length > 1) {
          entries[parts.first] = null;
        } else if (parts.take(parts.length - 1).join('/') == dir) {
          entries[parts.last] = entry.value;
        }
      }
      final listing = entries.entries.map((e) {
        final href = Uri(pathSegments: ['', route, if (dir.isNotEmpty) dir, e.key, if (e.value == null) '']);
        final prop = e.value == null
            ? '<d:resourcetype><d:collection/></d:resourcetype>'
            : '<d:getcontentlength>${e.value}</d:getcontentlength>';
        return '<d:response><d:href>$href</d:href><d:propstat><d:prop>$prop</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>';
      }).join();
      final body = incomplete
          ? '<d:response><d:href>/$route/Movies/</d:href><d:status>HTTP/1.1 403 Forbidden</d:status></d:response>'
          : listing;
      res.add(utf8.encode('<d:multistatus xmlns:d="DAV:">$body</d:multistatus>'));
    } else {
      res.statusCode = HttpStatus.methodNotAllowed;
    }
    await res.close();
  }
}
