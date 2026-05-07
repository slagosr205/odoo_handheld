import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:odoo_handheld/services/auth_service.dart';
import 'package:odoo_handheld/services/odoo_service.dart';
import 'package:odoo_handheld/screens/order_form_screen.dart';
import 'package:odoo_handheld/screens/order_list_screen.dart';
import 'package:odoo_handheld/screens/login_screen.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:odoo_handheld/services/storage_service.dart';

class HomeScreen extends StatefulWidget {
  final OdooService odoo;
  final AuthService authService;
  const HomeScreen({super.key, required this.odoo, required this.authService});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isOnline = true;
  String _userName = '';

  bool _hasConnection(dynamic connectivityResult) {
    if (connectivityResult is List<ConnectivityResult>) {
      return connectivityResult.any((result) => result != ConnectivityResult.none);
    }
    return connectivityResult != ConnectivityResult.none;
  }

  @override
  void initState() {
    super.initState();
    _loadUserName();
    _checkConnectivity();
    Connectivity().onConnectivityChanged.listen((result) {
      setState(() => _isOnline = _hasConnection(result));
      if (_isOnline) {
        _syncPendingOrders();
        _syncZones();
      }
    });
  }

  Future<void> _loadUserName() async {
    final appUserName = widget.authService.currentAppUserName;
    if (appUserName != null && appUserName.isNotEmpty) {
      setState(() => _userName = appUserName);
    }
  }

  Future<void> _checkConnectivity() async {
    final result = await Connectivity().checkConnectivity();
    setState(() => _isOnline = _hasConnection(result));
    if (_isOnline) {
      _syncPendingOrders();
      _syncZones();
    }
  }

  Future<void> _syncZones() async {
    try {
      final user = await widget.odoo.getCurrentUser();
      final products = await widget.odoo.getProducts();
      await StorageService().saveProducts(products.cast<Map<String, dynamic>>());

      if (await widget.odoo.supportsSaleZone()) {
        final zones = await widget.odoo.getZonesForSalesperson(user['id']);
        await StorageService().saveZones(zones.cast<Map<String, dynamic>>());

        for (final zone in zones) {
          if (zone['customer_ids'] != null && (zone['customer_ids'] as List).isNotEmpty) {
            final customerIds = (zone['customer_ids'] as List)
                .map((e) => e is List ? e[0] : e)
                .toList()
                .cast<int>();
            final customers = await widget.odoo.getCustomersByIds(customerIds);
            await StorageService().saveCustomers(
              customers.cast<Map<String, dynamic>>(),
              zone['id'],
            );
          }
        }
      } else {
        final customers = await widget.odoo.getCustomersForSalesperson(user['id']);
        await StorageService().saveZones([
          {
            'id': 0,
            'name': 'Todos los clientes',
            'salesperson_id': user['id'],
            'customer_ids': customers.map((customer) => customer['id']).toList(),
          },
        ]);
        await StorageService().saveCustomers(
          customers.cast<Map<String, dynamic>>(),
          0,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Zonas sincronizadas')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo sincronizar las zonas')));
    }
  }

  Future<void> _syncPendingOrders() async {
    final storage = StorageService();
    final pending = await storage.getPendingOrders();
    final supportsZoneField = await widget.odoo.supportsSaleOrderZoneField();
    for (final order in pending) {
      try {
        final payload = {
          'partner_id': order['customer_id'],
          'order_line': (jsonDecode(order['order_lines']) as List).map((line) => [0, 0, line]).toList(),
          'note': order['note'] ?? _buildOrderNote(order['app_user_name'] as String?, order['zone_id']),
        };
        if (supportsZoneField && order['zone_id'] != null && order['zone_id'] != 0) {
          payload['zone_id'] = order['zone_id'];
        }
        await widget.odoo.createSaleOrder({
          ...payload,
        });
        await storage.updateOrderStatus(order['id'], 'synced');
      } catch (_) {
        // Se mantiene pendiente para el próximo intento de sincronización.
      }
    }
    if (!mounted) return;
    if (pending.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Órdenes sincronizadas')));
    }
  }

  Future<void> _logout() async {
    await widget.authService.logout();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => LoginScreen(authService: widget.authService)),
    );
  }

  String _buildOrderNote(String? appUserName, Object? zoneId) {
    final sellerName = (appUserName != null && appUserName.trim().isNotEmpty)
        ? appUserName.trim()
        : 'Vendedor sin nombre';
    final zoneLabel = zoneId == null || zoneId == 0 ? 'Todos los clientes' : 'Zona ID: $zoneId';
    return 'Orden generada desde la app handheld por: $sellerName | Zona: $zoneLabel';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Panel de ventas'),
        actions: [
          Chip(
            label: Text(_isOnline ? 'En línea' : 'Offline'),
            avatar: Icon(
              _isOnline ? Icons.wifi_rounded : Icons.wifi_off_rounded,
              color: _isOnline ? Colors.green : Colors.red,
              size: 18,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
            tooltip: 'Cerrar sesión',
          ),
        ],
      ),
      drawer: Drawer(
        child: Container(
          color: const Color(0xFFF5F7FB),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF5B3DF5), Color(0xFF8B5CF6)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CircleAvatar(
                      radius: 26,
                      backgroundColor: Colors.white24,
                      child: Icon(Icons.person_rounded, size: 28, color: Colors.white),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _userName.isNotEmpty ? _userName : 'Usuario',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Panel comercial conectado a Odoo',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.home_rounded),
                      title: const Text('Inicio'),
                      onTap: () => Navigator.pop(context),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.sync_rounded),
                      title: const Text('Sincronizar zonas'),
                      onTap: () {
                        Navigator.pop(context);
                        _syncPendingOrders();
                        _syncZones();
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.logout_rounded, color: Colors.red),
                      title: const Text('Cerrar sesión', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
                      onTap: () {
                        Navigator.pop(context);
                        _logout();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF5B3DF5), Color(0xFF7C4DFF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hola, ${_userName.isNotEmpty ? _userName : 'vendedor'}',
                  style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Gestiona pedidos, consulta existencias y sincroniza ventas.',
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, height: 1.2),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _statPill(Icons.shopping_bag_outlined, 'Ventas rápidas'),
                    _statPill(Icons.inventory_2_outlined, 'Stock visible'),
                    _statPill(Icons.sync_rounded, 'Sincronización'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Acciones', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.08,
            children: [
              _menuCard(Icons.add_shopping_cart_rounded, 'Nueva Orden', 'Crea una venta con cliente y stock', const Color(0xFFEDE9FE), () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OrderFormScreen(
                      odoo: widget.odoo,
                      authService: widget.authService,
                    ),
                  ),
                );
              }),
              _menuCard(Icons.receipt_long_rounded, 'Órdenes', 'Revisa detalle y estado de tus ventas', const Color(0xFFDCFCE7), () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OrderListScreen(
                      odoo: widget.odoo,
                      authService: widget.authService,
                    ),
                  ),
                );
              }),
              _menuCard(Icons.sync_rounded, 'Sincronizar', 'Actualiza zonas, clientes y productos', const Color(0xFFFFF4DE), () {
                _syncPendingOrders();
                _syncZones();
              }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statPill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _menuCard(IconData icon, String title, String subtitle, Color tone, VoidCallback onTap) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: tone,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(24),
                  topRight: Radius.circular(24),
                ),
              ),
              child: Icon(icon, size: 34, color: const Color(0xFF1F2937)),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 8),
                  Text(subtitle, style: TextStyle(color: Colors.grey.shade600, height: 1.3)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
