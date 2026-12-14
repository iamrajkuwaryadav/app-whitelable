import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../config/app_theme.dart';
import '../data/models.dart';
import 'widgets/common.dart';

/// Place Buy / Sell order. Sell tab and Limit orders appear only when the
/// client's feature flags enable them.
class TradeScreen extends StatefulWidget {
  const TradeScreen({super.key, this.initialCode, this.initialSide, this.standalone = false});
  final String? initialCode;
  final Side? initialSide;
  final bool standalone;

  @override
  State<TradeScreen> createState() => _TradeScreenState();
}

class _TradeScreenState extends State<TradeScreen> {
  String? _code;
  late Side _side = widget.initialSide ?? Side.buy;
  OrderType _type = OrderType.market;
  final _qty = TextEditingController();
  final _limit = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_code == null) {
      final products = AppScope.of(context).config.market.products;
      _code = widget.initialCode ?? products.first.code;
      _qty.text = _fmtQty(products.firstWhere((p) => p.code == _code).minQty);
    }
  }

  @override
  void dispose() {
    _qty.dispose();
    _limit.dispose();
    super.dispose();
  }

  String _fmtQty(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  void _selectProduct(String code) {
    final p = AppScope.of(context).store.product(code);
    setState(() {
      _code = code;
      _qty.text = _fmtQty(p.minQty);
      _limit.clear();
    });
  }

  void _stepQty(double delta) {
    final p = AppScope.of(context).store.product(_code!);
    final cur = double.tryParse(_qty.text) ?? 0;
    final next = (cur + delta).clamp(p.minQty, 100000.0);
    setState(() => _qty.text = _fmtQty(double.parse(next.toStringAsFixed(3))));
  }

  Future<void> _submit(Order preview) async {
    final scope = AppScope.of(context);
    final p = scope.store.product(preview.productCode);
    final f = scope.fmt;
    final b = BrandColors.of(context);
    final color = preview.side == Side.buy ? b.buy : b.sell;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: b.muted.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 16),
          Text('Confirm ${preview.side == Side.buy ? 'Buy' : 'Sell'} Order',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          KeyValueRow('Product', '${p.name} (${p.purity})'),
          KeyValueRow('Order type', preview.type == OrderType.market ? 'Market' : 'Limit'),
          KeyValueRow('Quantity', f.qty(preview.qty, p.unit)),
          KeyValueRow('Rate', f.money(preview.price)),
          KeyValueRow('Amount', f.money(preview.amount)),
          if (preview.tax > 0)
            KeyValueRow(
                '${scope.config.market.taxLabel} (${scope.config.market.taxPercent}%)',
                f.money(preview.tax)),
          const Divider(height: 24),
          KeyValueRow(preview.side == Side.buy ? 'You pay' : 'You receive', f.money(preview.total),
              bold: true, valueColor: color),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Confirm ${preview.side == Side.buy ? 'Buy' : 'Sell'}'),
          ),
        ]),
      ),
    );
    if (ok != true || !mounted) return;

    final err = scope.store.place(preview);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.check_circle_rounded, color: color, size: 56),
        title: Text(preview.status == OrderStatus.executed ? 'Order Executed' : 'Order Placed'),
        content: Text(
          preview.status == OrderStatus.executed
              ? '${preview.side == Side.buy ? 'Bought' : 'Sold'} ${f.qty(preview.qty, p.unit)} of ${p.name} @ ${f.money(preview.price)}\nOrder ID: ${preview.id}'
              : 'Limit order for ${f.qty(preview.qty, p.unit)} ${p.name} @ ${f.money(preview.price)} is pending.\nOrder ID: ${preview.id}',
          textAlign: TextAlign.center,
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))],
      ),
    );
    if (mounted && widget.standalone) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final cfg = scope.config;
    final store = scope.store;
    final f = scope.fmt;
    final b = BrandColors.of(context);
    final cs = Theme.of(context).colorScheme;
    final p = store.product(_code!);
    final q = store.quotes[_code]!;
    final sideColor = _side == Side.buy ? b.buy : b.sell;

    final qty = double.tryParse(_qty.text) ?? 0;
    final limit = double.tryParse(_limit.text);
    final preview = store.previewOrder(
      code: _code!,
      side: _side,
      type: _type,
      qty: qty,
      limitPrice: limit,
    );
    final held = store.holdings[_code]?.qty ?? 0;

    String? error;
    if (qty < p.minQty) {
      error = 'Minimum quantity is ${f.qty(p.minQty, p.unit)}';
    } else if (_type == OrderType.limit && (limit == null || limit <= 0)) {
      error = 'Enter a limit price';
    } else if (_side == Side.buy && preview.total > store.wallet) {
      error = 'Insufficient wallet balance';
    } else if (_side == Side.sell && qty > held + 1e-6) {
      error = 'You hold only ${f.qty(held, p.unit)}';
    }

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (cfg.features.sell)
          Container(
            padding: const EdgeInsets.all(4),
            decoration:
                BoxDecoration(color: b.surfaceAlt, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              for (final s in Side.values)
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _side = s),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: _side == s ? (s == Side.buy ? b.buy : b.sell) : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Text(s == Side.buy ? 'BUY' : 'SELL',
                          style: TextStyle(
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1,
                              color: _side == s ? Colors.white : b.muted)),
                    ),
                  ),
                ),
            ]),
          ),
        const SizedBox(height: 16),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final prod in cfg.market.products)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(prod.name),
                    selected: prod.code == _code,
                    onSelected: (_) => _selectProduct(prod.code),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${p.name} · ${p.purity}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 2),
                    Row(children: [
                      const LiveDot(),
                      const SizedBox(width: 8),
                      ChangeText(q.changePct),
                    ]),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(f.money(_side == Side.buy ? q.ask : q.bid),
                      style: TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w900, color: sideColor)),
                  Text('${_side == Side.buy ? 'Ask' : 'Bid'} / ${p.unit}',
                      style: TextStyle(color: b.muted, fontSize: 12)),
                ]),
              ]),
              const SizedBox(height: 12),
              Sparkline(values: q.history, color: sideColor, height: 54),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        if (cfg.features.limitOrders) ...[
          SegmentedButton<OrderType>(
            segments: const [
              ButtonSegment(value: OrderType.market, label: Text('Market')),
              ButtonSegment(value: OrderType.limit, label: Text('Limit')),
            ],
            selected: {_type},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() {
              _type = s.first;
              if (_type == OrderType.limit && _limit.text.isEmpty) {
                _limit.text = (_side == Side.buy ? q.ask : q.bid).toStringAsFixed(2);
              }
            }),
          ),
          const SizedBox(height: 16),
        ],
        Text('Quantity (${p.unit})', style: TextStyle(color: b.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Row(children: [
          IconButton.filledTonal(onPressed: () => _stepQty(-p.step), icon: const Icon(Icons.remove)),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _qty,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,3}'))],
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 10),
          IconButton.filledTonal(onPressed: () => _stepQty(p.step), icon: const Icon(Icons.add)),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          for (final m in [1, 5, 10, 20])
            ActionChip(
              label: Text(f.qty(p.minQty * m, p.unit)),
              onPressed: () => setState(() => _qty.text = _fmtQty(p.minQty * m)),
            ),
        ]),
        if (_type == OrderType.limit) ...[
          const SizedBox(height: 16),
          Text('Limit price per ${p.unit}',
              style: TextStyle(color: b.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _limit,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
            decoration: InputDecoration(prefixText: '${cfg.market.currencySymbol} '),
            onChanged: (_) => setState(() {}),
          ),
        ],
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              KeyValueRow('Amount', f.money(preview.amount)),
              if (preview.tax > 0)
                KeyValueRow('${cfg.market.taxLabel} (${cfg.market.taxPercent}%)',
                    f.money(preview.tax)),
              const Divider(height: 20),
              KeyValueRow(_side == Side.buy ? 'Total payable' : 'You receive',
                  f.money(preview.total),
                  bold: true, valueColor: sideColor),
              const SizedBox(height: 4),
              KeyValueRow(
                _side == Side.buy ? 'Wallet balance' : 'Available to sell',
                _side == Side.buy ? f.money(store.wallet) : f.qty(held, p.unit),
              ),
            ]),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 10),
          Text(error, style: TextStyle(color: b.sell, fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: sideColor,
            foregroundColor: Colors.white,
            disabledBackgroundColor: sideColor.withValues(alpha: 0.3),
          ),
          onPressed: error == null ? () => _submit(preview) : null,
          child: Text(
              '${_side == Side.buy ? 'BUY' : 'SELL'} ${p.name.toUpperCase()}'),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text('Prices are indicative · Demo data',
              style: TextStyle(color: cs.onSurface.withValues(alpha: 0.4), fontSize: 11)),
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Place Order', style: TextStyle(fontWeight: FontWeight.w800))),
      body: body,
    );
  }
}
