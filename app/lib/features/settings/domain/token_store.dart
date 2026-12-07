/// Kho token trong secure storage của hệ điều hành (FR-SET-02, NFR-07).
///
/// Interface thuần để test fake mà không cần platform channel.
abstract interface class TokenStore {
  Future<String?> readToken();

  Future<void> writeToken(String token);

  Future<void> deleteToken();
}
