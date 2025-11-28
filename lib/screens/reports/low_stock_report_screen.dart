import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:share_plus/share_plus.dart';
import '../../helpers/database_helper.dart';
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';

class LowStockReportScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  final int threshold; // límite para considerar bajo stock
  const LowStockReportScreen({super.key, required this.user, this.threshold = 10});

  @override
  State<LowStockReportScreen> createState() => _LowStockReportScreenState();
}

class _LowStockReportScreenState extends State<LowStockReportScreen> {
  final dbHelper = DatabaseHelper.instance;
  bool _loading = true;
  List<Map<String, dynamic>> _lowStockProducts = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final db = await dbHelper.database;
      _lowStockProducts = await db.rawQuery('''
        SELECT name, stock, price, (stock*price) AS inventory_value
        FROM products
        WHERE stock <= ?
        ORDER BY stock ASC
      ''', [widget.threshold]);
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error cargando datos: $e')));
    } finally {
      setState(() => _loading = false);
    }
  }

  Widget _buildTable() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 40,
        headingTextStyle: const TextStyle(
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
        headingRowColor: MaterialStateProperty.resolveWith(
              (states) => Colors.grey[700],
        ),
        columns: const [
          DataColumn(label: Text('Producto')),
          DataColumn(label: Text('Stock Actual')),
          DataColumn(label: Text('Precio')),
          DataColumn(label: Text('Valor en Inventario')),
        ],
        rows: _lowStockProducts.map((item) {
          final stock = item['stock'] ?? 0;
          return DataRow(
            cells: [
              DataCell(Text(item['name'])),
              DataCell(Text(stock.toString())),
              DataCell(Text((item['price'] ?? 0.0).toStringAsFixed(2))),
              DataCell(Text((item['inventory_value'] ?? 0.0).toStringAsFixed(2))),
            ],
            color: MaterialStateProperty.resolveWith(
                    (states) => stock <= widget.threshold / 2 ? Colors.red[100] : null),
          );
        }).toList(),
      ),
    );
  }

  Future<bool> _confirmShare() async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Compartir archivo'),
        content: const Text(
            '¿Deseas compartir el archivo o solo guardarlo?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Guardar')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Compartir')),
        ],
      ),
    ) ??
        false;
  }

  Future<String?> _exportCsv({String? toDir}) async {
    final allData = [
      ['Producto', 'Stock Actual', 'Precio', 'Valor en Inventario'],
      ..._lowStockProducts.map((e) => [
        e['name'],
        e['stock'],
        e['price'],
        e['inventory_value']
      ])
    ];
    final csvStr = allData.map((r) => r.map((v) => '"$v"').join(',')).join('\n');

    final dir = toDir ?? await FilePicker.platform.getDirectoryPath();
    if (dir == null) return null;

    final path =
        '$dir/low_stock_report_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv';
    final file = File(path);
    await file.writeAsString(csvStr);
    return path;
  }

  Future<String?> _exportPdf({String? toDir}) async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) {
          return [
            pw.Text('Reporte productos bajos en stock',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            pw.Table.fromTextArray(
              headers: ['Producto', 'Stock Actual', 'Precio', 'Valor en Inventario'],
              data: _lowStockProducts.map((e) => [
                e['name'],
                e['stock'],
                (e['price'] ?? 0.0).toStringAsFixed(2),
                (e['inventory_value'] ?? 0.0).toStringAsFixed(2)
              ]).toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey700),
              cellStyle: const pw.TextStyle(fontSize: 10),
            ),
          ];
        },
      ),
    );

    final bytes = await pdf.save();

    final dir = toDir ?? await FilePicker.platform.getDirectoryPath();
    if (dir == null) return null;

    final path =
        '$dir/low_stock_report_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf';
    final file = File(path);
    await file.writeAsBytes(bytes);
    return path;
  }

  Future<void> _handleCsvExport() async {
    final share = await _confirmShare();
    if (share) {
      // Compartir
      final tempDir = await getTemporaryDirectory();
      final path = await _exportCsv(toDir: tempDir.path);
      if (path != null) await Share.shareXFiles([XFile(path)], text: 'Reporte productos bajos en stock (CSV)');
    } else {
      // Guardar
      final path = await _exportCsv();
      if (path != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Archivo guardado en: $path')));
    }
  }

  Future<void> _handlePdfExport() async {
    final share = await _confirmShare();
    if (share) {
      // Compartir
      final tempDir = await getTemporaryDirectory();
      final path = await _exportPdf(toDir: tempDir.path);
      if (path != null) await Share.shareXFiles([XFile(path)], text: 'Reporte productos bajos en stock (PDF)');
    } else {
      // Guardar
      final path = await _exportPdf();
      if (path != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Archivo guardado en: $path')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reporte productos bajos en stock'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
            tooltip: 'Refrescar',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            _buildTable(),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.table_chart, color: Colors.white),
                  label: const Text(
                    'Exportar CSV',
                    style: TextStyle(color: Colors.white),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueGrey,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _lowStockProducts.isEmpty ? null : _handleCsvExport,
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
                  label: const Text(
                    'Exportar PDF',
                    style: TextStyle(color: Colors.white),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _lowStockProducts.isEmpty ? null : _handlePdfExport,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

