import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:odoo_handheld/config/global_odoo_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  String? _baseUrl;
  String? _dbName;
  String? _username;
  String? _password;
  int? _uid;
  Map<String, dynamic>? _userData;
  String? _currentAppUserName;

  String? get baseUrl => _baseUrl;
  String? get dbName => _dbName;
  String? get username => _username;
  String? get password => _password;
  int? get uid => _uid;
  Map<String, dynamic>? get userData => _userData;
  String? get currentAppUserName => _currentAppUserName;
  bool get isLoggedIn => _uid != null && _uid! > 0;

  Future<bool> login({required String appUserName}) async {
    _currentAppUserName = appUserName;
    _baseUrl = GlobalOdooConfig.baseUrl;
    _dbName = GlobalOdooConfig.dbName;
    _username = GlobalOdooConfig.username;
    _password = GlobalOdooConfig.apiKey;

    try {
      final url = Uri.parse('$_baseUrl/jsonrpc');
      final body = jsonEncode({
        'jsonrpc': '2.0',
        'method': 'call',
        'params': {
          'service': 'common',
          'method': 'login',
          'args': [_dbName, _username, _password],
        },
        'id': DateTime.now().millisecondsSinceEpoch,
      });

      final res = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: body,
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        _uid = data['result'];
        if (_uid != null && _uid! > 0) {
          await _loadUserData();
          await _saveSession();
          return true;
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadUserData() async {
    if (_uid == null) return;
    try {
      final url = Uri.parse('$_baseUrl/jsonrpc');
      final body = jsonEncode({
        'jsonrpc': '2.0',
        'method': 'call',
        'params': {
          'service': 'object',
          'method': 'execute_kw',
          'args': [
            _dbName,
            _uid,
            _password,
            'res.users',
            'search_read',
            [
              [
                ['id', '=', _uid]
              ],
              ['id', 'name', 'partner_id', 'email', 'phone', 'sale_team_id']
            ],
          ],
        },
        'id': DateTime.now().millisecondsSinceEpoch,
      });

      final res = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: body,
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data['result'] != null && (data['result'] as List).isNotEmpty) {
          _userData = data['result'][0];
        }
      }
    } catch (_) {}
  }

  Future<void> _saveSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('current_app_user_name', _currentAppUserName!);
    await prefs.setInt('odoo_uid', _uid!);
    if (_userData != null) {
      await prefs.setString('user_data', jsonEncode(_userData));
    }
  }

  Future<bool> restoreSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentAppUserName = prefs.getString('current_app_user_name');
      _baseUrl = GlobalOdooConfig.baseUrl;
      _dbName = GlobalOdooConfig.dbName;
      _username = GlobalOdooConfig.username;
      _password = GlobalOdooConfig.apiKey;
      _uid = prefs.getInt('odoo_uid');

      final userDataStr = prefs.getString('user_data');
      if (userDataStr != null) {
        _userData = jsonDecode(userDataStr);
      }

      if (_currentAppUserName != null && _currentAppUserName!.isNotEmpty) {
        final url = Uri.parse('$_baseUrl/jsonrpc');
        final body = jsonEncode({
          'jsonrpc': '2.0',
          'method': 'call',
          'params': {
            'service': 'common',
            'method': 'login',
            'args': [_dbName, _username, _password],
          },
          'id': DateTime.now().millisecondsSinceEpoch,
        });

        final res = await http.post(
          url,
          headers: {'Content-Type': 'application/json'},
          body: body,
        );

        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data['result'] != null && data['result'] > 0) {
            _uid = data['result'];
            await _loadUserData();
            return true;
          }
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('current_app_user_name');
    await prefs.remove('odoo_uid');
    await prefs.remove('user_data');

    _baseUrl = null;
    _dbName = null;
    _username = null;
    _password = null;
    _uid = null;
    _userData = null;
    _currentAppUserName = null;
  }
}
