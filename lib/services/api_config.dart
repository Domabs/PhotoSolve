import 'package:flutter/foundation.dart';

class ApiConfig {
  static const solveEndpoint = String.fromEnvironment(
    'SOLVE_API_URL',
    defaultValue: 'http://127.0.0.1:8787/solve',
  );

  static Uri get baseUri => Uri.parse(solveEndpoint).resolve('/');
  static Uri get solveUri => Uri.parse(solveEndpoint);
  static Uri endpoint(String path) => baseUri.resolve(path);

  static bool get isAllowed {
    final uri = baseUri;
    final localDebug =
        kDebugMode &&
        uri.scheme == 'http' &&
        (uri.host == '127.0.0.1' || uri.host == 'localhost');
    return uri.hasAuthority && (uri.scheme == 'https' || localDebug);
  }
}
