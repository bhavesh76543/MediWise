import 'dart:io';

import 'package:path/path.dart' as path;

class AppConfig {
  static const backendUrl = 'http://127.0.0.1:8001';

  static String get databasePath {
    const override = String.fromEnvironment('MEDIWISE_DB_PATH');
    final configured = override.isNotEmpty ? override : Platform.environment['MEDIWISE_DB_PATH'];
    if (configured != null && configured.trim().isNotEmpty) {
      if (!path.isAbsolute(configured)) {
        throw StateError('MEDIWISE_DB_PATH must be an absolute path');
      }
      return configured;
    }
    final local = Platform.environment['LOCALAPPDATA'];
    if (local == null || local.isEmpty) {
      throw StateError('Set MEDIWISE_DB_PATH to the existing desktop database');
    }
    return path.join(local, 'MediWise', 'desktop', 'mediwise.sqlite3');
  }
}
