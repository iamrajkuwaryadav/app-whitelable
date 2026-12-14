import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../config/app_theme.dart';
import 'widgets/common.dart';

/// Profile + a read-only view of the white-label config this build was made
/// with (handy during the POC demo to prove everything is config-driven).
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final cfg = scope.config;
    final t = cfg.theme;
    final b = BrandColors.of(context);

    Widget swatch(String name, Color c) => Column(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c,
              shape: BoxShape.circle,
              border: Border.all(color: b.muted.withValues(alpha: 0.3)),
            ),
          ),
          const SizedBox(height: 4),
          Text(name, style: TextStyle(fontSize: 10, color: b.muted)),
        ]);

    return Scaffold(
      appBar: AppBar(title: const Text('Account', style: TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  child: Icon(Icons.person, color: Theme.of(context).colorScheme.onPrimary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Demo Trader',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                    Text('KYC verified · Wallet ${scope.fmt.money(scope.store.wallet, decimals: 0)}',
                        style: TextStyle(color: b.muted, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
          ),
          const SectionTitle('Support'),
          Card(
            child: Column(children: [
              ListTile(
                  leading: const Icon(Icons.phone_outlined),
                  title: Text('${cfg.branding['supportPhone'] ?? '-'}')),
              ListTile(
                  leading: const Icon(Icons.mail_outline),
                  title: Text('${cfg.branding['supportEmail'] ?? '-'}')),
              ListTile(
                  leading: const Icon(Icons.language),
                  title: Text('${cfg.branding['website'] ?? '-'}')),
            ]),
          ),
          const SectionTitle('White-label build info'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const BrandLogo(size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(cfg.appName,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      Text('clientId: ${cfg.clientId}',
                          style: TextStyle(color: b.muted, fontSize: 12)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 16),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  swatch('primary', t.primary),
                  swatch('second', t.secondary),
                  swatch('bg', t.background),
                  swatch('surface', t.surface),
                  swatch('buy', t.buy),
                  swatch('sell', t.sell),
                ]),
                const Divider(height: 28),
                KeyValueRow('Theme', t.isDark ? 'Dark' : 'Light'),
                KeyValueRow('Currency', '${cfg.market.currencyCode} (${cfg.market.currencySymbol})'),
                KeyValueRow('Products', '${cfg.market.products.length}'),
                for (final e in cfg.features.toMap().entries)
                  KeyValueRow('feature.${e.key}', e.value ? 'ON' : 'OFF',
                      valueColor: e.value ? b.buy : b.muted),
                const Divider(height: 28),
                KeyValueRow('AWS region', cfg.aws.region),
                KeyValueRow('API', Uri.tryParse(cfg.aws.apiBaseUrl)?.host ?? '-'),
                KeyValueRow('Cognito pool', cfg.aws.cognitoUserPoolId),
                KeyValueRow('S3 bucket', cfg.aws.s3Bucket),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
