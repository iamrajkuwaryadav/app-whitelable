// White-label build tool: one codebase, one config folder per client.
//
//   dart run tool/whitelabel.dart list
//   dart run tool/whitelabel.dart new <id> --name "App Name" --package com.x.app [--primary "#D4AF37"]
//   dart run tool/whitelabel.dart validate [<id>]          (no id = all clients)
//   dart run tool/whitelabel.dart apply <id>               (switch the workspace to a client)
//   dart run tool/whitelabel.dart build <id> [--apk] [--arm64]  (apply + release build;
//                                       --arm64: APK for 64-bit phones only, ~1/3 the size)
//   dart run tool/whitelabel.dart build-all [--apk]        (every client, keeps going on failure)
//
// Per client (clients/<id>/):
//   config.json                 required - name, package, theme, products, features, aws
//   icon.png                    optional - 1024x1024 launcher icon (full bleed)
//   icon_foreground.png         optional - 1024x1024 transparent adaptive-icon foreground
//   logo.png                    optional - in-app + splash logo (square)
//   signing/keystore.jks        optional - Play upload key (git-ignored)
//   signing/key.properties      optional - storePassword / keyAlias / keyPassword
// Missing images are generated from the theme colours so a new client can
// be built from config.json alone.

import 'dart:convert';
import 'dart:io';

import 'package:image/image.dart' as img;

const clientsDir = 'clients';
const workDir = '.whitelabel';
const outDir = 'build_wl';
const assetDir = 'assets/client';

Future<void> main(List<String> args) async {
  if (args.isEmpty) return _usage();
  final cmd = args.first;
  final rest = args.skip(1).toList();
  try {
    switch (cmd) {
      case 'list':
        _list();
      case 'new':
        _new(rest);
      case 'validate':
        _validateCmd(rest);
      case 'apply':
        await _apply(_requireId(rest));
      case 'build':
        await _build(_requireId(rest), apk: rest.contains('--apk'), arm64: rest.contains('--arm64'));
      case 'build-all':
        await _buildAll(apk: rest.contains('--apk'), arm64: rest.contains('--arm64'));
      default:
        _usage();
    }
  } on _WlError catch (e) {
    stderr.writeln('\n✗ ${e.message}');
    exitCode = 1;
  }
}

void _usage() => stdout.writeln('''
White-label tool
  list                                  list clients
  new <id> --name "Name" --package com.x.app [--primary "#hex"]
  validate [<id>]                       check one / all configs
  apply <id>                            switch workspace to client
  build <id> [--apk] [--arm64]          apply + flutter build (aab by default)
  build-all [--apk]                     build every client''');

class _WlError implements Exception {
  _WlError(this.message);
  final String message;
}

String _requireId(List<String> rest) {
  final ids = rest.where((a) => !a.startsWith('--')).toList();
  if (ids.isEmpty) throw _WlError('Client id required');
  return ids.first;
}

List<String> _clientIds() => Directory(clientsDir)
    .listSync()
    .whereType<Directory>()
    .map((d) => d.uri.pathSegments.where((s) => s.isNotEmpty).last)
    .where((id) => !id.startsWith('_'))
    .toList()
  ..sort();

Map<String, dynamic> _readConfig(String id) {
  final f = File('$clientsDir/$id/config.json');
  if (!f.existsSync()) throw _WlError('No such client: ${f.path}');
  try {
    return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  } on FormatException catch (e) {
    throw _WlError('$id/config.json is not valid JSON: ${e.message}');
  }
}

// ---------------------------------------------------------------- list / new

void _list() {
  final ids = _clientIds();
  stdout.writeln('${ids.length} clients:');
  for (final id in ids) {
    final c = _readConfig(id);
    stdout.writeln('  ${id.padRight(16)} ${c['android']?['applicationId']}'
        '  v${c['android']?['versionName']} (${c['android']?['versionCode']})  ${c['appName']}');
  }
}

void _new(List<String> rest) {
  final id = _requireId(rest);
  String? opt(String name) {
    final i = rest.indexOf('--$name');
    return i >= 0 && i + 1 < rest.length ? rest[i + 1] : null;
  }

  if (!RegExp(r'^[a-z][a-z0-9_]{1,40}$').hasMatch(id)) {
    throw _WlError('Client id must be lowercase letters/digits/_ (got "$id")');
  }
  final dir = Directory('$clientsDir/$id');
  if (dir.existsSync()) throw _WlError('Client "$id" already exists');

  final name = opt('name') ?? id;
  final pkg = opt('package') ?? 'com.$id.app';
  var text = File('$clientsDir/_template/config.json').readAsStringSync();
  text = text
      .replaceAll('com.CLIENT_ID.app', pkg)
      .replaceAll('CLIENT APP NAME', name)
      .replaceAll('"ShortName"', jsonEncode(name.split(' ').first))
      .replaceAll('CLIENT_ID', id);
  final cfg = jsonDecode(text) as Map<String, dynamic>;
  final primary = opt('primary');
  if (primary != null) (cfg['theme'] as Map)['primary'] = primary;

  dir.createSync(recursive: true);
  File('${dir.path}/config.json')
      .writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(cfg)}\n');
  _validate(id);
  stdout.writeln('✓ Created ${dir.path}/config.json\n'
      '  Next: drop icon.png / logo.png in ${dir.path} (optional), then\n'
      '        dart run tool/whitelabel.dart build $id');
}

