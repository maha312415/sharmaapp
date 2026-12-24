// Set at build time: --dart-define=API_BASE_URL=https://your-domain/...

abstract final class ApiConfig {
  static const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    // Android emulator only (10.0.2.2 is the computer running it). A real phone
    // needs API_BASE_URL set at build time.
    defaultValue: 'http://10.0.2.2/varma_sharma_caters_stage8/backend/public',
  );

  static const timeout = Duration(seconds: 20);
}
