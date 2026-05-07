import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:odoo_handheld/services/odoo_service.dart';

class OrderDetailScreen extends StatelessWidget {
  final OdooService odoo;
  final Map<String, dynamic> order;
  final bool isRemote;

  const OrderDetailScreen({
    super.key,
    required this.odoo,
    required this.order,
    required this.isRemote,
  });

  String _statusLabel(String state) {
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
      case 'pending':
        return 'Pendiente';
      case 'synced':
        return 'Sincronizada';
      default:
        return state;
    }
  }

  String _formatDate(String value, {bool remote = false}) {
    final parsed = remote ? DateTime.parse(value.replaceFirst(' ', 'T')) : DateTime.parse(value);
    return DateFormat('dd/MM/yyyy HH:mm').format(parsed);
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 110, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _localLines() {
    final rawLines = jsonDecode(order['order_lines'] as String) as List;
    return rawLines.map((line) => Map<String, dynamic>.from(line as Map)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final title = isRemote ? (order['name']?.toString() ?? 'Orden') : 'Orden local #${order['id']}';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: isRemote ? _buildRemoteDetail() : _buildLocalDetail(),
    );
  }

  Widget _buildRemoteDetail() {
    final partner = order['partner_id'] is List && (order['partner_id'] as List).length > 1
        ? order['partner_id'][1].toString()
        : 'Cliente';
    final note = (order['note'] == false ? '' : (order['note'] ?? '')).toString();

    return FutureBuilder<List<dynamic>>(
      future: odoo.getSaleOrderLines(order['id'] as int),
      builder: (context, snapshot) {
        final lines = snapshot.data?.cast<Map<String, dynamic>>() ?? [];

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
            _infoRow('Estado', _statusLabel((order['state'] ?? '').toString())),
            _infoRow('Cliente', partner),
            _infoRow('Fecha', _formatDate(order['date_order'] as String, remote: true)),
            _infoRow('Total', '\$${order['amount_total']}'),
            if (note.trim().isNotEmpty) _infoRow('Comentario', note.replaceAll(RegExp(r'<[^>]*>'), '')),
                  ],
                ),
              ),
            ),
            _sectionTitle('Productos'),
            if (snapshot.connectionState == ConnectionState.waiting)
              const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
            else if (lines.isEmpty)
              const Text('No hay líneas registradas')
            else
              ...lines.map((line) {
                final productName = line['product_id'] is List && (line['product_id'] as List).length > 1
                    ? line['product_id'][1].toString()
                    : (line['name'] ?? 'Producto').toString();
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    title: Text(productName),
                    subtitle: Text('Cantidad: ${line['product_uom_qty']} | Precio: \$${line['price_unit']}'),
                    trailing: Text('\$${line['price_subtotal']}'),
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  Widget _buildLocalDetail() {
    final lines = _localLines();
    final note = (order['note'] ?? '').toString();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
        _infoRow('Estado', _statusLabel((order['status'] ?? '').toString())),
        _infoRow('Fecha', _formatDate(order['date'] as String)),
        _infoRow('Total', '\$${order['total']}'),
        if (note.trim().isNotEmpty) _infoRow('Comentario', note),
              ],
            ),
          ),
        ),
        _sectionTitle('Productos'),
        if (lines.isEmpty)
          const Text('No hay líneas registradas')
        else
          ...lines.map((line) => Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.all(16),
                  title: Text((line['product_name'] ?? 'Producto').toString()),
                  subtitle: Text('Cantidad: ${line['product_uom_qty'] ?? line['qty']} | Precio: \$${line['price_unit']}'),
                  trailing: Text(
                    '\$${(((line['product_uom_qty'] ?? line['qty']) as num) * ((line['price_unit']) as num)).toStringAsFixed(2)}',
                  ),
                ),
              )),
      ],
    );
  }
}
