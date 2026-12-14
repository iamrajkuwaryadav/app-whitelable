import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../config/app_theme.dart';
import 'home_shell.dart';
import 'widgets/common.dart';

/// In-app splash shown right after the native (Android/iOS) splash, which is
/// generated per client by tool/whitelabel.dart with the same colour + logo.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..forward();

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1800), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        pageBuilder: (_, _, _) => const HomeShell(),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ));
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cfg = AppScope.of(context).config;
    final cs = Theme.of(context).colorScheme;
    final anim = CurvedAnimation(parent: _c, curve: Curves.easeOutBack);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.2),
            radius: 1.1,
            colors: [cs.primary.withValues(alpha: 0.22), Theme.of(context).scaffoldBackgroundColor],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScaleTransition(scale: anim, child: const BrandLogo(size: 110)),
              const SizedBox(height: 24),
              FadeTransition(
                opacity: _c,
                child: Column(children: [
                  Text(cfg.appName,
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800, color: cs.primary)),
                  const SizedBox(height: 8),
                  Text(cfg.tagline,
                      style: TextStyle(color: BrandColors.of(context).muted)),
                ]),
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: cs.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
