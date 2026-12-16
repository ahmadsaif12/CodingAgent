class AppConfig {
  /// Production backend (Render). CI/local builds may override at build time:
  ///   --dart-define=API_BASE_URL=https://...   (e.g. http://10.0.2.2:8000 for emulator)
  /// The default is the deployed URL so a release APK built without the
  /// define/variable still talks to the real backend instead of localhost.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://codingagent-ocda.onrender.com',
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
