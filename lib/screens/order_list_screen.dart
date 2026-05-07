import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:odoo_handheld/screens/order_detail_screen.dart';
import 'package:odoo_handheld/services/auth_service.dart';
import 'package:odoo_handheld/services/odoo_service.dart';
import 'package:odoo_handheld/services/storage_service.dart';

class OrderListScreen extends StatefulWidget {
  final OdooService odoo;
  final AuthService authService;
  const OrderListScreen({super.key, required this.odoo, required this.authService});

  @override
  State<OrderListScreen> createState() => _OrderListScreenState();
}

class _OrderListScreenState extends State<OrderListScreen> {
  final _storage = StorageService();
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _remoteOrders = [];
  bool _loading = true;

  IconData _remoteStatusIcon(String state) {
    switch (state) {
      case 'sale':
      case 'done':
        return Icons.check_circle;
      case 'cancel':
        return Icons.cancel;
      default:
        return Icons.pending;
    }
  }

  Color _remoteStatusColor(String state) {
    switch (state) {
      case 'sale':
      case 'done':
        return Colors.green;
      case 'cancel':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  String _remoteStatusLabel(String state) {
    switch (state) {
      case 'draft':
        return 'Borrador';
      case 'sent':
        return 'Cotización enviada';
      case 'sale':
        return 'Orden confirmada';
      case 'done':
        return 'Bloqueada';
      case 'cancel':
        return 'Cancelada';
      default:
        return state;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() => _loading = true);
    try {
      final db = await _storage.db;
      final appUserName = widget.authService.currentAppUserName ?? '';
      final orders = await db.query(
        'pending_orders',
        where: 'app_user_name = ?',
        whereArgs: [appUserName],
        orderBy: 'date DESC',
      );
      List<Map<String, dynamic>> remoteOrders = [];
      try {
        final result = await widget.odoo.getRecentSaleOrders();
        remoteOrders = result
            .cast<Map<String, dynamic>>()
            .where((order) {
              final note = (order['note'] == false ? '' : (order['note'] ?? '')).toString();
              return appUserName.isNotEmpty && note.contains(appUserName);
            })
            .toList();
      } catch (_) {
        // Si Odoo no responde, se muestran solo las órdenes locales.
      }
      setState(() {
        _orders = orders;
        _remoteOrders = remoteOrders;
      });
    } catch (_) {
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _deleteOrder(int id) async {
    final db = await _storage.db;
    await db.delete('pending_orders', where: 'id = ?', whereArgs: [id]);
    _loadOrders();
  }

  @override
  Widget build(BuildContext context) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mis órdenes')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
          : _orders.isEmpty && _remoteOrders.isEmpty
               ? const Center(child: Text('No hay órdenes registradas'))
               : ListView(
                   padding: const EdgeInsets.all(16),
                    children: [
                      if (_remoteOrders.isNotEmpty) ...[
                        const Text('Órdenes en Odoo', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                        const SizedBox(height: 10),
                         ..._remoteOrders.map((order) {
                          final state = (order['state'] ?? '').toString();
                          final date = DateFormat('dd/MM/yyyy HH:mm').format(
                            DateTime.parse((order['date_order'] as String).replaceFirst(' ', 'T')),
                          );
                          final partner = order['partner_id'] is List && (order['partner_id'] as List).length > 1
                              ? order['partner_id'][1]
                              : 'Cliente';
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Card(
                              child: ListTile(
                                contentPadding: const EdgeInsets.all(16),
                                leading: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: _remoteStatusColor(state).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Icon(_remoteStatusIcon(state), color: _remoteStatusColor(state)),
                                ),
                                title: Text('${order['name']} - \$${order['amount_total']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text('$partner\n$date\nEstado: ${_remoteStatusLabel(state)}'),
                                ),
                                trailing: const Icon(Icons.chevron_right_rounded),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => OrderDetailScreen(
                                      odoo: widget.odoo,
                                      order: order,
                                      isRemote: true,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                         }),
                      ],
                      if (_orders.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const Text('Órdenes locales', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                        const SizedBox(height: 10),
                        ..._orders.map((order) {
                          final date = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse(order['date'] as String));
                           return Padding(
                             padding: const EdgeInsets.only(bottom: 12),
                             child: Card(
                               child: ListTile(
                                 contentPadding: const EdgeInsets.all(16),
                                 leading: Container(
                                   padding: const EdgeInsets.all(12),
                                   decoration: BoxDecoration(
                                     color: (order['status'] == 'synced' ? Colors.green : Colors.orange).withValues(alpha: 0.12),
                                     borderRadius: BorderRadius.circular(18),
                                   ),
                                   child: Icon(
                                     order['status'] == 'synced' ? Icons.check_circle : Icons.pending,
                                     color: order['status'] == 'synced' ? Colors.green : Colors.orange,
                                   ),
                                 ),
                                 title: Text('Orden local #${order['id']} - \$${order['total']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                 subtitle: Padding(
                                   padding: const EdgeInsets.only(top: 8),
                                   child: Text('$date\nEstado: ${order['status']}'),
                                 ),
                                 onTap: () => Navigator.push(
                                   context,
                                   MaterialPageRoute(
                                     builder: (_) => OrderDetailScreen(
                                       odoo: widget.odoo,
                                       order: order,
                                       isRemote: false,
                                     ),
                                   ),
                                 ),
                                 trailing: order['status'] == 'synced'
                                     ? IconButton(
                                         icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                                         onPressed: () => _deleteOrder(order['id'] as int),
                                       )
                                     : const Icon(Icons.chevron_right_rounded),
                               ),
                             ),
                           );
                        }),
                      ],
                    ],
                 ),
     );
  }
}
