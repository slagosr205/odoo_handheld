import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

class ReceiptGenerator {
  static Future<pw.Document> generate({
    required String orderNumber,
    required String date,
    required String customerName,
    required List<Map<String, dynamic>> lines,
    required double total,
    required String zoneName,
    required String sellerName,
    String companyName = 'Mi Empresa',
  }) async {
    final pdf = pw.Document();
    final formatter = DateFormat('dd/MM/yyyy HH:mm', 'es_ES');

    pdf.addPage(pw.Page(
      pageFormat: const PdfPageFormat(80 * PdfPageFormat.mm, 200 * PdfPageFormat.mm),
      build: (context) => pw.Padding(
        padding: const pw.EdgeInsets.all(8),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Center(
              child: pw.Text(
                companyName,
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Center(
              child: pw.Text(
                'RECIBO DE ORDEN DE VENTA',
                style: const pw.TextStyle(fontSize: 12),
              ),
            ),
            pw.Divider(thickness: 1),
            pw.Text('Orden: $orderNumber'),
            pw.Text('Fecha: ${formatter.format(DateTime.parse(date))}'),
            pw.Text('Vendedor: $sellerName'),
            pw.Text('Zona: $zoneName'),
            pw.Text('Cliente: $customerName'),
            pw.Divider(thickness: 1),
            ...lines.map((line) => pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Text('${line['product_name']} x ${line['qty']}'),
                ),
                pw.Text('\$${(line['price_unit'] * line['qty']).toStringAsFixed(2)}'),
              ],
            )),
            pw.Divider(thickness: 1),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('TOTAL:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.Text('\$${total.toStringAsFixed(2)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              ],
            ),
            pw.SizedBox(height: 16),
            pw.Center(
              child: pw.Text(
                'Documento de soporte - No válido como factura fiscal',
                style: const pw.TextStyle(fontSize: 8),
              ),
            ),
          ],
        ),
      ),
    ));
    return pdf;
  }

  static Future<void> printOrShare(pw.Document pdf) async {
    await Printing.sharePdf(bytes: await pdf.save(), filename: 'recibo_orden.pdf');
  }
}
