// lib/screens/inventory_export_screen.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:csv/csv.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:file_picker/file_picker.dart';
import '../helpers/database_helper.dart';

class InventoryExportScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const InventoryExportScreen({Key? key, required this.user}) : super(key: key);

  @override
  State<InventoryExportScreen> createState() => _InventoryExportScreenState();
}

class _InventoryExportScreenState extends State<InventoryExportScreen> {
  final dbHelper = DatabaseHelper.instance;
  List<Map<String, dynamic>> _inventoryData = [];
  Map<String, dynamic>? _businessInfo;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final data = await dbHelper.getInventoryReportData();
    final business = await dbHelper.getBusinessInfo();
    setState(() {
      _inventoryData = data;
      _businessInfo = business;
      _isLoading = false;
    });
  }

  // Mostrar opciones: guardar o compartir
  Future<void> _showExportOptions(Future<String> Function(String?) exportFunc, String fileType) async {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.save),
              title: const Text('Guardar'),
              onTap: () async {
                Navigator.pop(context);
                final outputDir = await FilePicker.platform.getDirectoryPath();
                if (outputDir == null) return; // usuario canceló

                final path = await exportFunc(outputDir);
                if (path.isEmpty) return;

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$fileType guardado en: $path')),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('Compartir'),
              onTap: () async {
                Navigator.pop(context);
                final path = await exportFunc(null);
                if (path.isNotEmpty) {
                  Share.shareXFiles([XFile(path)], text: 'Reporte de inventario');
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<String> _exportToCSV(String? customDir) async {
    if (_inventoryData.isEmpty) return '';
    try {
      final dateStr = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
      final businessName = _businessInfo?['name'] ?? 'Mi Negocio';
      final user = widget.user['username'] ?? widget.user.toString();

      final List<List<dynamic>> rows = [
        [businessName],
        ['Reporte de Inventario'],
        ['Fecha de exportación:', dateStr],
        ['Exportado por:', user],
        [],
        ['Categoría', 'Producto', 'Código Barra', 'Unidad de medida', 'Costo', 'Precio', 'Stock'],
      ];

      for (var item in _inventoryData) {
        rows.add([
          item['category_name'] ?? '',
          item['product_name'] ?? '',
          item['barcode'] ?? '',
          item['unit_name'] ?? '',
          item['cost'] ?? 0,
          item['price'] ?? 0,
          item['stock'] ?? 0,
        ]);
      }

      final csvData = const ListToCsvConverter().convert(rows);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'reporte_inventario_$stamp.csv';
      final dir = customDir ?? (await getApplicationDocumentsDirectory()).path;
      final path = '$dir/$fileName';
      final file = File(path);
      await file.writeAsString(csvData);

      return path;
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error exportando CSV: $e')),
      );
      return '';
    }
  }

  Future<String> _exportToPDF(String? customDir) async {
    if (_inventoryData.isEmpty) return '';
    try {
      final pdf = pw.Document();
      final dateStr = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
      final businessName = _businessInfo?['name'] ?? 'Mi Negocio';
      final logoPath = _businessInfo?['logoPath'] as String?;

      pw.MemoryImage? logo;
      if (logoPath != null && File(logoPath).existsSync()) {
        logo = pw.MemoryImage(File(logoPath).readAsBytesSync());
      }

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          build: (context) => [
            if (logo != null)
              pw.Center(child: pw.Image(logo, width: 80, height: 80)),
            pw.SizedBox(height: 8),
            pw.Center(
              child: pw.Text(businessName,
                  style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            ),
            pw.Center(
              child: pw.Text('Reporte de Inventario', style: pw.TextStyle(fontSize: 14)),
            ),
            pw.SizedBox(height: 6),
            pw.Text('Fecha de exportación: $dateStr'),
            pw.SizedBox(height: 12),
            pw.Table.fromTextArray(
              headers: ['Categoría', 'Producto', 'Código Barra', 'Unidad', 'Costo', 'Precio', 'Stock'],
              data: _inventoryData
                  .map((e) => [
                e['category_name'] ?? '',
                e['product_name'] ?? '',
                e['barcode'] ?? '',
                e['unit_name'] ?? '',
                (e['cost'] ?? 0).toString(),
                (e['price'] ?? 0).toString(),
                (e['stock'] ?? 0).toString(),
              ])
                  .toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              border: pw.TableBorder.all(width: 0.5),
              cellAlignment: pw.Alignment.centerLeft,
            ),
          ],
        ),
      );

      final bytes = await pdf.save();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'reporte_inventario_$stamp.pdf';
      final dir = customDir ?? (await getApplicationDocumentsDirectory()).path;
      final path = '$dir/$fileName';
      final file = File(path);
      await file.writeAsBytes(bytes);

      return path;
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error exportando PDF: $e')),
      );
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(title: const Text('Reporte de Inventario')),
      body: Column(
        children: [
          Expanded(
            child: _inventoryData.isEmpty
                ? const Center(child: Text('No hay datos de inventario'))
                : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Categoría')),
                  DataColumn(label: Text('Producto')),
                  DataColumn(label: Text('Código Barra')),
                  DataColumn(label: Text('Unidad')),
                  DataColumn(label: Text('Costo')),
                  DataColumn(label: Text('Precio')),
                  DataColumn(label: Text('Stock')),
                ],
                rows: _inventoryData
                    .map((item) => DataRow(cells: [
                  DataCell(Text(item['category_name'] ?? '')),
                  DataCell(Text(item['product_name'] ?? '')),
                  DataCell(Text(item['barcode'] ?? '')),
                  DataCell(Text(item['unit_name'] ?? '')),
                  DataCell(Text((item['cost'] ?? 0).toString())),
                  DataCell(Text((item['price'] ?? 0).toString())),
                  DataCell(Text((item['stock'] ?? 0).toString())),
                ]))
                    .toList(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: _inventoryData.isEmpty
                      ? null
                      : () => _showExportOptions(_exportToCSV, 'CSV'),
                  icon: const Icon(Icons.table_chart, color: Colors.white),
                  label: const Text('Exportar CSV', style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.blueGrey),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _inventoryData.isEmpty
                      ? null
                      : () => _showExportOptions(_exportToPDF, 'PDF'),
                  icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
                  label: const Text('Exportar PDF', style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

