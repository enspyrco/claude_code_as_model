import 'dart:io';

/// `relay_api_request <dir>`: listens on a free port (printed) and passes
/// each request on to https://api.anthropic.com unchanged, saving its body
/// to `<dir>/<n>-<path>.json` and the response's status and body to
/// `<dir>/<n>-<path>.response`. Point claude at it with ANTHROPIC_BASE_URL.
Future<void> main(List<String> args) async {
  final [out] = args;
  final upstream = HttpClient();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  print('port ${server.port}');
  var n = 0;
  await for (final request in server) {
    final name = '$out/${n++}-${request.uri.path.replaceAll('/', '_')}';
    final body = await request.fold<List<int>>([], (all, b) => all..addAll(b));
    File('$name.json').writeAsBytesSync(body);
    final forwarded = await upstream.openUrl(
      request.method,
      Uri.https(
        'api.anthropic.com',
        request.uri.path,
        request.uri.queryParameters,
      ),
    );
    request.headers.forEach((key, values) {
      // wire-ok: HTTP header names; these are set by the relay itself, and
      // dropping accept-encoding keeps the saved response readable.
      if (!const {'host', 'content-length', 'accept-encoding'}.contains(key)) {
        for (final v in values) {
          forwarded.headers.add(key, v);
        }
      }
    });
    forwarded.contentLength = body.length;
    forwarded.add(body);
    final answer = await forwarded.close();
    request.response.statusCode = answer.statusCode;
    answer.headers.forEach((key, values) {
      // wire-ok: HTTP header names the relay's own response sets; the client
      // has already decompressed the body.
      if (!const {
        'content-length',
        'transfer-encoding',
        'content-encoding',
      }.contains(key)) {
        for (final v in values) {
          request.response.headers.add(key, v);
        }
      }
    });
    final saved = File('$name.response').openWrite()
      ..writeln('status ${answer.statusCode}');
    await for (final chunk in answer) {
      saved.add(chunk);
      request.response.add(chunk);
    }
    await saved.close();
    await request.response.close();
  }
}
