// Runs the platform: every theater, for every phone.
//   dart run bin/server.dart [port] [data-file]
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:interval/core/models.dart';
import 'package:interval/core/hub.dart';

Future<void> main(List<String> args) async {
  final port = args.isEmpty ? 8080 : int.parse(args[0]);
  final file = File(args.length > 1 ? args[1] : 'interval.json');

  final isNew = !file.existsSync();
  final hub = isNew ? Hub() : Hub.from(jsonDecode(file.readAsStringSync()) as Json);
  if (isNew) stdout.writeln('New platform. Owner PIN: ${hub.ownerPin}');

  // Written to a side file first, so a power cut can't leave half a file.
  void save() {
    final tmp = File('${file.path}.tmp')
      ..writeAsStringSync(jsonEncode(hub.toJson()), flush: true);
    tmp.renameSync(file.path);
  }

  hub.onChange = save;
  save();

  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  stdout.writeln('Serving ${hub.theaters.length} theaters. Connect phones to:');
  for (final n in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    for (final a in n.addresses) {
      stdout.writeln('  http://${a.address}:$port');
    }
  }
  server.listen((r) => unawaited(_handle(r, hub)));
}

Future<void> _handle(HttpRequest r, Hub hub) async {
  final res = r.response;
  try {
    final path = r.uri.pathSegments;
    if (path.length == 2 && path[0] == 's') {
      res.headers.contentType = ContentType.html;
      res.write(
        '<meta name=viewport content="width=device-width">'
        '<p style="font:20px sans-serif;margin:32px">Open the Interval app and '
        'scan this code there to order to your seat.</p>',
      );
    } else if (r.method == 'POST' && path.length == 2 && path[0] == 'api') {
      final bytes = <int>[];
      await for (final chunk in r.timeout(const Duration(seconds: 10))) {
        bytes.addAll(chunk);
        if (bytes.length > 64 * 1024) throw ApiError('That request is too large.');
      }
      final body = bytes.isEmpty ? <String, dynamic>{} : jsonDecode(utf8.decode(bytes)) as Json;
      final out = hub.call(
        path[1],
        body,
        theater: r.headers.value('x-theater'),
        session: r.headers.value('x-session'),
      );
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode(out));
    } else {
      res.statusCode = 404;
    }
  } on ApiError catch (e) {
    res.statusCode = e.signedOut ? 401 : 400;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode({'error': e.message}));
  } on FormatException {
    res.statusCode = 400;
  } on TypeError {
    res.statusCode = 400;
  } catch (e) {
    stderr.writeln('${r.uri.path}: $e');
    res.statusCode = 500;
  }
  try {
    await res.close();
  } catch (_) {} // The phone went away.
}
