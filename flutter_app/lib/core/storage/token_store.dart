/// Kept free of Flutter so the API layer can run in plain Dart.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}
