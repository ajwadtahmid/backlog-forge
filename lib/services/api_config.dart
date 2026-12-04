import '../env.dart';

abstract final class ApiConfig {
  /// The backend address without a trailing slash, so `'$backendUrl/path'`
  /// never produces `//path` (which the server answers 404).
  static String get backendUrl => withoutTrailingSlash(Env.backendUrl);

  static String withoutTrailingSlash(String url) {
    var end = url.length;
    while (end > 0 && url[end - 1] == '/') {
      end--;
    }
    return url.substring(0, end);
  }
  static String get clientToken => Env.clientToken;
}