// ---------------------------------------------------------------- validate

final _hex = RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');
final _pkg = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+$');

void _validateCmd(List<String> rest) {
  final ids = rest.isEmpty ? _clientIds() : [_requireId(rest)];
  final errors = <String>[];
  for (final id in ids) {
    try {
      _validate(id);
    } on _WlError catch (e) {
      errors.add(e.message);
    }
  }
  // Package names must be unique across all clients (Play Store identity).
  final seen = <String, String>{};
  for (final id in _clientIds()) {
    final pkg = _readConfig(id)['android']?['applicationId'] as String?;
    if (pkg == null) continue;
    if (seen.containsKey(pkg)) errors.add('applicationId $pkg used by both ${seen[pkg]} and $id');
    seen[pkg] = id;
  }
  if (errors.isNotEmpty) throw _WlError('Validation failed:\n  ${errors.join('\n  ')}');
  stdout.writeln('✓ ${ids.length} client config(s) valid');
}

void _validate(String id) {
  final c = _readConfig(id);
  final e = <String>[];
  void req(String path, bool Function(Object? v) ok, String hint) {
    Object? v = c;
    for (final k in path.split('.')) {
      v = v is Map ? v[k] : null;
    }
    if (!ok(v)) e.add('$id: $path $hint (got ${jsonEncode(v)})');
  }

  bool str(Object? v) => v is String && v.trim().isNotEmpty;
  req('clientId', (v) => v == id, 'must equal folder name "$id"');
  req('appName', (v) => str(v) && (v as String).length <= 30, 'required, max 30 chars (Play limit)');
  req('android.applicationId', (v) => v is String && _pkg.hasMatch(v), 'must be a valid package');
  req('android.versionName', str, 'required');
  req('android.versionCode', (v) => v is int && v > 0, 'must be a positive int');
  for (final k in ['primary', 'onPrimary', 'background', 'surface', 'text', 'buy', 'sell']) {
    req('theme.$k', (v) => v is String && _hex.hasMatch(v), 'must be #RRGGBB');
  }
  req('theme.brightness', (v) => v == 'dark' || v == 'light', 'must be dark|light');
  req('market.products', (v) => v is List && v.isNotEmpty, 'needs at least one product');
  req('aws.region', str, 'required');
  req('aws.apiBaseUrl', (v) => v is String && v.startsWith('https://'), 'must be https');
  if (e.isNotEmpty) throw _WlError(e.join('\n  '));
}

// ---------------------------------------------------------------- apply

