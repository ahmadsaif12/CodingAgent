class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8000',
  );

  /// GitHub repo (`owner/repo`) that CI publishes rolling APK builds to.
  /// Overridable at build time: --dart-define=GITHUB_REPO=owner/repo
  static const String githubRepo = String.fromEnvironment(
    'GITHUB_REPO',
    defaultValue: 'ahmadsaif12/CodingAgent',
  );

  /// GitHub Release tag that CI keeps updated on every push (prerelease).
  static const String updateTag = 'latest-build';
}
