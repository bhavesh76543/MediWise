class AppConfig {
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://swonrdjteirxrynfzugq.supabase.co',
  );
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_kqsH24rYzsqHHR8HQeRyzA_g1J3eQxx',
  );
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://172.20.10.9:8000',
  );
  static const demoUserId = String.fromEnvironment(
    'DEMO_USER_ID',
    defaultValue: '1163e26f-558a-4904-a7e6-be2e661773fb',
  );
}
