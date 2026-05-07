import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:odoo_handheld/services/auth_service.dart';
import 'package:odoo_handheld/services/odoo_service.dart';
import 'package:odoo_handheld/services/storage_service.dart';
import 'package:odoo_handheld/utils/receipt_generator.dart';

class OrderFormScreen extends StatefulWidget {
  final OdooService odoo;
  final AuthService authService;
  const OrderFormScreen({super.key, required this.odoo, required this.authService});

  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  final _storage = StorageService();
  final _productSearchController = TextEditingController();
  List<Map<String, dynamic>> _zones = [];
  int? _selectedZoneId;
  List<Map<String, dynamic>> _zoneCustomers = [];
  int? _selectedCustomerId;
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _filteredProducts = [];
  final _orderLines = <Map<String, dynamic>>[];
  double _total = 0;
  bool _loading = false;
  bool _hideOutOfStock = false;

  bool _hasConnection(dynamic connectivityResult) {
    if (connectivityResult is List<ConnectivityResult>) {
      return connectivityResult.any((result) => result != ConnectivityResult.none);
    }
    return connectivityResult != ConnectivityResult.none;
  }

  @override
  void initState() {
    super.initState();
    _loadZones();
    _loadProducts();
    _productSearchController.addListener(_filterProducts);
  }

