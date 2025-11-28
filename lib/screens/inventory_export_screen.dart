import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:csv/csv.dart';
import 'package:android_path_provider/android_path_provider.dart';
import '../helpers/database_helper.dart';

class InventoryReportScreen extends StatefulWidget {
  final String currentUser;
  const InventoryReportScreen({Key? key, required this.currentUser}) : super(key: key);

  @override
  State<InventoryReportScreen> createState() => _InventoryReportScreenState();
}

class _InventoryReportScreenState extends State<InventoryReportScreen> {
  final dbHelper = DatabaseHelper.instance;
  List<Map<String, dynamic>> _inventoryData = [];
  Map<String, dynamic>? _businessInfo;
  bool _isLoading = true;
  String? exportPath;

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

  // Obtener la carpeta /storage/emulated/0/Android/media/com.ancSoft.salesnt/Reportes
  Future<Directory> _getReportsDirectory() async {
    // Esta ruta es fija en Android 11+
    final dir = Directory('/storage/emulated/0/Android/media/com.ancSoft.salesnt/Reportes');

    if (!(await dir.exists())) {
      await dir.create(recursive: true);
    }

    return dir;
  }


  // Exportar PDF
  Future<void> _exportToPDF() async {
    try {
      final pdf = pw.Document();
      final dateStr = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
      final businessName = _businessInfo?['name'] ?? 'Mi Negocio';
      final logoPath = _businessInfo?['logoPath'];
      final user = widget.currentUser;

      pw.ImageProvider? logo;
      if (logoPath != null && File(logoPath).existsSync()) {
        logo = pw.MemoryImage(File(logoPath).readAsBytesSync());
      }

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          build: (context) => [
            if (logo != null) pw.Center(child: pw.Image(logo, width: 80, height: 80)),
            pw.SizedBox(height: 8),
            pw.Center(
              child: pw.Text(
                businessName,
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.Center(child: pw.Text('Reporte de Inventario', style: pw.TextStyle(fontSize: 14))),
            pw.SizedBox(height: 6),
            pw.Text('Fecha de exportación: $dateStr'),
            pw.Text('Exportado por: $user'),
            pw.SizedBox(height: 12),
            pw.Table.fromTextArray(
              headers: ['Categoría','Producto','Código Barra','Unidad de medida','Costo','Precio','Stock'],
              data: _inventoryData.map((e) => [
                e['category_name'] ?? '',
                e['product_name'] ?? '',
                e['barcode'] ?? '',
                e['unit_name'] ?? '',
                e['cost'].toString(),
                e['price'].toString(),
                e['stock'].toString(),
              ]).toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              cellAlignment: pw.Alignment.centerLeft,
              border: pw.TableBorder.all(width: 0.5),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            ),
          ],
        ),
      );

      final dir = await _getReportsDirectory();
      if (dir == null) throw 'No se pudo acceder a la carpeta Reportes';
      final filePath = '${dir.path}/reporte_inventario_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = File(filePath);
      await file.writeAsBytes(await pdf.save());

      setState(() => exportPath = filePath);
      await Share.shareXFiles([XFile(filePath)], text: 'Reporte de inventario');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF exportado en: $filePath')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al exportar PDF: $e')),
      );
    }
  }

  // Exportar CSV
  Future<void> _exportToCSV() async {
    try {
      final dateStr = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
      final businessName = _businessInfo?['name'] ?? 'Mi Negocio';
      final user = widget.currentUser;

      final List<List<dynamic>> rows = [
        [businessName],
        ['Reporte de Inventario'],
        ['Fecha de exportación:', dateStr],
        ['Exportado por:', user],
        [],
        ['Categoría','Producto','Código Barra','Unidad de medida','Costo','Precio','Stock'],
      ];

      for (var item in _inventoryData) {
        rows.add([
          item['category_name'] ?? '',
          item['product_name'] ?? '',
          item['barcode'] ?? '',
          item['unit_name'] ?? '',
          item['cost'],
          item['price'],
          item['stock'],
        ]);
      }

      final csvData = const ListToCsvConverter().convert(rows);
      final dir = await _getReportsDirectory();
      if (dir == null) throw 'No se pudo acceder a la carpeta Reportes';
      final filePath = '${dir.path}/reporte_inventario_${DateTime.now().millisecondsSinceEpoch}.csv';
      final file = File(filePath);
      await file.writeAsString(csvData);

      setState(() => exportPath = filePath);
      await Share.shareXFiles([XFile(filePath)], text: 'Reporte de inventario');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('CSV exportado en: $filePath')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al exportar CSV: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reporte de Inventario'),
        actions: [
          IconButton(icon: const Icon(Icons.picture_as_pdf), onPressed: _exportToPDF),
          IconButton(icon: const Icon(Icons.table_chart), onPressed: _exportToCSV),
        ],
      ),
      body: _inventoryData.isEmpty
          ? const Center(child: Text('No hay datos de inventario.'))
          : SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('Categoría')),
            DataColumn(label: Text('Producto')),
            DataColumn(label: Text('Código Barra')),
            DataColumn(label: Text('Unidad de medida')),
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
            DataCell(Text(item['cost'].toString())),
            DataCell(Text(item['price'].toString())),
            DataCell(Text(item['stock'].toString())),
          ]))
              .toList(),
        ),
      ),
    );
  }
}


