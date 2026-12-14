enum Side { buy, sell }

enum OrderType { market, limit }

enum OrderStatus { executed, pending, cancelled }

class Quote {
  Quote({
    required this.code,
    required this.bid,
    required this.ask,
    required this.open,
    required this.high,
    required this.low,
    required this.history,
  });

  final String code;
  double bid, ask, open, high, low;

  /// Recent mid prices for the sparkline (oldest first).
  final List<double> history;

  double get mid => (bid + ask) / 2;
  double get change => mid - open;
  double get changePct => open == 0 ? 0 : change / open * 100;
}

class Order {
  Order({
    required this.id,
    required this.productCode,
    required this.side,
    required this.type,
    required this.qty,
    required this.price,
    required this.tax,
    required this.time,
    required this.status,
  });

  final String id;
  final String productCode;
  final Side side;
  final OrderType type;
  final double qty;
  final double price;
  final double tax;
  final DateTime time;
  OrderStatus status;

  double get amount => qty * price;
  double get total => side == Side.buy ? amount + tax : amount - tax;
}

class Holding {
  Holding({required this.productCode, required this.qty, required this.avgPrice});

  final String productCode;
  double qty;
  double avgPrice;

  double get invested => qty * avgPrice;
}
