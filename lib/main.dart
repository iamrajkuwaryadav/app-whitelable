import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_scope.dart';
import 'config/app_config.dart';
import 'config/app_theme.dart';
import 'data/market_store.dart';
import 'ui/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = await AppConfig.load();
  runApp(BullionApp(config: config));
}

class BullionApp extends StatefulWidget {
  const BullionApp({super.key, required this.config});
  final AppConfig config;

  @override
  State<BullionApp> createState() => _BullionAppState();
}

class _BullionAppState extends State<BullionApp> {
  late final store = MarketStore(widget.config);

  @override
  void dispose() {
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.config.theme;
    SystemChrome.setSystemUIOverlayStyle(
      t.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    );
    return AppScope(
      config: widget.config,
      store: store,
      child: MaterialApp(
        title: widget.config.appName,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(t),
        home: const SplashScreen(),
      ),
    );
  }
}
