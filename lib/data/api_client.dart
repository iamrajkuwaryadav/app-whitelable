import '../config/app_config.dart';

/// Where the real AWS backend plugs in. Every client points at its own API /
/// Cognito pool / bucket purely through `aws` in config.json, so this class
/// is the same for all 100+ apps.
///
/// In the POC it is not called; MarketStore uses MockData instead.
class ApiClient {
  ApiClient(this.aws);
  final AwsConfig aws;

  Uri endpoint(String path) => Uri.parse('${aws.apiBaseUrl}$path');

  Map<String, String> headers({String? idToken}) => {
        'Content-Type': 'application/json',
        'x-region': aws.region,
        if (idToken != null) 'Authorization': 'Bearer $idToken',
      };

  // Future<List<Quote>> fetchQuotes()            -> GET  /quotes
  // Future<Order>       placeOrder(Order order)  -> POST /orders
  // Future<List<Order>> fetchReport(from, to)    -> GET  /reports?from=&to=
}
