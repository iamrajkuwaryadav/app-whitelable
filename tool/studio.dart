// White-label Studio: a local web form to create/edit a client and build it.
//
//   dart run tool/studio.dart                       → http://localhost:8787 (this PC only)
//   dart run tool/studio.dart --lan --password X     → phones/laptops on the same Wi-Fi
//   dart run tool/studio.dart --password X           → put behind a tunnel (cloudflared) to share online
//
// With --password everybody must log in. Finished builds get a share link /
// QR code (/d/<token>, valid 24 h) that installs on a phone without logging in.
// --lan refuses to start without a password.
//
// Fill in app name, package, colours, upload a logo, press Build, download
// the APK/AAB. It only writes clients/<id>/ and then runs
// tool/whitelabel.dart, so the CLI and the Studio always behave the same.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

var port = 8787;
String? _password;
final _sessions = <String>{};
final _shares = <String, ({String clientId, String file, DateTime expires})>{};
final _rand = Random.secure();

String _token([int bytes = 24]) =>
    base64Url.encode(List.generate(bytes, (_) => _rand.nextInt(256))).replaceAll('=', '');
final _id = RegExp(r'^[a-z][a-z0-9_]{1,40}$');

/// One build in the queue. Builds run one at a time because Gradle and the
/// generated files (android/client.properties, icons, assets) are shared.
class _Job {
  _Job(this.id, this.clientId, this.kind, this.engine, this.track);
  final int id;
  final String clientId;
  final String kind; // apk | aab
  final String engine; // script | fastlane
  final String? track; // Play track when uploading (fastlane deploy), else null
  String status = 'queued'; // queued | running | done | failed | cancelled
  String? artifact;
  DateTime? started, finished;
  final lines = <String>[];

  Map<String, dynamic> toJson() => {
        'id': id,
        'clientId': clientId,
        'kind': kind,
        'engine': engine,
        'track': track,
        'status': status,
        'artifact': artifact,
        'lines': lines.length,
        'started': started?.toIso8601String(),
        'finished': finished?.toIso8601String(),
      };
}

final _jobs = <_Job>[];
var _nextJobId = 1;
var _working = false;
var _hasFastlane = false;

Future<bool> _detectFastlane() async {
  try {
    final r = await Process.run('fastlane', ['--version'], runInShell: true);
    return r.exitCode == 0;
  } catch (_) {
    return false;
  }
}

Future<void> main(List<String> args) async {
  String? opt(String name) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final lan = args.contains('--lan');
  port = int.tryParse(opt('port') ?? '') ?? port;
  _password = opt('password') ?? Platform.environment['STUDIO_PASSWORD'];
  if (_password != null && _password!.length < 6) {
    stderr.writeln('Password must be at least 6 characters');
    exit(64);
  }
  if (lan && _password == null) {
    stderr.writeln('--lan needs --password <secret> (or STUDIO_PASSWORD) so others on the network cannot build or upload.');
    exit(64);
  }
  final server = await HttpServer.bind(
      lan ? InternetAddress.anyIPv4 : InternetAddress.loopbackIPv4, port);
  if (lan) {
    for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in ni.addresses) {
        if (!a.isLoopback) stdout.writeln('On your Wi-Fi: http://${a.address}:$port  (${ni.name})');
      }
    }
  }
  stdout.writeln(_password == null ? 'No password (this PC only)' : 'Password login: ON');
  _hasFastlane = await _detectFastlane();
  stdout.writeln('Build engine: ${_hasFastlane ? 'fastlane + script' : 'script (fastlane not installed)'}');
  stdout.writeln('White-label Studio → http://localhost:$port   (Ctrl+C to stop)');
  await for (final req in server) {
    unawaited(_handle(req).catchError((Object e) => _send(req, 500, {'error': '$e'})));
  }
}

bool _loggedIn(HttpRequest req) =>
    _password == null ||
    req.cookies.any((c) => c.name == 'wl_session' && _sessions.contains(c.value));

bool _sameText(String a, String b) {
  // Constant-time compare so the password can't be guessed by timing.
  final x = utf8.encode(a), y = utf8.encode(b);
  var diff = x.length ^ y.length;
  for (var i = 0; i < min(x.length, y.length); i++) {
    diff |= x[i] ^ y[i];
  }
  return diff == 0;
}

