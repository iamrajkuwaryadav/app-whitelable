import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multitalent_poc/config/app_config.dart';
import 'package:multitalent_poc/main.dart';

AppConfig loadClient(String id) => AppConfig.fromJson(
    jsonDecode(File('clients/$id/config.json').readAsStringSync()) as Map<String, dynamic>);

void main() {
  // Every client config must parse and render the app: this is the safety
  // net that lets 100+ configs share one codebase.
  final clients = Directory('clients')
      .listSync()
      .whereType<Directory>()
      .map((d) => d.uri.pathSegments.where((s) => s.isNotEmpty).last)
      .where((id) => !id.startsWith('_'))
      .toList();

  for (final id in clients) {
    testWidgets('client "$id" boots to dashboard with its own name', (tester) async {
      final cfg = loadClient(id);
      await tester.pumpWidget(BullionApp(config: cfg));
      expect(find.text(cfg.appName), findsOneWidget); // splash
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(cfg.shortName), findsWidgets); // dashboard header
      expect(find.text('Live Rates'), findsOneWidget);
      expect(find.text('SELL'), cfg.features.sell ? findsWidgets : findsNothing);
      await tester.pumpWidget(const SizedBox()); // dispose store timer
    });
  }
}
