import 'dart:math';

import '../config/app_config.dart';
import 'models.dart';

/// Custom (fake) data for the POC. Everything is derived from the client's
/// product list so every white-label build shows sensible numbers.
class MockData {
  MockData(this.config) : _rng = Random(config.clientId.hashCode);

  final AppConfig config;
  final Random _rng;

  double get startingWallet => 500000;

  Map<String, Quote> quotes() {
    final out = <String, Quote>{};
    for (final p in config.market.products) {
      final history = <double>[];
      var price = p.basePrice * (1 - 0.006);
      for (var i = 0; i < 40; i++) {
        price += p.basePrice * (_rng.nextDouble() - 0.45) * 0.0012;
        history.add(price);
      }
      final mid = history.last;
      final spread = p.basePrice * 0.0015;
      out[p.code] = Quote(
        code: p.code,
        bid: mid - spread / 2,
        ask: mid + spread / 2,
        open: history.first,
        high: history.reduce(max),
        low: history.reduce(min),
        history: history,
      );
    }
    return out;
  }

  /// ~30 days of past orders across the client's products.
  List<Order> orderHistory() {
    final products = config.market.products;
    final now = DateTime.now();
    final orders = <Order>[];
    var n = 1001;
    final held = <String, double>{};
    for (var day = 30; day >= 0; day -= 1 + _rng.nextInt(2)) {
      final p = products[_rng.nextInt(products.length)];
      var side = (_rng.nextDouble() < 0.65 || !config.features.sell) ? Side.buy : Side.sell;
      var qty = p.minQty * (1 + _rng.nextInt(6));
      final have = held[p.code] ?? 0;
      if (side == Side.sell && have < p.minQty) side = Side.buy;
      if (side == Side.sell && qty > have) qty = have;
      final price = p.basePrice * (0.97 + _rng.nextDouble() * 0.04);
      final amount = qty * price;
      final status = _rng.nextDouble() < 0.92 ? OrderStatus.executed : OrderStatus.cancelled;
      orders.add(Order(
        id: 'ORD${n++}',
        productCode: p.code,
        side: side,
        type: _rng.nextDouble() < 0.8 ? OrderType.market : OrderType.limit,
        qty: qty,
        price: price,
        tax: side == Side.buy ? amount * config.market.taxPercent / 100 : 0,
        time: now.subtract(Duration(days: day, hours: _rng.nextInt(8), minutes: _rng.nextInt(60))),
        status: status,
      ));
      if (status == OrderStatus.executed) {
        held[p.code] = have + (side == Side.buy ? qty : -qty);
      }
    }
    return orders.reversed.toList(); // newest first
  }
}