Future<void> _handle(HttpRequest req) async {
  final seg = req.uri.pathSegments;
  final m = req.method;

  // Public: shared download link  /d/<token>  (for installing on a phone).
  if (m == 'GET' && seg.length == 2 && seg.first == 'd') {
    _shares.removeWhere((_, v) => v.expires.isBefore(DateTime.now()));
    final share = _shares[seg[1]];
    if (share == null) return _send(req, 404, {'error': 'Link expired. Create a new one in the Studio.'});
    return _serveFile(req, File('build_wl/${share.clientId}/${share.file}'), share.file);
  }

  // Public: login.
  if (seg.length == 1 && seg.first == 'login') {
    if (m == 'POST') {
      final form = Uri.splitQueryString(await utf8.decoder.bind(req).join());
      if (_password != null && _sameText(form['password'] ?? '', _password!)) {
        final t = _token();
        _sessions.add(t);
        req.response
          ..statusCode = 303
          ..headers.set('Location', '/')
          ..headers.set('Set-Cookie', 'wl_session=$t; Path=/; HttpOnly; SameSite=Lax; Max-Age=604800');
        return req.response.close();
      }
      await Future<void>.delayed(const Duration(milliseconds: 800)); // slow down guessing
      return _loginPage(req, error: true);
    }
    return _loginPage(req);
  }

  if (!_loggedIn(req)) {
    if (seg.isEmpty) {
      req.response
        ..statusCode = 303
        ..headers.set('Location', '/login');
      return req.response.close();
    }
    return _send(req, 401, {'error': 'Please log in again'});
  }

  if (m == 'GET' && seg.isEmpty) {
    req.response.headers.contentType = ContentType.html;
    req.response.write(File('tool/studio.html').readAsStringSync());
    return req.response.close();
  }
  if (seg.isEmpty || !const ['api', 'download', 'logout'].contains(seg.first)) {
    return _send(req, 404, {'error': 'not found'});
  }

  // GET /api/clients
  if (m == 'GET' && _is(seg, ['api', 'clients'])) {
    final list = <Map<String, dynamic>>[];
    for (final d in Directory('clients').listSync().whereType<Directory>()) {
      final id = d.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (id.startsWith('_')) continue;
      try {
        final c = _readJson('clients/$id/config.json');
        list.add({'id': id, 'appName': c['appName'], 'primary': c['theme']?['primary']});
      } catch (_) {
        list.add({'id': id, 'appName': '(invalid config)', 'primary': '#888888'});
      }
    }
    list.sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
    return _send(req, 200, list);
  }

  // GET /api/template
  if (m == 'GET' && _is(seg, ['api', 'template'])) {
    return _send(req, 200, {'config': _readJson('clients/_template/config.json')});
  }

  // GET /api/clients/<id>  → config + images as data URLs
  if (m == 'GET' && seg.length == 3 && seg[1] == 'clients') {
    final id = _checkId(seg[2]);
    final dir = 'clients/$id';
    if (!File('$dir/config.json').existsSync()) return _send(req, 404, {'error': 'no client $id'});
    String? img(String name) {
      // Client's own image, else the one whitelabel.dart generated.
      var f = File('$dir/$name');
      if (!f.existsSync()) f = File('.whitelabel/$id/$name');
      return f.existsSync() ? 'data:image/png;base64,${base64Encode(f.readAsBytesSync())}' : null;
    }

    return _send(req, 200, {
      'config': _readJson('$dir/config.json'),
      'logo': img('logo.png'),
      'hasSigning': File('$dir/signing/keystore.jks').existsSync(),
      'builds': _builds(id),
    });
  }

  // PUT /api/clients/<id>  {config, logo?, icon?, iconForeground?}
  if (m == 'PUT' && seg.length == 3 && seg[1] == 'clients') {
    final id = _checkId(seg[2]);
    final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
    final cfg = body['config'] as Map<String, dynamic>..['clientId'] = id;
    final dir = Directory('clients/$id')..createSync(recursive: true);
    final cfgFile = File('${dir.path}/config.json');
    final previous = cfgFile.existsSync() ? cfgFile.readAsStringSync() : null;

    cfgFile.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(cfg)}\n');
    final check = await Process.run('dart', ['run', 'tool/whitelabel.dart', 'validate', id],
        runInShell: true, stdoutEncoding: utf8, stderrEncoding: utf8);
    if (check.exitCode != 0) {
      // Roll back so a bad form never leaves a broken client on disk.
      if (previous != null) {
        cfgFile.writeAsStringSync(previous);
      } else {
        dir.deleteSync(recursive: true);
      }
      final msg = '${check.stdout}${check.stderr}'.replaceAll('✗', '').trim();
      return _send(req, 400, {'error': msg});
    }
    for (final (key, file) in [
      ('logo', 'logo.png'),
      ('icon', 'icon.png'),
      ('iconForeground', 'icon_foreground.png'),
    ]) {
      final data = body[key] as String?;
      if (data != null && data.startsWith('data:image/png;base64,')) {
        File('${dir.path}/$file').writeAsBytesSync(base64Decode(data.split(',').last));
      }
    }
    return _send(req, 200, {'ok': true, 'id': id});
  }

  // POST /api/build  {clients:[id..], kind:apk|aab, engine:script|fastlane, track?}
  if (m == 'POST' && _is(seg, ['api', 'build'])) {
    final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
    final ids = (body['clients'] as List? ?? const []).cast<String>().map(_checkId).toList();
    if (ids.isEmpty) return _send(req, 400, {'error': 'Select at least one app'});
    final missing = ids.where((id) => !File('clients/$id/config.json').existsSync());
    if (missing.isNotEmpty) return _send(req, 400, {'error': 'Unknown: ${missing.join(', ')}'});
    final kind = body['kind'] == 'aab' ? 'aab' : 'apk';
    final engine = body['engine'] == 'fastlane' ? 'fastlane' : 'script';
    final track = (body['track'] as String?)?.trim();
    if (engine == 'fastlane' && !_hasFastlane) {
      return _send(req, 400, {'error': 'fastlane is not installed on this computer'});
    }
    if (track != null && track.isNotEmpty) {
      if (engine != 'fastlane' || kind != 'aab') {
        return _send(req, 400, {'error': 'Play upload needs engine=fastlane and kind=aab'});
      }
      if (!const ['internal', 'alpha', 'beta', 'production'].contains(track)) {
        return _send(req, 400, {'error': 'Unknown track $track'});
      }
    }
    final added = [
      for (final id in ids)
        _Job(_nextJobId++, id, kind, engine, (track?.isEmpty ?? true) ? null : track)
    ];
    _jobs.addAll(added);
    unawaited(_pump());
    return _send(req, 200, {'queued': added.map((j) => j.toJson()).toList()});
  }

  // GET /api/queue?job=N&from=M → all jobs + log lines of job N from M
  if (m == 'GET' && _is(seg, ['api', 'queue'])) {
    final q = req.uri.queryParameters;
    final jobId = int.tryParse(q['job'] ?? '');
    final from = int.tryParse(q['from'] ?? '0') ?? 0;
    final job = _jobs.where((j) => j.id == jobId).firstOrNull;
    return _send(req, 200, {
      'engines': {'script': true, 'fastlane': _hasFastlane},
      'jobs': _jobs.map((j) => j.toJson()).toList(),
      'log': job == null || from >= job.lines.length ? <String>[] : job.lines.sublist(from),
    });
  }

  // POST /api/queue/clear → drop finished jobs;  DELETE /api/queue/<id> → cancel a queued job
  if (m == 'POST' && _is(seg, ['api', 'queue', 'clear'])) {
    _jobs.removeWhere((j) => j.status != 'queued' && j.status != 'running');
    return _send(req, 200, {'ok': true});
  }
  if (m == 'DELETE' && seg.length == 3 && seg[1] == 'queue') {
    final job = _jobs.where((j) => j.id == int.tryParse(seg[2])).firstOrNull;
    if (job == null || job.status != 'queued') {
      return _send(req, 400, {'error': 'Only waiting builds can be cancelled'});
    }
    job.status = 'cancelled';
    return _send(req, 200, {'ok': true});
  }

  // POST /api/engines/refresh → re-check whether fastlane is installed
  if (m == 'POST' && _is(seg, ['api', 'engines', 'refresh'])) {
    _hasFastlane = await _detectFastlane();
    return _send(req, 200, {'script': true, 'fastlane': _hasFastlane});
  }

  // GET /download/<id>/<file>
  if (m == 'GET' && seg.first == 'download' && seg.length == 3) {
    final id = _checkId(seg[1]);
    final name = seg[2];
    if (name.contains('/') || name.contains('\\') || name.contains('..')) {
      return _send(req, 400, {'error': 'bad file'});
    }
    return _serveFile(req, File('build_wl/$id/$name'), name);
  }

  // POST /api/share {clientId, file} → {path, expires}: a no-login link for phones.
  if (m == 'POST' && _is(seg, ['api', 'share'])) {
    final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
    final id = _checkId(body['clientId'] as String);
    final file = body['file'] as String;
    if (file.contains('/') || file.contains('\\') || file.contains('..') ||
        !File('build_wl/$id/$file').existsSync()) {
      return _send(req, 404, {'error': 'Build not found'});
    }
    final t = _token(18);
    final expires = DateTime.now().add(const Duration(hours: 24));
    _shares[t] = (clientId: id, file: file, expires: expires);
    return _send(req, 200, {'path': '/d/$t', 'expires': expires.toIso8601String()});
  }

  // POST /logout
  if (m == 'POST' && _is(seg, ['logout'])) {
    for (final c in req.cookies.where((c) => c.name == 'wl_session')) {
      _sessions.remove(c.value);
    }
    req.response
      ..statusCode = 303
      ..headers.set('Location', '/login')
      ..headers.set('Set-Cookie', 'wl_session=; Path=/; Max-Age=0');
    return req.response.close();
  }

  return _send(req, 404, {'error': 'not found'});
}