  @override
  void dispose() {
    _productSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadZones() async {
    final zones = await _storage.getZones();
    setState(() {
      _zones = zones;
      if (_selectedZone != null && !_zones.any((zone) => zone['id'] == _selectedZoneId)) {
        _selectedZoneId = null;
      }
    });
  }

  Future<void> _loadProducts() async {
    final db = await _storage.db;
    final products = await db.query('cached_products');
    setState(() {
      _products = products;
      _filteredProducts = products;
    });
  }

  void _filterProducts() {
    final query = _productSearchController.text.trim().toLowerCase();
    setState(() {
      _filteredProducts = _products.where((product) {
        final name = (product['name'] ?? '').toString().toLowerCase();
        final matchesQuery = query.isEmpty || name.contains(query);
        final matchesStock = !_hideOutOfStock || _remainingStock(product) > 0;
        return matchesQuery && matchesStock;
      }).toList();
    });
  }

  Future<void> _selectZone(Map<String, dynamic> zone) async {
    setState(() {
      _selectedZoneId = zone['id'] as int;
      _selectedCustomerId = null;
    });
    final customers = await _storage.getCustomersByZone(zone['id']);
    setState(() {
      _zoneCustomers = customers;
      if (_selectedCustomer != null && !_zoneCustomers.any((customer) => customer['id'] == _selectedCustomerId)) {
        _selectedCustomerId = null;
      }
    });
  }

  void _addProduct(Map<String, dynamic> product, int qty) {
    setState(() {
      _orderLines.add({
        'product_id': product['id'],
        'product_name': product['name'],
        'qty': qty,
        'price_unit': product['price'],
      });
      _total += product['price'] * qty;
    });
  }

  double _productStock(Map<String, dynamic> product) {
    final stock = product['stock'];
    if (stock is num) {
      return stock.toDouble();
    }
    return double.tryParse(stock.toString()) ?? 0;
  }

  int _orderedQuantity(int productId) {
    return _orderLines
        .where((line) => line['product_id'] == productId)
        .fold<int>(0, (sum, line) => sum + ((line['qty'] as num).toInt()));
  }

  int _remainingStock(Map<String, dynamic> product) {
    final totalStock = _productStock(product).floor();
    final orderedQty = _orderedQuantity(product['id'] as int);
    final remaining = totalStock - orderedQty;
    return remaining > 0 ? remaining : 0;
  }

  Future<void> _showAddProductDialog(Map<String, dynamic> product) async {
    final remainingStock = _remainingStock(product);
    if (remainingStock <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sin existencia disponible para ${product['name']}')),
      );
      return;
    }

    int quantity = 1;
    final added = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(product['name'].toString()),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Precio: \$${product['price']}'),
                  const SizedBox(height: 8),
                  Text('Existencia disponible: $remainingStock'),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: quantity > 1
                            ? () => setDialogState(() => quantity--)
                            : null,
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Text(
                        quantity.toString(),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        onPressed: quantity < remainingStock
                            ? () => setDialogState(() => quantity++)
                            : null,
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                  if (quantity >= remainingStock)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('Cantidad maxima alcanzada', style: TextStyle(color: Colors.orange)),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Agregar'),
                ),
              ],
            );
          },
        );
      },
    );

    if (added == true) {
      if (quantity > remainingStock) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('La cantidad excede la existencia disponible de ${product['name']}')),
        );
        return;
      }
      _addProduct(product, quantity);
    }
  }

  void _removeLine(int index) {
    setState(() {
      _total -= _orderLines[index]['price_unit'] * _orderLines[index]['qty'];
      _orderLines.removeAt(index);
    });
  }

  Map<String, dynamic>? get _selectedZone {
    for (final zone in _zones) {
      if (zone['id'] == _selectedZoneId) {
        return zone;
      }
    }
    return null;
  }

  Map<String, dynamic>? get _selectedCustomer {
    for (final customer in _zoneCustomers) {
      if (customer['id'] == _selectedCustomerId) {
        return customer;
      }
    }
    return null;
  }

  String? _validateOrderStock() {
    for (final line in _orderLines) {
      final productId = line['product_id'] as int;
      final product = _products.cast<Map<String, dynamic>?>().firstWhere(
            (item) => item?['id'] == productId,
            orElse: () => null,
          );
      if (product == null) {
        return 'No se encontro el producto ${line['product_name']} para validar existencia';
      }

      final requestedQty = (line['qty'] as num).toInt();
      final availableStock = _productStock(product).floor();
      if (requestedQty > availableStock) {
        return 'La cantidad de ${line['product_name']} excede la existencia disponible ($availableStock)';
      }
    }

    return null;
  }

  Future<void> _submitOrder() async {
    if (_selectedCustomer == null || _orderLines.isEmpty || _selectedZone == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Completa todos los campos')));
      return;
    }

    final stockError = _validateOrderStock();
    if (stockError != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(stockError)));
      return;
    }

    setState(() => _loading = true);
    try {
      final now = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());
      final appUserName = widget.authService.currentAppUserName ?? 'Vendedor sin nombre';
      final zoneName = (_selectedZone!['name'] ?? '').toString();
      final orderNote = _buildOrderNote(appUserName, zoneName);
      final connectivity = await Connectivity().checkConnectivity();

      if (_hasConnection(connectivity)) {
        final supportsZoneField = await widget.odoo.supportsSaleOrderZoneField();
        final orderLines = _orderLines.map((line) => [0, 0, {
          'product_id': line['product_id'],
          'product_uom_qty': line['qty'],
          'price_unit': line['price_unit'],
        }]).toList();

        final orderPayload = <String, dynamic>{
          'partner_id': _selectedCustomer!['id'],
          'order_line': orderLines,
          'note': orderNote,
        };
        if (supportsZoneField && _selectedZone!['id'] != 0) {
          orderPayload['zone_id'] = _selectedZone!['id'];
        }

        final result = await widget.odoo.createSaleOrder(orderPayload);

        final orderNumber = 'OD${result is Map ? result['id'] ?? result : result}';
        final pdf = await ReceiptGenerator.generate(
          orderNumber: orderNumber.toString(),
          date: now,
          customerName: _selectedCustomer!['name'],
          lines: _orderLines,
          total: _total,
          zoneName: _selectedZone!['name'],
          sellerName: appUserName,
        );
        await ReceiptGenerator.printOrShare(pdf);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Orden creada y sincronizada')));
      } else {
        await _storage.savePendingOrder({
          'customer_id': _selectedCustomer!['id'],
          'order_lines': jsonEncode(_orderLines.map((line) => {
            'product_id': line['product_id'],
            'product_uom_qty': line['qty'],
            'price_unit': line['price_unit'],
          }).toList()),
          'total': _total,
          'date': now,
          'status': 'pending',
          'zone_id': _selectedZone!['id'],
          'app_user_name': appUserName,
          'note': orderNote,
        });

        final pdf = await ReceiptGenerator.generate(
          orderNumber: 'LOCAL-${DateTime.now().millisecondsSinceEpoch}',
          date: now,
          customerName: _selectedCustomer!['name'],
          lines: _orderLines,
          total: _total,
          zoneName: _selectedZone!['name'],
          sellerName: appUserName,
        );
        await ReceiptGenerator.printOrShare(pdf);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Orden guardada offline')));
      }
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  String _buildOrderNote(String appUserName, String zoneName) {
    final normalizedUser = appUserName.trim().isEmpty ? 'Vendedor sin nombre' : appUserName.trim();
    final normalizedZone = zoneName.trim().isEmpty ? 'Sin zona' : zoneName.trim();
    return 'Orden generada desde la app handheld por: $normalizedUser | Zona: $normalizedZone';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva Orden')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16),
              child: ListView(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Cliente y zona', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                          const SizedBox(height: 14),
                          DropdownButton<int>(
                             isExpanded: true,
                             value: _selectedZoneId,
                             hint: const Text('Selecciona zona'),
                             items: _zones.map((zone) => DropdownMenuItem(
                               value: zone['id'] as int,
                               child: Text(zone['name']),
                             )).toList(),
                             onChanged: (zoneId) {
                               if (zoneId == null) return;
                               final zone = _zones.firstWhere((item) => item['id'] == zoneId);
                               _selectZone(zone);
                             },
                           ),
                           const SizedBox(height: 16),
                           DropdownButton<int>(
                             isExpanded: true,
                             value: _selectedCustomerId,
                             hint: const Text('Selecciona cliente'),
                             items: _zoneCustomers.map((customer) => DropdownMenuItem(
                               value: customer['id'] as int,
                               child: Text(customer['name']),
                             )).toList(),
                             onChanged: (customerId) => setState(() => _selectedCustomerId = customerId),
                           ),
                         ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Productos', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _productSearchController,
                            decoration: const InputDecoration(
                              labelText: 'Buscar producto',
                              prefixIcon: Icon(Icons.search),
                            ),
                          ),
                          const SizedBox(height: 12),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Ocultar productos agotados'),
                            value: _hideOutOfStock,
                            onChanged: (value) {
                              setState(() => _hideOutOfStock = value);
                              _filterProducts();
                            },
                          ),
                          ..._filteredProducts.map((p) => ListTile(
                             contentPadding: EdgeInsets.zero,
                             title: Row(
                               children: [
                                 Expanded(
                                   child: Text(
                                     p['name'],
                                     style: TextStyle(
                                       color: _remainingStock(p) > 0 ? null : Colors.red,
                                       fontWeight: _remainingStock(p) > 0 ? null : FontWeight.bold,
                                     ),
                                   ),
                                 ),
                                 if (_remainingStock(p) <= 0)
                                   Container(
                                     padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                     decoration: BoxDecoration(
                                       color: Colors.red.shade100,
                                       borderRadius: BorderRadius.circular(12),
                                     ),
                                     child: Text(
                                       'Agotado',
                                       style: TextStyle(
                                         color: Colors.red.shade800,
                                         fontSize: 12,
                                         fontWeight: FontWeight.bold,
                                       ),
                                     ),
                                   ),
                               ],
                             ),
                            subtitle: Text(
                              '\$${p['price']} | Existencia: ${_remainingStock(p)}',
                              style: TextStyle(color: _remainingStock(p) > 0 ? null : Colors.red),
                            ),
                            trailing: IconButton(
                              icon: Icon(
                                Icons.add_circle_rounded,
                                color: _remainingStock(p) > 0 ? const Color(0xFF5B3DF5) : Colors.grey,
                              ),
                              onPressed: _remainingStock(p) > 0 ? () => _showAddProductDialog(p) : null,
                            ),
                          )),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Resumen de la orden', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                          const SizedBox(height: 14),
                          if (_orderLines.isEmpty)
                            Text('Todavía no agregas productos.', style: TextStyle(color: Colors.grey.shade600))
                          else
                            ..._orderLines.asMap().entries.map((entry) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text('${entry.value['product_name']} x ${entry.value['qty']}'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('\$${(entry.value['price_unit'] * entry.value['qty']).toStringAsFixed(2)}'),
                                  IconButton(
                                    icon: const Icon(Icons.delete, color: Colors.red),
                                    onPressed: () => _removeLine(entry.key),
                                  ),
                                ],
                              ),
                            )),
                          const SizedBox(height: 8),
                          Text('Total: \$${_total.toStringAsFixed(2)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(onPressed: _submitOrder, child: const Text('Generar Orden y Recibo')),
                  ),
                ],
              ),
            ),
    );
  }
}
