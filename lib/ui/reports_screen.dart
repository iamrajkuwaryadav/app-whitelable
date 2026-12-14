import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../config/app_theme.dart';
import '../data/format.dart';
import '../data/models.dart';
import 'dashboard_screen.dart';
import 'widgets/common.dart';

enum _Period { d7, d30, all }

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  _Period _period = _Period.d30;
  Side? _side; // null = all
  String? _product; // null = all

  List<Order> _filter(List<Order> all) {
    final now = DateTime.now();
    final from = switch (_period) {
      _Period.d7 => now.subtract(const Duration(days: 7)),
      _Period.d30 => now.subtract(const Duration(days: 30)),
      _Period.all => DateTime(2000),
    };
    return all
        .where((o) =>
            o.time.isAfter(from) &&
            (_side == null || o.side == _side) &&
            (_product == null || o.productCode == _product))
        .toList();
  }

  void _showOrder(Order o) {
    final scope = AppScope.of(context);
    final p = scope.store.product(o.productCode);
    final f = scope.fmt;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            SideBadge(o.side),
            const SizedBox(width: 10),
            Text(o.id, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          ]),
          const SizedBox(height: 14),
          KeyValueRow('Product', '${p.name} (${p.purity})'),
          KeyValueRow('Date', '${fmtDate(o.time)}, ${fmtTime(o.time)}'),
          KeyValueRow('Type', o.type == OrderType.market ? 'Market' : 'Limit'),
          KeyValueRow('Quantity', f.qty(o.qty, p.unit)),
          KeyValueRow('Rate', f.money(o.price)),
          KeyValueRow('Amount', f.money(o.amount)),
          if (o.tax > 0) KeyValueRow(scope.config.market.taxLabel, f.money(o.tax)),
          KeyValueRow('Total', f.money(o.total), bold: true),
          KeyValueRow('Status', o.status.name.toUpperCase()),
          if (o.status == OrderStatus.pending) ...[
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () {
                scope.store.cancel(o);
                Navigator.pop(ctx);
              },
              child: const Text('Cancel Order'),
            ),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final cfg = scope.config;
    final f = scope.fmt;
    final b = BrandColors.of(context);
    final orders = _filter(scope.store.orders);
    final done = orders.where((o) => o.status == OrderStatus.executed);

    final bought = done.where((o) => o.side == Side.buy).fold(0.0, (s, o) => s + o.total);
    final sold = done.where((o) => o.side == Side.sell).fold(0.0, (s, o) => s + o.total);
    final tax = done.fold(0.0, (s, o) => s + o.tax);

    final byProduct = <String, double>{};
    for (final o in done) {
      byProduct[o.productCode] = (byProduct[o.productCode] ?? 0) + o.amount;
    }
    final maxVol = byProduct.values.fold(0.0, (a, v) => v > a ? v : a);

    Widget stat(String label, String value, Color? color, IconData icon) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, size: 20, color: color ?? Theme.of(context).colorScheme.primary),
                const SizedBox(height: 8),
                Text(label, style: TextStyle(color: b.muted, fontSize: 12)),
                const SizedBox(height: 2),
                FittedBox(
                  child: Text(value,
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 16, color: color)),
                ),
              ]),
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Export',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('Export ${orders.length} rows → s3://${cfg.aws.s3Bucket}/reports/ (demo)'))),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          SegmentedButton<_Period>(
            segments: const [
              ButtonSegment(value: _Period.d7, label: Text('7 Days')),
              ButtonSegment(value: _Period.d30, label: Text('30 Days')),
              ButtonSegment(value: _Period.all, label: Text('All')),
            ],
            selected: {_period},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final s in <Side?>[null, Side.buy, if (cfg.features.sell) Side.sell])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s == null ? 'All' : (s == Side.buy ? 'Buy' : 'Sell')),
                    selected: _side == s,
                    onSelected: (_) => setState(() => _side = s),
                  ),
                ),
              const VerticalDivider(width: 16),
              for (final p in cfg.market.products)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(p.name),
                    selected: _product == p.code,
                    onSelected: (v) => setState(() => _product = v ? p.code : null),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            stat('Total Bought', f.money(bought, decimals: 0), b.buy, Icons.south_west_rounded),
            const SizedBox(width: 10),
            stat('Total Sold', f.money(sold, decimals: 0), b.sell, Icons.north_east_rounded),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            stat('${cfg.market.taxLabel} Paid', f.money(tax, decimals: 0), null,
                Icons.account_balance_outlined),
            const SizedBox(width: 10),
            stat('Realised P&L', f.money(scope.store.realizedPnl, sign: true, decimals: 0),
                scope.store.realizedPnl >= 0 ? b.buy : b.sell, Icons.insights_rounded),
          ]),
          if (byProduct.isNotEmpty) ...[
            const SectionTitle('Volume by Product'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  for (final e in byProduct.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(
                              child: Text(scope.store.product(e.key).name,
                                  style: const TextStyle(fontWeight: FontWeight.w600))),
                          Text(f.money(e.value, decimals: 0),
                              style: TextStyle(color: b.muted, fontSize: 12)),
                        ]),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: maxVol == 0 ? 0 : e.value / maxVol,
                            minHeight: 10,
                            backgroundColor: b.surfaceAlt,
                          ),
                        ),
                      ]),
                    ),
                ]),
              ),
            ),
          ],
          SectionTitle('Transactions',
              trailing: Text('${orders.length} orders', style: TextStyle(color: b.muted))),
          if (orders.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                  child: Text('No orders for this filter', style: TextStyle(color: b.muted))),
            )
          else
            Card(
              child: Column(children: [
                for (final o in orders) OrderTile(o, onTap: () => _showOrder(o)),
              ]),
            ),
        ],
      ),
    );
  }
}