/// Runs queued jobs one after another.
Future<void> _pump() async {
  if (_working) return;
  _working = true;
  try {
    while (true) {
      final job = _jobs.where((j) => j.status == 'queued').firstOrNull;
      if (job == null) break;
      await _run(job);
    }
  } finally {
    _working = false;
  }
}

Future<void> _run(_Job job) async {
  job
    ..status = 'running'
    ..started = DateTime.now();
  final (String exe, List<String> args, String cwd) = switch (job.engine) {
    'fastlane' when job.track != null => (
        'fastlane',
        ['android', 'deploy', 'client:${job.clientId}', 'track:${job.track}'],
        'android'
      ),
    'fastlane' => (
        'fastlane',
        ['android', 'build', 'client:${job.clientId}', 'type:${job.kind}'],
        'android'
      ),
    _ => (
        'dart',
        ['run', 'tool/whitelabel.dart', 'build', job.clientId, if (job.kind == 'apk') '--apk'],
        '.'
      ),
  };
  job.lines.add('\$ ${cwd == '.' ? '' : 'cd $cwd && '}$exe ${args.join(' ')}');
  int code;
  try {
    final p = await Process.start(exe, args, runInShell: true, workingDirectory: cwd);
    final done = <Future<void>>[];
    for (final s in [p.stdout, p.stderr]) {
      done.add(s
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .forEach(job.lines.add));
    }
    code = await p.exitCode;
    await Future.wait(done);
  } catch (e) {
    job.lines.add('Could not start $exe: $e');
    code = -1;
  }
  final cfg = _readJson('clients/${job.clientId}/config.json')['android'] as Map;
  final file = '${job.clientId}-${cfg['versionName']}+${cfg['versionCode']}.${job.kind}';
  if (code == 0 && File('build_wl/${job.clientId}/$file').existsSync()) job.artifact = file;
  job
    ..status = code == 0 ? 'done' : 'failed'
    ..finished = DateTime.now()
    ..lines.add(code == 0
        ? '✓ ${job.track != null ? 'Built and uploaded to ${job.track}' : 'Build finished'}'
        : '✗ Build failed (exit $code)');
}

