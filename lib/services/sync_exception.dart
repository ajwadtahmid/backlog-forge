/// Typed exceptions thrown by the sync pipeline (Steam + HLTB services).
/// Caught and switched on by [syncErrorMessage].
sealed class SyncException implements Exception {
  const SyncException();
}

class ProfilePrivateException extends SyncException {
  const ProfilePrivateException();
}

class SteamApiException extends SyncException {
  /// The backend's HTTP status, when the failure was an error reply.
  final int? statusCode;
  const SteamApiException([this.statusCode]);
}

class NotSignedInException extends SyncException {
  const NotSignedInException();
}

class NetworkException extends SyncException {
  const NetworkException();
}

class ServerTimeoutException extends SyncException {
  const ServerTimeoutException();
}

class HltbSearchException extends SyncException {
  final String detail;
  const HltbSearchException(this.detail);
}

class HltbLookupException extends SyncException {
  final String detail;
  const HltbLookupException(this.detail);
}

/// HowLongToBeat answered 429. Callers should back off rather than retry
/// immediately; the site asks users to "wait a minute".
class HltbRateLimitedException extends SyncException {
  const HltbRateLimitedException();
}
