import 'package:flutter/widgets.dart';

import 'config/app_config.dart';
import 'data/format.dart';
import 'data/market_store.dart';

/// Gives every screen access to the client config, the store and formatter.
/// Rebuilds dependants whenever the store notifies (price ticks, orders).
class AppScope extends InheritedNotifier<MarketStore> {
  AppScope({
    super.key,
    required this.config,
    required MarketStore store,
    required super.child,
  })  : fmt = Fmt(config.market),
        super(notifier: store);

  final AppConfig config;
  final Fmt fmt;

  MarketStore get store => notifier!;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;
}
