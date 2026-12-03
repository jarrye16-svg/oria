class SupabaseRuntimeConfig {
  final String url;
  final String publishableKey;

  const SupabaseRuntimeConfig({
    required this.url,
    required this.publishableKey,
  });

  const SupabaseRuntimeConfig.fromEnvironment()
      : url = const String.fromEnvironment('SUPABASE_URL'),
        // Keep the existing environment variable name for deployed builds.
        publishableKey = const String.fromEnvironment('SUPABASE_ANON_KEY');

  bool get isMissing => url.trim().isEmpty || publishableKey.trim().isEmpty;
}