Future<void> _apply(String id) async {
  _validate(id);
  final c = _readConfig(id);
  final theme = (c['theme'] as Map).cast<String, String>();
  final android = c['android'] as Map<String, dynamic>;
  final src = '$clientsDir/$id';
  final work = Directory('$workDir/$id')..createSync(recursive: true);
  stdout.writeln('▶ Applying client "$id" (${c['appName']})');

  // 1. Images: client-provided or generated from theme colours.
  final bg = theme['splashBackground'] ?? theme['background']!;
  String pick(String name, void Function(String out) generate) {
    final own = File('$src/$name');
    if (own.existsSync()) return own.path;
    final out = '${work.path}/$name';
    generate(out);
    stdout.writeln('  · generated $name (add $src/$name to use your own)');
    return out;
  }

  final icon = pick('icon.png', (o) => _emblem(o, 1024, theme, background: theme['primary']!, scale: 0.62, bars: theme['onPrimary']!));
  final fg = pick('icon_foreground.png', (o) => _emblem(o, 1024, theme, scale: 0.5));
  final logo = pick('logo.png', (o) => _emblem(o, 512, theme, background: theme['primary']!, scale: 0.62, bars: theme['onPrimary']!));
  final splash12 = '${work.path}/splash_android12.png';
  _emblem(splash12, 1152, theme, scale: 0.45, bars: theme['primary']!);

  // 2. Flutter assets read at runtime.
  final assets = Directory(assetDir);
  if (assets.existsSync()) assets.deleteSync(recursive: true);
  assets.createSync(recursive: true);
  File('$src/config.json').copySync('$assetDir/config.json');
  File(logo).copySync('$assetDir/logo.png');

  // 3. Android: package, app name, signing -> android/client.properties.
  final props = <String, String>{
    'clientId': id,
    'applicationId': android['applicationId'] as String,
    'appName': c['appName'] as String,
    'versionName': android['versionName'] as String,
    'versionCode': '${android['versionCode']}',
  };
  final demoKey = File('ci/demo-debug.keystore');
  if (demoKey.existsSync()) {
    props['debugStoreFile'] = demoKey.absolute.path.replaceAll('\\', '/');
  }
  final keyProps = File('$src/signing/key.properties');
  final keystore = File('$src/signing/keystore.jks');
  if (keyProps.existsSync() && keystore.existsSync()) {
    props.addAll(_readProps(keyProps));
    props['storeFile'] = keystore.absolute.path.replaceAll('\\', '/');
    stdout.writeln('  · release signing: ${keystore.path}');
  } else {
    stdout.writeln('  · no $src/signing/ -> debug signing (fine for POC, not for Play upload)');
  }
  File('android/client.properties').writeAsStringSync(
      '# Generated by tool/whitelabel.dart for "$id" - do not edit\n'
      '${props.entries.map((e) => '${e.key}=${_propEscape(e.value)}').join('\n')}\n');

  // 4. iOS: bundle id + display name -> ios/Flutter/Client.xcconfig.
  File('ios/Flutter/Client.xcconfig').writeAsStringSync(
      '// Generated by tool/whitelabel.dart for "$id" - do not edit\n'
      'WL_BUNDLE_ID = ${c['ios']?['bundleId'] ?? android['applicationId']}\n'
      'WL_DISPLAY_NAME = ${c['appName']}\n');

  // 5. Launcher icons + native splash via the standard packages (Android only).
  final iconsYaml = '${work.path}/icons.yaml';
  File(iconsYaml).writeAsStringSync('''
flutter_launcher_icons:
  android: true
  ios: false
  image_path: "${_slash(icon)}"
  adaptive_icon_background: "${theme['primary']}"
  adaptive_icon_foreground: "${_slash(fg)}"
''');
  final splashYaml = '${work.path}/splash.yaml';
  File(splashYaml).writeAsStringSync('''
flutter_native_splash:
  color: "$bg"
  image: "${_slash(logo)}"
  android_12:
    color: "$bg"
    image: "${_slash(splash12)}"
    icon_background_color: "$bg"
  ios: false
  web: false
''');
  await _run('dart', ['run', 'flutter_launcher_icons', '-f', iconsYaml], quiet: true);
  await _run('dart', ['run', 'flutter_native_splash:create', '--path=$splashYaml'], quiet: true);

  File('$workDir/current').writeAsStringSync(id);
  stdout.writeln('✓ Workspace now builds "${c['appName']}" (${android['applicationId']})');
}

Map<String, String> _readProps(File f) => {
      for (final line in f.readAsLinesSync())
        if (line.contains('=') && !line.trimLeft().startsWith('#'))
          line.substring(0, line.indexOf('=')).trim(): line.substring(line.indexOf('=') + 1).trim(),
    };

/// java.util.Properties is ISO-8859-1: escape everything else as \uXXXX
/// so names in Hindi, Arabic, etc. survive.
String _propEscape(String s) => s.runes.map((r) {
      if (r == 0x5C) return r'\\';
      if (r < 0x20 || r > 0x7E) {
        if (r > 0xFFFF) {
          return String.fromCharCode(r)
              .codeUnits
              .map((u) => '\\u${u.toRadixString(16).padLeft(4, '0')}')
              .join();
        }
        return '\\u${r.toRadixString(16).padLeft(4, '0')}';
      }
      return String.fromCharCode(r);
    }).join();

String _slash(String p) => p.replaceAll('\\', '/');

// ---------------------------------------------------------------- build

Future<String> _build(String id, {bool apk = false, bool arm64 = false}) async {
  await _apply(id);
  final c = _readConfig(id);
  final a = c['android'] as Map<String, dynamic>;
  final kind = apk ? 'apk' : 'appbundle';
  await _run('flutter', [
    'build',
    kind,
    '--release',
    // Almost every phone today is 64-bit ARM; dropping the other CPU types
    // makes the APK much smaller and faster to download.
    if (apk && arm64) '--target-platform=android-arm64',
    '--build-name=${a['versionName']}',
    '--build-number=${a['versionCode']}',
  ]);
  final built = apk
      ? File('build/app/outputs/flutter-apk/app-release.apk')
      : File('build/app/outputs/bundle/release/app-release.aab');
  final dest = Directory('$outDir/$id')..createSync(recursive: true);
  final out = '${dest.path}/$id-${a['versionName']}+${a['versionCode']}.${apk ? 'apk' : 'aab'}';
  built.copySync(out);
  stdout.writeln('✓ $out');
  return out;
}

