import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Everything that differs between white-label clients lives here.
///
/// The JSON comes from `assets/client/config.json`, which the build script
/// (`tool/whitelabel.dart`) copies from `clients/<id>/config.json`.
/// No Dart code should ever check *which* client it is running for:
/// it should only read values and feature flags from this object.
class AppConfig {
  AppConfig._(this.raw)
      : clientId = raw['clientId'] as String,
        appName = raw['appName'] as String,
        shortName = (raw['shortName'] ?? raw['appName']) as String,
        tagline = (raw['tagline'] ?? '') as String,
        theme = ThemeConfig.fromJson(raw['theme'] as Map<String, dynamic>),
        branding = Map<String, dynamic>.from(raw['branding'] ?? const {}),
        market = MarketConfig.fromJson(raw['market'] as Map<String, dynamic>),
        features = FeatureFlags.fromJson(
            Map<String, dynamic>.from(raw['features'] ?? const {})),
        aws = AwsConfig.fromJson(
            Map<String, dynamic>.from(raw['aws'] ?? const {}));

  final Map<String, dynamic> raw;
  final String clientId;
  final String appName;
  final String shortName;
  final String tagline;
  final ThemeConfig theme;
  final Map<String, dynamic> branding;
  final MarketConfig market;
  final FeatureFlags features;
  final AwsConfig aws;

  static const assetPath = 'assets/client/config.json';
  static const logoAsset = 'assets/client/logo.png';

  factory AppConfig.fromJson(Map<String, dynamic> json) => AppConfig._(json);

  /// Loads the bundled config, then (optionally) merges a remote override
  /// from `aws.remoteConfigUrl` (e.g. an S3/CloudFront JSON file). The remote
  /// file can change colours, tagline, feature flags or prices without a new
  /// Play Store release. Identity fields (clientId, package) are never taken
  /// from remote.
  static Future<AppConfig> load() async {
    final bundled =
        jsonDecode(await rootBundle.loadString(assetPath)) as Map<String, dynamic>;
    final url = (bundled['aws']?['remoteConfigUrl'] ?? '') as String;
    if (url.isEmpty) return AppConfig._(bundled);

    try {
      final remote = await _fetchJson(url).timeout(const Duration(seconds: 3));
      remote.remove('clientId');
      remote.remove('android');
      remote.remove('ios');
      return AppConfig._(_deepMerge(bundled, remote));
    } catch (e) {
      debugPrint('Remote config skipped: $e');
      return AppConfig._(bundled);
    }
  }

  static Future<Map<String, dynamic>> _fetchJson(String url) async {
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close();
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final body = await res.transform(utf8.decoder).join();
      return jsonDecode(body) as Map<String, dynamic>;
    } finally {
      client.close();
    }
  }

  static Map<String, dynamic> _deepMerge(
      Map<String, dynamic> base, Map<String, dynamic> over) {
    final out = Map<String, dynamic>.from(base);
    over.forEach((k, v) {
      if (v is Map<String, dynamic> && out[k] is Map<String, dynamic>) {
        out[k] = _deepMerge(out[k] as Map<String, dynamic>, v);
      } else {
        out[k] = v;
      }
    });
    return out;
  }
}

class ThemeConfig {
  ThemeConfig({
    required this.isDark,
    required this.primary,
    required this.onPrimary,
    required this.secondary,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.text,
    required this.textMuted,
    required this.buy,
    required this.sell,
  });

  final bool isDark;
  final Color primary, onPrimary, secondary, background, surface, surfaceAlt;
  final Color text, textMuted, buy, sell;

  factory ThemeConfig.fromJson(Map<String, dynamic> j) {
    Color c(String key, String fallback) => parseHex((j[key] ?? fallback) as String);
    return ThemeConfig(
      isDark: j['brightness'] == 'dark',
      primary: c('primary', '#D4AF37'),
      onPrimary: c('onPrimary', '#000000'),
      secondary: c('secondary', '#F3D77B'),
      background: c('background', '#FFFFFF'),
      surface: c('surface', '#FFFFFF'),
      surfaceAlt: c('surfaceAlt', '#EEEEEE'),
      text: c('text', '#111111'),
      textMuted: c('textMuted', '#777777'),
      buy: c('buy', '#16A34A'),
      sell: c('sell', '#DC2626'),
    );
  }

  static Color parseHex(String hex) {
    var h = hex.replaceFirst('#', '');
    if (h.length == 6) h = 'FF$h';
    return Color(int.parse(h, radix: 16));
  }
}

class Product {
  Product({
    required this.code,
    required this.name,
    required this.purity,
    required this.unit,
    required this.basePrice,
    required this.minQty,
    required this.step,
  });

  final String code, name, purity, unit;
  final double basePrice, minQty, step;

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        code: j['code'] as String,
        name: j['name'] as String,
        purity: (j['purity'] ?? '') as String,
        unit: (j['unit'] ?? 'g') as String,
        basePrice: (j['basePrice'] as num).toDouble(),
        minQty: ((j['minQty'] ?? 1) as num).toDouble(),
        step: ((j['step'] ?? 1) as num).toDouble(),
      );
}

class MarketConfig {
  MarketConfig({
    required this.currencyCode,
    required this.currencySymbol,
    required this.indianGrouping,
    required this.taxLabel,
    required this.taxPercent,
    required this.products,
  });

  final String currencyCode, currencySymbol, taxLabel;
  final bool indianGrouping;
  final double taxPercent;
  final List<Product> products;

  factory MarketConfig.fromJson(Map<String, dynamic> j) => MarketConfig(
        currencyCode: (j['currencyCode'] ?? 'INR') as String,
        currencySymbol: (j['currencySymbol'] ?? '₹') as String,
        indianGrouping: (j['numberGrouping'] ?? 'indian') == 'indian',
        taxLabel: (j['taxLabel'] ?? 'Tax') as String,
        taxPercent: ((j['taxPercent'] ?? 0) as num).toDouble(),
        products: (j['products'] as List)
            .map((p) => Product.fromJson(p as Map<String, dynamic>))
            .toList(),
      );
}

class FeatureFlags {
  FeatureFlags(this._flags);
  final Map<String, dynamic> _flags;

  bool isOn(String key, {bool fallback = false}) =>
      (_flags[key] ?? fallback) as bool;

  bool get sell => isOn('sell', fallback: true);
  bool get limitOrders => isOn('limitOrders');
  bool get reports => isOn('reports', fallback: true);

  factory FeatureFlags.fromJson(Map<String, dynamic> j) => FeatureFlags(j);
  Map<String, dynamic> toMap() => Map.unmodifiable(_flags);
}

class AwsConfig {
  AwsConfig({
    required this.region,
    required this.apiBaseUrl,
    required this.cognitoUserPoolId,
    required this.cognitoAppClientId,
    required this.s3Bucket,
    required this.remoteConfigUrl,
  });

  final String region, apiBaseUrl, cognitoUserPoolId, cognitoAppClientId;
  final String s3Bucket, remoteConfigUrl;

  factory AwsConfig.fromJson(Map<String, dynamic> j) => AwsConfig(
        region: (j['region'] ?? '') as String,
        apiBaseUrl: (j['apiBaseUrl'] ?? '') as String,
        cognitoUserPoolId: (j['cognitoUserPoolId'] ?? '') as String,
        cognitoAppClientId: (j['cognitoAppClientId'] ?? '') as String,
        s3Bucket: (j['s3Bucket'] ?? '') as String,
        remoteConfigUrl: (j['remoteConfigUrl'] ?? '') as String,
      );
}
