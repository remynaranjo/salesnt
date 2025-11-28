import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import '../helpers/database_helper.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';

class SalesExportScreen extends StatefulWidget {
  const SalesExportScreen({super.key});

  @override
  State<SalesExportScreen> createState() => _SalesExportScreenState();
}

class _SalesExportScreenState extends State<SalesExportScreen> {
  final dbHelper = DatabaseHelper.instance;
  String? exportPath;
  bool _isExporting = false;
  DateTime? _startDate;
  DateTime? _endDate;

  Future<void> _selectDate(BuildContext context, bool isStart) async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: isStart ? (_startDate ?? now) : (_endDate ?? now),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (picked != null) {
      setState(() {
        if (isStart) {
          _startDate = picked;
        } else {
          _endDate = picked;
        }
      });
    }
  }

  Future<void> _exportSales({bool asPDF = false}) async {
    if (_startDate == null || _endDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor seleccione el rango de fechas')),
      );
      return;
    }

    setState(() => _isExporting = true);

    try {
      final sales = await dbHelper.getSalesByDateRange(_startDate!, _endDate!);
      if (sales.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No hay ventas en el rango seleccionado')),
        );
        setState(() => _isExporting = false);
        return;
      }

      if (asPDF) {
        await _generatePDFReport(sales);
      } else {
        final xmlData = await dbHelper.exportSalesToXMLRange(_startDate!, _endDate!);
        final dateFormat = DateFormat('yyyyMMdd');
        final today = dateFormat.format(DateTime.now());
        final directory = await getApplicationDocumentsDirectory();
        final path = '${directory.path}/sales_export_$today.xml';

        final file = File(path);
        await file.writeAsString(xmlData);

        setState(() {
          exportPath = path;
          _isExporting = false;
        });

        _showExportOptions(path);
      }
    } catch (e) {
      setState(() => _isExporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al exportar ventas: $e')),
      );
    }
  }

  Future<void> _generatePDFReport(List<Map<String, dynamic>> sales) async {
    final pdf = pw.Document();
    final dateFormat = DateFormat('dd/MM/yyyy');

    final logoPath = await dbHelper.getCompanyLogoPath();
    final company = await dbHelper.getCompanyInfo();

    final String companyName = (company?['name'] ?? 'Empresa').toString();
    final String? logo = logoPath != null && File(logoPath).existsSync() ? logoPath : null;

    final List<List<String>> tableData = [
      ['Producto', 'Cantidad', 'Unidad', 'Precio', 'Total', 'Stock', 'Vendedor', 'Pago']
    ];

    double totalGeneral = 0;

    for (final sale in sales) {
      final int saleId = (sale['id'] as int?) ?? 0;
      final List<Map<String, dynamic>> items = await dbHelper.getSaleItems(saleId);

      String vendedor = 'Desconocido';
      if (sale['userId'] != null) {
        final dbClient = await dbHelper.database;
        final userData = await dbClient.query('users', where: 'id = ?', whereArgs: [sale['userId']]);
        if (userData.isNotEmpty) {
          vendedor = (userData.first['username'] ?? 'Desconocido').toString();
        }
      }

      String paymentType = (sale['payment_type'] ?? 'Desconocido').toString();

      for (final item in items) {
        final String name = (item['product_name'] ?? 'Sin nombre').toString();
        final int quantity = int.tryParse(item['quantity'].toString()) ?? 0;
        final double price = double.tryParse(item['price'].toString()) ?? 0.0;
        final double total = price * quantity;
        final int stock = int.tryParse(item['stock']?.toString() ?? '0') ?? 0;

        String unitName = '—';
        if (item['unitId'] != null) {
          final dbClient = await dbHelper.database;
          final unitData = await dbClient.query('units', where: 'id = ?', whereArgs: [item['unitId']]);
          if (unitData.isNotEmpty) {
            unitName = (unitData.first['name'] ?? '—').toString();
          }
        }

        tableData.add([
          name,
          quantity.toString(),
          unitName,
          price.toStringAsFixed(2),
          total.toStringAsFixed(2),
          stock.toString(),
          vendedor,
          paymentType,
        ]);

        totalGeneral += total;
      }
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              if (logo != null)
                pw.Container(
                  width: 60,
                  height: 60,
                  child: pw.Image(pw.MemoryImage(File(logo).readAsBytesSync())),
                ),
              pw.Column(
                children: [
                  pw.Text(
                    companyName,
                    style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
                  ),
                  pw.SizedBox(height: 5),
                  pw.Text('Resumen de Ventas', style: pw.TextStyle(fontSize: 16)),
                  pw.Text(
                    _startDate == _endDate
                        ? 'Fecha: ${dateFormat.format(_startDate!)}'
                        : 'Desde ${dateFormat.format(_startDate!)} hasta ${dateFormat.format(_endDate!)}',
                    style: pw.TextStyle(fontSize: 12),
                  ),
                ],
              ),
              pw.SizedBox(width: 60),
            ],
          ),
          pw.SizedBox(height: 20),
          pw.Table.fromTextArray(
            headers: tableData.first,
            data: tableData.sublist(1),
            border: pw.TableBorder.all(color: PdfColors.grey),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellAlignment: pw.Alignment.centerLeft,
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
          ),
          pw.SizedBox(height: 20),
          pw.Container(
            alignment: pw.Alignment.centerRight,
            padding: const pw.EdgeInsets.all(8),
            color: PdfColors.lightBlue100,
            child: pw.Text(
              'Total General: \$${totalGeneral.toStringAsFixed(2)}',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    final dateFormatFile = DateFormat('yyyyMMdd_HHmmss');
    final fileName = 'sales_report_${dateFormatFile.format(DateTime.now())}.pdf';

    final directory = await getApplicationDocumentsDirectory();
    final path = '${directory.path}/$fileName';
    final file = File(path);
    await file.writeAsBytes(await pdf.save());

    setState(() {
      exportPath = path;
      _isExporting = false;
    });

    _showExportOptions(path);
  }

  Future<void> _showExportOptions(String path) async {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.folder, color: Colors.indigo),
              title: const Text('Archivo guardado en la carpeta de la app'),
              subtitle: Text(path, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            ListTile(
              leading: const Icon(Icons.share, color: Colors.teal),
              title: const Text('Compartir archivo'),
              onTap: () async {
                Navigator.pop(context);
                await Share.shareXFiles([XFile(path)], text: 'Reporte de ventas generado por SalesNT');
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy');

    return Scaffold(
      appBar: AppBar(title: const Text('Exportar Ventas')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'Exportar ventas en rango de fechas',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => _selectDate(context, true),
                    icon: const Icon(Icons.date_range),
                    label: Text(_startDate == null
                        ? 'Desde'
                        : 'Desde: ${dateFormat.format(_startDate!)}'),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _selectDate(context, false),
                    icon: const Icon(Icons.date_range),
                    label: Text(_endDate == null
                        ? 'Hasta'
                        : 'Hasta: ${dateFormat.format(_endDate!)}'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (_isExporting)
                const CircularProgressIndicator()
              else
                Column(
                  children: [
                    ElevatedButton.icon(
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Exportar XML'),
                      onPressed: () => _exportSales(asPDF: false),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.picture_as_pdf),
                      label: const Text('Generar PDF'),
                      onPressed: () => _exportSales(asPDF: true),
                    ),
                  ],
                ),
              if (exportPath != null) ...[
                const SizedBox(height: 24),
                Text('Archivo generado:\n$exportPath', textAlign: TextAlign.center),
              ],
            ],
          ),
        ),
      ),
    );
  }
}



