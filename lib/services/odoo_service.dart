import 'dart:convert';
import 'package:http/http.dart' as http;

class OdooService {
  final String baseUrl;
  final String dbName;
  final int uid;
  final String password;
  bool? _supportsSaleZone;
  bool? _supportsSaleOrderZoneField;

  OdooService({
    required this.baseUrl,
    required this.dbName,
    required this.uid,
    required this.password,
  });

  Future<dynamic> callKW(
    String model,
    String method,
    List<dynamic> args, {
    Map<String, dynamic>? kwargs,
  }) async {
    final url = Uri.parse('$baseUrl/jsonrpc');
    final rpcArgs = [dbName, uid, password, model, method, args];
    if (kwargs != null && kwargs.isNotEmpty) {
      rpcArgs.add(kwargs);
    }
    final body = jsonEncode({
      'jsonrpc': '2.0',
      'method': 'call',
      'params': {
        'service': 'object',
        'method': 'execute_kw',
        'args': rpcArgs,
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
      if (data.containsKey('error')) {
        throw Exception('Error RPC: ${data['error']['message']}');
      }
      return data['result'];
    }
    throw Exception('Error HTTP: ${res.statusCode}');
  }

  Future<Map<String, dynamic>> getCurrentUser() async {
    final users = await callKW('res.users', 'search_read', [
      [['id', '=', uid]],
      ['id', 'name', 'partner_id', 'sale_team_id']
    ]);
    if (users != null && users.isNotEmpty) {
      return users[0];
    }
    throw Exception('Usuario no encontrado');
  }

  Future<bool> modelExists(String model) async {
    final count = await callKW('ir.model', 'search_count', [
      [
        ['model', '=', model],
      ],
    ]);
    return count is int && count > 0;
  }

  Future<bool> fieldExists(String model, String fieldName) async {
    final count = await callKW('ir.model.fields', 'search_count', [
      [
        ['model', '=', model],
        ['name', '=', fieldName],
      ],
    ]);
    return count is int && count > 0;
  }

  Future<bool> supportsSaleZone() async {
    _supportsSaleZone ??= await modelExists('sale.zone');
    return _supportsSaleZone!;
  }

  Future<bool> supportsSaleOrderZoneField() async {
    _supportsSaleOrderZoneField ??= await fieldExists('sale.order', 'zone_id');
    return _supportsSaleOrderZoneField!;
  }

  Future<List<dynamic>> getZonesForSalesperson(int salespersonId) async {
    if (!await supportsSaleZone()) {
      return [];
    }
    return await callKW('sale.zone', 'search_read', [
      [['salesperson_id', '=', salespersonId]],
      ['id', 'name', 'salesperson_id', 'customer_ids']
    ]);
  }

  Future<List<dynamic>> getProducts() async {
    return await callKW('product.product', 'search_read', [
      [['sale_ok', '=', true]],
      ['id', 'name', 'list_price', 'qty_available']
    ]);
  }

  Future<List<dynamic>> getCustomersForSalesperson(int salespersonId) async {
    final assignedCustomers = await callKW(
      'res.partner',
      'search_read',
      [
        [
          ['customer_rank', '>', 0],
          ['user_id', '=', salespersonId],
        ],
      ],
      kwargs: {
        'fields': ['id', 'name', 'user_id', 'customer_rank'],
        'limit': 200,
      },
    );

    if (assignedCustomers is List && assignedCustomers.isNotEmpty) {
      return assignedCustomers;
    }

    final customers = await callKW(
      'res.partner',
      'search_read',
      [
        [
          ['customer_rank', '>', 0],
        ],
      ],
      kwargs: {
        'fields': ['id', 'name', 'user_id', 'customer_rank'],
        'limit': 200,
      },
    );

    if (customers is List && customers.isNotEmpty) {
      return customers;
    }

    return await callKW(
      'res.partner',
      'search_read',
      [[]],
      kwargs: {
        'fields': ['id', 'name', 'user_id'],
        'limit': 200,
      },
    );
  }

  Future<List<dynamic>> getCustomersByIds(List<int> ids) async {
    return await callKW('res.partner', 'search_read', [
      [['id', 'in', ids]],
      ['id', 'name']
    ]);
  }

  Future<List<dynamic>> getRecentSaleOrders() async {
    return await callKW(
      'sale.order',
      'search_read',
      [[]],
      kwargs: {
        'fields': ['id', 'name', 'state', 'partner_id', 'amount_total', 'date_order', 'note'],
        'limit': 50,
        'order': 'id desc',
      },
    );
  }

  Future<List<dynamic>> getSaleOrderLines(int orderId) async {
    return await callKW(
      'sale.order.line',
      'search_read',
      [
        [
          ['order_id', '=', orderId],
        ],
      ],
      kwargs: {
        'fields': ['id', 'product_id', 'name', 'product_uom_qty', 'price_unit', 'price_subtotal'],
        'order': 'id asc',
      },
    );
  }

  Future<dynamic> createSaleOrder(Map<String, dynamic> orderData) async {
    return await callKW('sale.order', 'create', [orderData]);
  }
}
