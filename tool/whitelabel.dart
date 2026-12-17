// White-label build tool: one codebase, one config folder per client.
//
//   dart run tool/whitelabel.dart list
//   dart run tool/whitelabel.dart new <id> --name "App Name" --package com.x.app [--primary "#D4AF37"]
//   dart run tool/whitelabel.dart validate [<id>]          (no id = all clients)
//   dart run tool/whitelabel.dart apply <id>               (switch the workspace to a client)
//   dart run tool/whitelabel.dart build <id> [--apk] [--arm64]  (apply + release build;
//                                       --arm64: APK for 64-bit phones only, ~1/3 the size)
//   dart run tool/whitelabel.dart build-all [--apk]        (every client, keeps going on failure)
//   dart run tool/whitelabel.dart keygen <id> | --all      (Play upload key -> clients/<id>/signing/)
//   dart run tool/whitelabel.dart play-metadata <id> [--strict]
//                                       (Play listing files for fastlane supply, from
//                                        clients/<id>/play.json -> build_wl/<id>/metadata/android)
//
// Per client (clients/<id>/):
//   config.json                 required - name, package, theme, products, features, aws
//   icon.png                    optional - 1024x1024 launcher icon (full bleed)
//   icon_foreground.png         optional - 1024x1024 transparent adaptive-icon foreground
//   logo.png                    optional - in-app + splash logo (square)
//   signing/keystore.jks        optional - Play upload key (git-ignored)
//   signing/key.properties      optional - storePassword / keyAlias / keyPassword
//   play.json                   optional - Play Store details (the Studio's Play tab)
//   play/feature-graphic.jpg    optional - 1024x500 Play feature graphic
//   play/screenshot-N.jpg       optional - phone screenshots for Play
// Missing images are generated from the theme colours so a new client can
// be built from config.json alone.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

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
      case 'keygen':
        await _keygenCmd(rest);
      case 'play-metadata':
        _playMetadata(_requireId(rest), strict: rest.contains('--strict'));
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
  build-all [--apk]                     build every client
  keygen <id> | --all                   create Play upload key(s), never overwrites
  play-metadata <id> [--strict]         Play listing files for fastlane (from play.json)''');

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

// ---------------------------------------------------------------- keygen

// Creates a Play upload key for a client, the same .jks Android Studio makes
// with Build → Generate Signed Bundle → Create new (both run keytool):
//   clients/<id>/signing/keystore.jks   PKCS12, alias "upload", RSA 2048, ~27 years
//   clients/<id>/signing/key.properties storePassword / keyPassword (random) / keyAlias
// `apply` and `build` pick these up automatically. clients/*/signing/ is git-ignored.
// Never overwrites an existing key: a lost or replaced upload key means asking
// Google for an upload-key reset.
Future<void> _keygenCmd(List<String> rest) async {
  final all = rest.contains('--all');
  final ids = all ? _clientIds() : [_requireId(rest)];
  final keytool = _findKeytool();
  var made = 0;
  for (final id in ids) {
    if (await _keygen(id, keytool)) made++;
  }
  if (made > 0) {
    stdout.writeln('\n⚠ BACK UP every new clients/<id>/signing/ folder now (company password manager or\n'
        '  encrypted drive). It is not in git. Losing it means asking Google for an upload-key reset.');
  }
}

Future<bool> _keygen(String id, String keytool) async {
  final c = _readConfig(id);
  final dir = Directory('$clientsDir/$id/signing');
  final ks = File('${dir.path}/keystore.jks');
  final kp = File('${dir.path}/key.properties');
  if (ks.existsSync()) {
    stdout.writeln('· $id: upload key already exists (${ks.path}), keeping it');
    if (!kp.existsSync()) stdout.writeln('  ⚠ but ${kp.path} is missing: restore it from your backup');
    return false;
  }
  dir.createSync(recursive: true);

  // PKCS12 keystores use one password for the store and the key.
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
  final rnd = Random.secure();
  final pass = List.generate(28, (_) => chars[rnd.nextInt(chars.length)]).join();

  // keytool's -dname is comma-separated: keep names plain.
  String dn(Object? v) => (v ?? '').toString().replaceAll(RegExp(r'[,+=<>#;"\\]'), ' ').trim();
  final play = File('$clientsDir/$id/play.json');
  final org = play.existsSync() ? dn((jsonDecode(play.readAsStringSync()) as Map)['businessName']) : '';
  final dname = 'CN=${dn(c['appName'])}, O=${org.isEmpty ? dn(c['appName']) : org}, C=IN';

  final r = await Process.run(keytool, [
    '-genkeypair', '-noprompt',
    '-keystore', ks.path, '-storetype', 'PKCS12',
    '-alias', 'upload', '-keyalg', 'RSA', '-keysize', '2048', '-validity', '10000',
    '-storepass', pass, '-keypass', pass,
    '-dname', dname,
  ]);
  if (r.exitCode != 0 || !ks.existsSync()) {
    if (ks.existsSync()) ks.deleteSync();
    throw _WlError('$id: keytool failed: ${r.stderr}${r.stdout}');
  }
  kp.writeAsStringSync('# Play upload key for $id (${c['android']?['applicationId']}). Generated by\n'
      '# tool/whitelabel.dart keygen on ${DateTime.now().toUtc().toIso8601String()}. Never commit; back it up.\n'
      'storePassword=$pass\nkeyPassword=$pass\nkeyAlias=upload\n');

  final list = await Process.run(keytool, ['-list', '-v', '-keystore', ks.path, '-storepass', pass, '-alias', 'upload']);
  final sha = RegExp(r'SHA256:\s*([0-9A-F:]+)').firstMatch('${list.stdout}')?.group(1) ?? '?';
  final until = RegExp(r'until:\s*(.+)').firstMatch('${list.stdout}')?.group(1)?.trim() ?? '?';
  stdout.writeln('✓ $id: upload key created\n'
      '    ${ks.path}\n    ${kp.path}\n'
      '    $dname · valid until $until\n'
      '    SHA-256 $sha');
  return true;
}

// keytool ships with every JDK; Android Studio bundles one in jbr/.
String _findKeytool() {
  final exe = Platform.isWindows ? 'keytool.exe' : 'keytool';
  final candidates = <String>[
    if (Platform.environment['JAVA_HOME'] case final h?) '$h/bin/$exe',
    for (final d in (Platform.environment['PATH'] ?? '').split(Platform.isWindows ? ';' : ':')) '$d/$exe',
    if (Platform.isWindows) ...[
      r'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe',
      '${Platform.environment['LOCALAPPDATA']}\\Programs\\Android Studio\\jbr\\bin\\keytool.exe',
    ],
    if (Platform.isMacOS) '/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool',
    if (Platform.isLinux) '/opt/android-studio/jbr/bin/keytool',
  ];
  for (final p in candidates) {
    if (p.isNotEmpty && File(p).existsSync()) return p;
  }
  throw _WlError('keytool not found. Install a JDK (or Android Studio) or set JAVA_HOME.');
}

// ---------------------------------------------------------------- play metadata

// Writes the Play Store listing in fastlane `supply` layout, from
// clients/<id>/play.json (filled in the Studio's Play tab) and config.json:
//
//   build_wl/<id>/metadata/android/
//     default_language.txt  contact_email.txt  contact_phone.txt  contact_website.txt
//     <lang>/title.txt  short_description.txt  full_description.txt
//     <lang>/changelogs/<versionCode>.txt
//     <lang>/images/icon.png  featureGraphic.jpg  phoneScreenshots/1.jpg …
//   build_wl/<id>/play-console-forms.txt   (answers for the forms the API can't fill)
//
// Returns the metadata folder. With [strict], any missing or too-long field is an error.
String _playMetadata(String id, {bool strict = false}) {
  final c = _readConfig(id);
  final src = '$clientsDir/$id';
  final pf = File('$src/play.json');
  if (!pf.existsSync()) {
    throw _WlError('No $src/play.json. Fill in the Play tab in the Studio for "$id" first.');
  }
  final Map<String, dynamic> p;
  try {
    p = jsonDecode(pf.readAsStringSync()) as Map<String, dynamic>;
  } on FormatException catch (e) {
    throw _WlError('$id/play.json is not valid JSON: ${e.message}');
  }
  final android = c['android'] as Map<String, dynamic>;
  final versionCode = android['versionCode'];
  String str(String k) => (p[k] ?? '').toString().trim();

  // --- check
  final problems = <String>[];
  void need(String k, String label, {int? max}) {
    final v = str(k);
    if (v.isEmpty) problems.add('$label is empty');
    if (max != null && v.length > max) problems.add('$label is ${v.length} characters (Play max $max)');
  }

  need('title', 'Title', max: 30);
  need('shortDescription', 'Short description', max: 80);
  need('fullDescription', 'Full description', max: 4000);
  need('releaseNotes', "What's new", max: 500);
  need('contactEmail', 'Contact email');
  need('privacyPolicyUrl', 'Privacy policy URL');
  final shotRe = RegExp(r'screenshot-(\d+)\.(png|jpe?g)$');
  final playDir = Directory('$src/play');
  final shots = playDir.existsSync()
      ? (playDir.listSync().whereType<File>().where((f) => shotRe.hasMatch(f.path)).toList()
        ..sort((a, b) => _shotNo(a.path).compareTo(_shotNo(b.path))))
      : <File>[];
  final feature = ['jpg', 'jpeg', 'png']
      .map((e) => File('$src/play/feature-graphic.$e'))
      .where((f) => f.existsSync())
      .firstOrNull;
  if (feature == null) problems.add('Feature graphic is missing');
  if (shots.length < 2) problems.add('Needs at least 2 phone screenshots (has ${shots.length})');
  if (shots.length > 8) problems.add('Play allows 8 phone screenshots (has ${shots.length}); the first 8 are used');
  if (problems.isNotEmpty) {
    final msg = '$id: Play details not complete:\n    ${problems.join('\n    ')}';
    if (strict) throw _WlError(msg);
    stdout.writeln('⚠ $msg');
  }

  // --- write
  final lang = str('language').isEmpty ? 'en-IN' : str('language');
  final root = Directory('$outDir/$id/metadata/android');
  if (root.existsSync()) root.deleteSync(recursive: true);
  final loc = '${root.path}/$lang';
  final shotDir = Directory('$loc/images/phoneScreenshots')..createSync(recursive: true);
  void put(String path, String text) {
    if (text.isEmpty) return;
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('$text\n');
  }

  put('${root.path}/default_language.txt', lang);
  put('${root.path}/contact_email.txt', str('contactEmail'));
  put('${root.path}/contact_phone.txt', str('contactPhone').replaceAll(RegExp(r'[\s()-]'), ''));
  put('${root.path}/contact_website.txt', str('website'));
  put('$loc/title.txt', str('title'));
  put('$loc/short_description.txt', str('shortDescription'));
  put('$loc/full_description.txt', str('fullDescription'));
  put('$loc/changelogs/$versionCode.txt', str('releaseNotes'));

  // Hi-res icon 512x512: from the client's icon, or the same generated emblem the app uses.
  final iconOut = '$loc/images/icon.png';
  final ownIcon = File('$src/icon.png');
  if (ownIcon.existsSync()) {
    final i = img.decodePng(ownIcon.readAsBytesSync());
    if (i == null) throw _WlError('$src/icon.png is not a PNG');
    File(iconOut).writeAsBytesSync(
        img.encodePng(img.copyResize(i, width: 512, height: 512, interpolation: img.Interpolation.average)));
  } else {
    final theme = (c['theme'] as Map).cast<String, String>();
    _emblem(iconOut, 512, theme, background: theme['primary']!, scale: 0.62, bars: theme['onPrimary']!);
  }
  if (feature != null) feature.copySync('$loc/images/featureGraphic.${feature.path.split('.').last}');
  for (var i = 0; i < shots.length && i < 8; i++) {
    shots[i].copySync('${shotDir.path}/${i + 1}.${shots[i].path.split('.').last}');
  }

  // Answers for the Play Console forms the API cannot fill (App content).
  String yes(Object? v) => v == true ? 'Yes' : 'No';
  final login = p['loginRequired'] == true;
  final forms = [
    'Play Console answers for ${c['appName']} (${android['applicationId']})',
    'Fill these by hand in Play Console -> App content. Generated from clients/$id/play.json.',
    '',
    'Published from:        ${str('account') == 'own' ? 'Our Play account' : "Client's own Play account"}',
    'Developer name:        ${str('developerName')}',
    'Play Console owner:    ${str('consoleEmail')}',
    'Business name:         ${str('businessName')}',
    'Business address:      ${str('businessAddress').replaceAll('\n', ', ')}',
    'GSTIN / registration:  ${str('gstin')}',
    'Licence:               ${str('financialLicense')}',
    'Category:              ${str('category').isEmpty ? 'FINANCE' : str('category')}',
    'Privacy policy:        ${str('privacyPolicyUrl')}',
    'App access (login):    ${yes(login)}${login ? '  -> give Google a test login in App access' : ''}',
    'Contains ads:          ${yes(p['containsAds'])}',
    'Target age:            ${str('targetAge').isEmpty ? '18+' : str('targetAge')}',
    'Data collected:        ${(p['dataCollected'] as List?)?.join(', ') ?? ''}',
    'Account deletion URL:  ${str('deleteAccountUrl')}',
    'Financial features:    declare the bullion trading features (Policy -> Financial features)',
    'Testers (internal):    ${str('testers')}',
  ];
  File('$outDir/$id/play-console-forms.txt').writeAsStringSync('${forms.join('\n')}\n');

  stdout.writeln('✓ Play metadata for $id ($lang, version code $versionCode): ${root.path}'
      '\n  · ${shots.length.clamp(0, 8)} screenshots, feature graphic ${feature == null ? 'MISSING' : 'ok'}, icon 512 ok'
      '\n  · forms to fill by hand: $outDir/$id/play-console-forms.txt');
  return root.path;
}

int _shotNo(String path) => int.parse(RegExp(r'screenshot-(\d+)\.').firstMatch(path)!.group(1)!);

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
