# Bullion trading app: white-label POC

A Flutter bullion trading app (dashboard with live mock rates, buy/sell orders,
reports) built so that **one codebase can ship as 100+ branded client apps**.

```bash
dart run tool/studio.dart                      # form UI: name, package, colours, logo → Build → download
# or from the command line:
dart run tool/whitelabel.dart apply goldline   # or silverleaf / royalmint
flutter run
```

Screens: Splash → Dashboard (portfolio, live rates, holdings, recent orders) →
Trade (Buy/Sell, Market/Limit, GST, confirm) → Reports (period/side/product
filters, totals, volume by product, transactions) → Account (shows the active
white-label config).

All data is mock (`lib/data/mock_data.dart`); `lib/data/api_client.dart` is
where the AWS backend plugs in.

See **[WHITELABEL.md](WHITELABEL.md)** for how clients, the build script, and
CI work.
