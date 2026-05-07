import 'dart:io';

import 'package:mysql_client/mysql_client.dart';
import 'package:odoo_handheld/config/global_app_db_config.dart';

class AppUserService {
  Future<MySQLConnection> _openConnection() {
    final host = Platform.isAndroid
        ? GlobalAppDbConfig.androidHost
        : GlobalAppDbConfig.defaultHost;

    return MySQLConnection.createConnection(
      host: host,
      port: GlobalAppDbConfig.port,
      userName: GlobalAppDbConfig.username,
      password: GlobalAppDbConfig.password,
      databaseName: GlobalAppDbConfig.database,
      secure: false,
    );
  }

  Future<Map<String, String>?> authenticate({
    required String username,
    required String pin,
  }) async {
    final conn = await _openConnection();
    await conn.connect();

    try {
      final result = await conn.execute(
        'SELECT username, full_name FROM app_users WHERE username = :username AND pin = :pin AND active = 1 LIMIT 1',
        {
          'username': username,
          'pin': pin,
        },
      );

      if (result.rows.isEmpty) {
        return null;
      }

      final row = result.rows.first.assoc();
      return {
        'username': row['username'] ?? '',
        'full_name': row['full_name'] ?? '',
      };
    } finally {
      await conn.close();
    }
  }

  Future<void> createUser({
    required String username,
    required String fullName,
    required String pin,
  }) async {
    final conn = await _openConnection();
    await conn.connect();

    try {
      await conn.execute(
        'INSERT INTO app_users (username, full_name, pin, active) VALUES (:username, :full_name, :pin, 1)',
        {
          'username': username,
          'full_name': fullName,
          'pin': pin,
        },
      );
    } finally {
      await conn.close();
    }
  }
}
