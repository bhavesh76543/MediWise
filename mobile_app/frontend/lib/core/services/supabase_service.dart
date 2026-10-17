import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

class SupabaseService {
  static SupabaseClient get client => Supabase.instance.client;

  static Future<void> initialize() async {
    if (AppConfig.supabaseUrl.isEmpty ||
        AppConfig.supabasePublishableKey.isEmpty) {
      return;
    }

    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabasePublishableKey,
    );
  }

  static String? get accessToken =>
      Supabase.instance.client.auth.currentSession?.accessToken;
}