Future<void> _serveFile(HttpRequest req, File f, String name) async {
  if (!f.existsSync()) return _send(req, 404, {'error': 'not built'});
  req.response.headers
    // This MIME type makes Android offer "Install" right after download.
    ..contentType = name.endsWith('.apk')
        ? ContentType('application', 'vnd.android.package-archive')
        : ContentType.binary
    ..set('Content-Disposition', 'attachment; filename="$name"')
    ..contentLength = f.lengthSync();
  await req.response.addStream(f.openRead());
  return req.response.close();
}

Future<void> _loginPage(HttpRequest req, {bool error = false}) {
  req.response
    ..statusCode = error ? 401 : 200
    ..headers.contentType = ContentType.html
    ..write('''<!DOCTYPE html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>Studio login</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#14161b;font:15px system-ui,sans-serif}
form{background:#fff;padding:28px;border-radius:14px;width:min(340px,90vw)}h1{font-size:18px;margin:0 0 16px}
input{width:100%;box-sizing:border-box;padding:11px;border:1px solid #ddd;border-radius:8px;font:inherit;margin-bottom:12px}
button{width:100%;padding:11px;border:0;border-radius:8px;background:#2f5bea;color:#fff;font:inherit;font-weight:600}
p{color:#dc2626;margin:0 0 12px;font-size:13px}</style></head><body>
<form method="post" action="/login"><h1>White-label Studio</h1>
${error ? '<p>Wrong password</p>' : ''}
<input type="password" name="password" placeholder="Password" autofocus required>
<button>Log in</button></form></body></html>''');
  return req.response.close();
}

List<Map<String, dynamic>> _builds(String id) {
  final d = Directory('build_wl/$id');
  if (!d.existsSync()) return [];
  final files = d.listSync().whereType<File>().toList()
    ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
  return [
    for (final f in files)
      {
        'name': f.uri.pathSegments.last,
        'size': f.lengthSync(),
        'time': f.lastModifiedSync().toIso8601String(),
      }
  ];
}

bool _is(List<String> seg, List<String> want) =>
    seg.length == want.length && List.generate(want.length, (i) => seg[i] == want[i]).every((x) => x);

String _checkId(String id) {
  if (!_id.hasMatch(id)) {
    throw ArgumentError('Client id must be lowercase letters, digits or _ (got "$id")');
  }
  return id;
}

Map<String, dynamic> _readJson(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

Future<void> _send(HttpRequest req, int status, Object body) {
  req.response
    ..statusCode = status
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
  return req.response.close();
}
