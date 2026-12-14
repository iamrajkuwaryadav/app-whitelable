import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../config/app_theme.dart';
import '../data/format.dart';
import '../data/models.dart';
import 'trade_screen.dart';
import 'widgets/common.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final cfg = scope.config;
    final store = scope.store;
    final muted = BrandColors.of(context).muted;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(children: [
            const BrandLogo(size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_greeting(), style: TextStyle(color: muted, fontSize: 13)),
                Text(cfg.shortName,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ]),
            ),
            IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none_rounded)),
          ]),
          const SizedBox(height: 16),
          const _PortfolioCard(),
          SectionTitle('Live Rates', trailing: const LiveDot()),
          for (final p in cfg.market.products) ...[
            _QuoteCard(code: p.code),
            const SizedBox(height: 10),
          ],
          if (store.holdings.isNotEmpty) ...[
            const SectionTitle('My Holdings'),
            Card(
              child: Column(children: [
                for (final h in store.holdings.values) _HoldingTile(h),
              ]),
            ),
          ],
          const SectionTitle('Recent Orders'),
          Card(
            child: Column(children: [
              for (final o in store.orders.take(4)) OrderTile(o),
            ]),
          ),
        ],
      ),
    );
  }
}

class _PortfolioCard extends StatelessWidget {
  const _PortfolioCard();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final s = scope.store;
    final f = scope.fmt;
    final cs = Theme.of(context).colorScheme;
    final on = cs.onPrimary;
    final pnl = s.unrealizedPnl;

    Widget stat(String label, String value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: on.withValues(alpha: 0.7), fontSize: 12)),
            const SizedBox(height: 2),
            Text(value,
                style: TextStyle(color: on, fontWeight: FontWeight.w700, fontSize: 14)),
          ]),
        );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [cs.primary, Color.lerp(cs.primary, cs.secondary, 0.55)!],
        ),
        boxShadow: [
          BoxShadow(
              color: cs.primary.withValues(alpha: 0.3), blurRadius: 24, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Total Portfolio Value',
            style: TextStyle(color: on.withValues(alpha: 0.75), fontSize: 13)),
        const SizedBox(height: 6),
        Text(f.money(s.netWorth),
            style: TextStyle(color: on, fontSize: 30, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
              color: on.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
          child: Text(
            '${f.money(pnl, sign: true)}  unrealised P&L',
            style: TextStyle(color: on, fontWeight: FontWeight.w700, fontSize: 12),
          ),
        ),
        const SizedBox(height: 18),
        Row(children: [
          stat('Wallet', f.money(s.wallet, decimals: 0)),
          stat('Holdings', f.money(s.holdingsValue, decimals: 0)),
          stat('Invested', f.money(s.investedValue, decimals: 0)),
        ]),
      ]),
    );
  }
}

class _QuoteCard extends StatelessWidget {
  const _QuoteCard({required this.code});
  final String code;

  void _trade(BuildContext context, Side side) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TradeScreen(initialCode: code, initialSide: side, standalone: true),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final q = scope.store.quotes[code]!;
    final p = scope.store.product(code);
    final f = scope.fmt;
    final b = BrandColors.of(context);
    final up = q.changePct >= 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(p.purity,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.primary)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text('per ${p.unit}  ·  H ${f.number(q.high)}  L ${f.number(q.low)}',
                    style: TextStyle(color: b.muted, fontSize: 11)),
              ]),
            ),
            SizedBox(
              width: 70,
              child: Sparkline(values: q.history, color: up ? b.buy : b.sell, height: 30),
            ),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(f.money(q.mid),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ChangeText(q.changePct),
            ]),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: _PriceButton(
                label: 'BUY',
                price: f.money(q.ask),
                color: b.buy,
                onTap: () => _trade(context, Side.buy),
              ),
            ),
            if (scope.config.features.sell) ...[
              const SizedBox(width: 10),
              Expanded(
                child: _PriceButton(
                  label: 'SELL',
                  price: f.money(q.bid),
                  color: b.sell,
                  onTap: () => _trade(context, Side.sell),
                ),
              ),
            ],
          ]),
        ]),
      ),
    );
  }
}

class _PriceButton extends StatelessWidget {
  const _PriceButton(
      {required this.label, required this.price, required this.color, required this.onTap});
  final String label, price;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(label,
                  style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 12)),
              const SizedBox(width: 8),
              Text(price, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
            ]),
          ),
        ),
      );
}

class _HoldingTile extends StatelessWidget {
  const _HoldingTile(this.h);
  final Holding h;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final p = scope.store.product(h.productCode);
    final q = scope.store.quotes[h.productCode]!;
    final f = scope.fmt;
    final value = h.qty * q.bid;
    final pnl = value - h.invested;
    final b = BrandColors.of(context);
    return ListTile(
      title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text('${f.qty(h.qty, p.unit)}  ·  avg ${f.money(h.avgPrice)}',
          style: TextStyle(color: b.muted, fontSize: 12)),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(f.money(value, decimals: 0), style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(f.money(pnl, sign: true, decimals: 0),
              style: TextStyle(
                  color: pnl >= 0 ? b.buy : b.sell, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Shared by dashboard and reports.
class OrderTile extends StatelessWidget {
  const OrderTile(this.o, {super.key, this.onTap});
  final Order o;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final p = scope.store.product(o.productCode);
    final f = scope.fmt;
    final b = BrandColors.of(context);
    final statusColor = switch (o.status) {
      OrderStatus.executed => b.buy,
      OrderStatus.pending => Theme.of(context).colorScheme.primary,
      OrderStatus.cancelled => b.muted,
    };
    return ListTile(
      onTap: onTap,
      leading: SideBadge(o.side),
      title: Text('${p.name}  ·  ${f.qty(o.qty, p.unit)}',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      subtitle: Text('${fmtDate(o.time)}, ${fmtTime(o.time)}  ·  @ ${f.money(o.price)}',
          style: TextStyle(color: b.muted, fontSize: 11.5)),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(f.money(o.total, decimals: 0), style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(o.status.name.toUpperCase(),
              style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
