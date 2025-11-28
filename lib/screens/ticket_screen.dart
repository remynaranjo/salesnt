import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'dart:typed_data';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import '../helpers/database_helper.dart';

class TicketScreen extends StatefulWidget {
  final int saleId;
  final Map<String, dynamic>? businessInfo;

  const TicketScreen({
    super.key,
    required this.saleId,
    this.businessInfo,
  });

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  Map<String, dynamic>? _sale;
  List<Map<String, dynamic>> _items = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSaleData();
  }

  Future<void> _loadSaleData() async {
    final saleData =
    await DatabaseHelper.instance.getSaleByIdTicket(widget.saleId);

    if (saleData != null) {
      setState(() {
        _sale = saleData;
        _items = List<Map<String, dynamic>>.from(saleData['items'] ?? []);
        _isLoading = false;
      });
    } else {
      setState(() {
        _isLoading = false;
      });
    }
  }

  // 🔹 Generar PDF
  Future<Uint8List> _generatePdf() async {
    final pdf = pw.Document();

    final formattedDate = _sale?['date'] ?? '';

    pdf.addPage(
      pw.Page(
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Center(
                child: pw.Text(
                  widget.businessInfo?['name'] ?? 'Mi Negocio',
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.Center(
                  child: pw.Text(widget.businessInfo?['address'] ?? '')),
              pw.Center(child: pw.Text(widget.businessInfo?['phone'] ?? '')),
              pw.SizedBox(height: 5),
              pw.Center(child: pw.Text('Fecha: $formattedDate')),
              pw.Divider(),
              pw.Text('Productos:'),
              pw.SizedBox(height: 5),
              pw.Column(
                children: _items
                    .map(
                      (item) => pw.Row(
                    mainAxisAlignment:
                    pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Expanded(
                        child: pw.Text(item['name'] ?? ''),
                      ),
                      pw.Text(
                          '${item['quantity']} x \$${item['price']}'),
                      pw.Text(
                        '\$${(item['quantity'] * item['price']).toStringAsFixed(2)}',
                      ),
                    ],
                  ),
                )
                    .toList(),
              ),
              pw.Divider(),
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Text(
                  'TOTAL: \$${_sale?['total'].toStringAsFixed(2) ?? '0.00'}',
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              if (_sale?['payment_type'] == 'Transferencia')
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.SizedBox(height: 10),
                    pw.Text('💳 Pago por Transferencia'),
                    pw.Text('Nombre: ${_sale?['customerName'] ?? ''}'),
                    pw.Text('ID Transferencia: ${_sale?['transferId'] ?? ''}'),
                    pw.Text('Teléfono: ${_sale?['phone'] ?? ''}'),
                  ],
                ),
              pw.SizedBox(height: 10),
              pw.Center(
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: 'Venta ID: ${widget.saleId}',
                  width: 100,
                  height: 100,
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  // 🔹 Exportar PDF
  Future<void> _exportPdf() async {
    final pdfBytes = await _generatePdf();
    final directory = await getApplicationDocumentsDirectory();

    final result = await FilePicker.platform.getDirectoryPath();
    if (result != null) {
      final file = File('$result/ticket_venta_${widget.saleId}.pdf');
      await file.writeAsBytes(pdfBytes);
    } else {
      final file = File('${directory.path}/ticket_venta_${widget.saleId}.pdf');
      await file.writeAsBytes(pdfBytes);
    }
  }

  // 🔹 Imprimir ticket
  Future<void> _printTicket() async {
    final pdfBytes = await _generatePdf();
    await Printing.layoutPdf(onLayout: (_) async => pdfBytes);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_sale == null) {
      return const Scaffold(
        body: Center(child: Text('No se encontró la venta')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ticket de Venta'),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // 🔹 Encabezado del negocio
            Column(
              children: [
                Text(
                  widget.businessInfo?['name'] ?? 'Mi Negocio',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 20),
                ),
                Text(widget.businessInfo?['address'] ?? ''),
                Text(widget.businessInfo?['phone'] ?? ''),
                const SizedBox(height: 6),
                Text('Fecha: ${_sale?['date'] ?? ''}'),
              ],
            ),
            const Divider(),
            const SizedBox(height: 10),

            // 🔹 Productos vendidos
            Expanded(
              child: ListView.builder(
                itemCount: _items.length,
                itemBuilder: (context, index) {
                  final item = _items[index];
                  return ListTile(
                    dense: true,
                    title: Text(item['name'] ?? ''),
                    subtitle:
                    Text('${item['quantity']} x \$${item['price']}'),
                    trailing: Text(
                      '\$${(item['quantity'] * item['price']).toStringAsFixed(2)}',
                    ),
                  );
                },
              ),
            ),

            const Divider(),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'TOTAL: \$${_sale?['total'].toStringAsFixed(2) ?? '0.00'}',
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),

            // 🔹 Si fue transferencia, mostrar los datos
            if (_sale?['payment_type'] == 'Transferencia')
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 10),
                  const Text('💳 Pago por Transferencia:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  Text('Nombre: ${_sale?['customerName'] ?? ''}'),
                  Text('ID Transferencia: ${_sale?['transferId'] ?? ''}'),
                  Text('Teléfono: ${_sale?['phone'] ?? ''}'),
                ],
              ),

            const SizedBox(height: 15),

            // 🔹 Código QR
            QrImageView(
              data: widget.saleId.toString(),
              version: QrVersions.auto,
              size: 120,
              backgroundColor: Colors.white,
            ),

            const SizedBox(height: 20),

            // 🔹 Botones
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  onPressed: _printTicket,
                  icon: const Icon(Icons.print),
                  label: const Text('Imprimir'),
                ),
                ElevatedButton.icon(
                  onPressed: _exportPdf,
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('Exportar PDF'),
                ),
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                  label: const Text('Cerrar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
