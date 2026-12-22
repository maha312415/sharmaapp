/// Set at build time: --dart-define=API_BASE_URL=https://your-domain/...
abstract final class ApiConfig {
  static const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    // Android emulator -> XAMPP on the development computer.
    defaultValue: 'http://10.0.2.2/varma_sharma_caters/backend/public',
  );
  static const timeout = Duration(seconds: 20);
}
