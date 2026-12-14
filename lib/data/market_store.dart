import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import 'mock_data.dart';
import 'models.dart';

/// App state for the POC: simulated live prices, wallet, holdings and orders.
/// Swap MockData + the timer for ApiClient / a websocket for production.
class MarketStore extends ChangeNotifier {
  MarketStore(this.config) {
    final mock = MockData(config);
    quotes = mock.quotes();
    orders = mock.orderHistory();
    _startingWallet = mock.startingWallet;
    _recompute();
    _timer = Timer.periodic(const Duration(milliseconds: 1500), (_) => _tick());
  }

  final AppConfig config;
  final _rng = Random();
  Timer? _timer;
  late double _startingWallet;
  var _seq = 5000;

  late Map<String, Quote> quotes;
  late List<Order> orders; // newest first
  final Map<String, Holding> holdings = {};
  double wallet = 0;
  double realizedPnl = 0;

  Product product(String code) =>
      config.market.products.firstWhere((p) => p.code == code);

  double get holdingsValue => holdings.values
      .fold(0.0, (s, h) => s + h.qty * quotes[h.productCode]!.bid);
  double get investedValue => holdings.values.fold(0.0, (s, h) => s + h.invested);
  double get unrealizedPnl => holdingsValue - investedValue;
  double get netWorth => wallet + holdingsValue;

  void _tick() {
    for (final q in quotes.values) {
      final base = product(q.code).basePrice;
      final drift = base * (_rng.nextDouble() - 0.5) * 0.0009;
      q.bid += drift;
      q.ask += drift;
      q.high = max(q.high, q.mid);
      q.low = min(q.low, q.mid);
      q.history
        ..add(q.mid)
        ..removeAt(0);
    }
    _fillPendingLimits();
    notifyListeners();
  }

  void _fillPendingLimits() {
    var changed = false;
    for (final o in orders.where((o) => o.status == OrderStatus.pending)) {
      final q = quotes[o.productCode]!;
      final hit = o.side == Side.buy ? q.ask <= o.price : q.bid >= o.price;
      if (hit && _canExecute(o) == null) {
        o.status = OrderStatus.executed;
        changed = true;
      }
    }
    if (changed) _recompute();
  }

  /// Wallet and holdings are always derived from the executed order list,
  /// so the dashboard and the report can never disagree.
  void _recompute() {
    holdings.clear();
    wallet = _startingWallet;
    realizedPnl = 0;
    for (final o in orders.reversed.where((o) => o.status == OrderStatus.executed)) {
      final h = holdings.putIfAbsent(
          o.productCode, () => Holding(productCode: o.productCode, qty: 0, avgPrice: 0));
      if (o.side == Side.buy) {
        h.avgPrice = (h.invested + o.amount) / (h.qty + o.qty);
        h.qty += o.qty;
        wallet -= o.total;
      } else {
        final q = min(o.qty, h.qty);
        realizedPnl += (o.price - h.avgPrice) * q;
        h.qty -= q;
        wallet += o.total;
      }
    }
    holdings.removeWhere((_, h) => h.qty <= 0.0001);
  }

  /// Returns an error message, or null if the order can go through.
  String? _canExecute(Order o) {
    if (o.side == Side.buy && o.total > wallet) {
      return 'Insufficient wallet balance';
    }
    if (o.side == Side.sell && (holdings[o.productCode]?.qty ?? 0) + 1e-6 < o.qty) {
      return 'You do not hold enough ${product(o.productCode).name}';
    }
    return null;
  }

  Order previewOrder({
    required String code,
    required Side side,
    required OrderType type,
    required double qty,
    double? limitPrice,
  }) {
    final q = quotes[code]!;
    final price = type == OrderType.limit && limitPrice != null
        ? limitPrice
        : (side == Side.buy ? q.ask : q.bid);
    final amount = qty * price;
    return Order(
      id: 'ORD${_seq + 1}',
      productCode: code,
      side: side,
      type: type,
      qty: qty,
      price: price,
      tax: side == Side.buy ? amount * config.market.taxPercent / 100 : 0,
      time: DateTime.now(),
      status: type == OrderType.market ? OrderStatus.executed : OrderStatus.pending,
    );
  }

  /// Places the order. Returns an error message or null on success.
  String? place(Order o) {
    final err = _canExecute(o);
    if (err != null) return err;
    _seq++;
    orders.insert(0, o);
    _recompute();
    notifyListeners();
    return null;
  }

  void cancel(Order o) {
    if (o.status != OrderStatus.pending) return;
    o.status = OrderStatus.cancelled;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