Future<void> _buildAll({bool apk = false, bool arm64 = false}) async {
  _validateCmd(const []);
  final ok = <String, String>{};
  final failed = <String, String>{};
  for (final id in _clientIds()) {
    try {
      ok[id] = await _build(id, apk: apk, arm64: arm64);
    } catch (e) {
      failed[id] = e is _WlError ? e.message : '$e';
      stderr.writeln('✗ $id failed, continuing');
    }
  }
  stdout.writeln('\n==== build-all: ${ok.length} ok, ${failed.length} failed ====');
  ok.forEach((id, p) => stdout.writeln('  ✓ $id  $p'));
  failed.forEach((id, m) => stdout.writeln('  ✗ $id  $m'));
  if (failed.isNotEmpty) exitCode = 1;
}

Future<void> _run(String exe, List<String> args, {bool quiet = false}) async {
  stdout.writeln('  \$ $exe ${args.join(' ')}');
  final p = await Process.start(exe, args, runInShell: true);
  final out = StringBuffer();
  p.stdout.transform(utf8.decoder).listen((s) => quiet ? out.write(s) : stdout.write(s));
  p.stderr.transform(utf8.decoder).listen((s) => quiet ? out.write(s) : stderr.write(s));
  final code = await p.exitCode;
  if (code != 0) {
    if (quiet) stderr.write(out);
    throw _WlError('$exe ${args.first} ${args.length > 1 ? args[1] : ''} failed (exit $code)');
  }
}

// ---------------------------------------------------------------- images

img.ColorRgba8 _c(String hex, [int alpha = 255]) {
  final h = hex.replaceFirst('#', '');
  final v = int.parse(h.substring(h.length - 6), radix: 16);
  return img.ColorRgba8((v >> 16) & 255, (v >> 8) & 255, v & 255, alpha);
}

img.ColorRgba8 _mix(img.ColorRgba8 a, img.ColorRgba8 b, double t) => img.ColorRgba8(
      (a.r + (b.r - a.r) * t).round(),
      (a.g + (b.g - a.g) * t).round(),
      (a.b + (b.b - a.b) * t).round(),
      255,
    );

/// Placeholder brand mark: a pyramid of three bullion bars in the client's
/// colours. Drawn at 2x and downsampled for smooth edges.
void _emblem(String path, int size, Map<String, String> theme,
    {String? background, required double scale, String? bars}) {
  final s = size * 2;
  final canvas = img.Image(width: s, height: s, numChannels: 4);
  img.fill(canvas, color: background == null ? img.ColorRgba8(0, 0, 0, 0) : _c(background));

  final face = _c(bars ?? theme['primary']!);
  final light = _mix(face, img.ColorRgba8(255, 255, 255, 255), 0.35);
  final dark = _mix(face, img.ColorRgba8(0, 0, 0, 255), 0.25);

  final w = s * scale; // overall emblem width
  final barW = w / 2.1, barH = barW * 0.42, gap = barW * 0.08;
  final cx = s / 2, cy = s / 2;
  final top = cy - (barH * 2 + gap) / 2;

  void bar(double x, double y) {
    final inset = barW * 0.16;
    img.fillPolygon(canvas, color: dark, vertices: [
      img.Point(x + inset, y), img.Point(x + barW - inset, y),
      img.Point(x + barW, y + barH), img.Point(x, y + barH),
    ]);
    final b = barW * 0.07;
    img.fillPolygon(canvas, color: face, vertices: [
      img.Point(x + inset + b * 0.6, y + b), img.Point(x + barW - inset - b * 0.6, y + b),
      img.Point(x + barW - b, y + barH - b), img.Point(x + b, y + barH - b),
    ]);
    img.fillPolygon(canvas, color: light, vertices: [
      img.Point(x + inset + b * 0.6, y + b), img.Point(x + barW - inset - b * 0.6, y + b),
      img.Point(x + barW - inset - b * 0.2, y + b * 2.2), img.Point(x + inset + b * 0.2, y + b * 2.2),
    ]);
  }

  bar(cx - barW / 2, top);
  bar(cx - barW - gap / 2, top + barH + gap);
  bar(cx + gap / 2, top + barH + gap);

  final out = img.copyResize(canvas,
      width: size, height: size, interpolation: img.Interpolation.average);
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(img.encodePng(out));
}
