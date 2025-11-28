import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:share_plus/share_plus.dart';
import '../../helpers/database_helper.dart';
import 'package:file_picker/file_picker.dart';

class InventoryAdjustmentReportScreen extends StatefulWidget {
  const InventoryAdjustmentReportScreen({super.key});

  @override
  State<InventoryAdjustmentReportScreen> createState() =>
      _InventoryAdjustmentReportScreenState();
}

class _InventoryAdjustmentReportScreenState
    extends State<InventoryAdjustmentReportScreen> {
  final dbHelper = DatabaseHelper.instance;
  bool _loading = true;
  List<Map<String, dynamic>> _adjustments = [];
  DateTimeRange? _selectedRange;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);

    String? startDate;
    String? endDate;

    if (_selectedRange != null) {
      startDate = DateFormat('yyyy-MM-dd HH:mm:ss').format(_selectedRange!.start);
      // Incluir todo el día final
      endDate = DateFormat('yyyy-MM-dd HH:mm:ss')
          .format(_selectedRange!.end.add(const Duration(hours: 23, minutes: 59, seconds: 59)));
    }

    try {
      _adjustments = await dbHelper.getInventoryAdjustments(
        startDate: startDate,
        endDate: endDate,
      );

      // Formatear fechas a formato legible
      for (var a in _adjustments) {
        final raw = a['date']?.toString() ?? '';
        if (raw.isNotEmpty) {
          try {
            final parsed = DateTime.parse(raw).toLocal(); // convierte ISO a DateTime local
            a['date'] = DateFormat('dd/MM/yyyy HH:mm').format(parsed);
          } catch (_) {
            a['date'] = raw; // si falla, deja la original
          }
        }
      }
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error cargando datos: $e')));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _selectDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _selectedRange,
    );

    if (picked != null) {
      _selectedRange = picked;
      await _loadData();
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
          DataColumn(label: Text('Fecha')),
          DataColumn(label: Text('Producto')),
          DataColumn(label: Text('Usuario')),
          DataColumn(label: Text('Tipo Ajuste')),
          DataColumn(label: Text('Antes')),
          DataColumn(label: Text('Después')),
          DataColumn(label: Text('Dif')),
          DataColumn(label: Text('Causa')),
        ],
        rows: _adjustments.map((a) {
          final difference = (a['newStock'] ?? 0) - (a['oldStock'] ?? 0);
          return DataRow(
            cells: [
              DataCell(Text(a['date'] ?? '')),
              DataCell(Text(a['productName'] ?? '')),
              DataCell(Text(a['userName'] ?? '')),
              DataCell(Text(a['adjustmentTypeName'] ?? '')),
              DataCell(Text((a['oldStock'] ?? 0).toString())),
              DataCell(Text((a['newStock'] ?? 0).toString())),
              DataCell(Text(difference.toString())),
              DataCell(Text(a['reason'] ?? '')),
            ],
          );
        }).toList(),
      ),
    );
  }

  Future<bool?> _confirmSaveOrShare() async {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Exportar reporte'),
        content: const Text('¿Deseas guardar el archivo o compartirlo?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Guardar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Compartir'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportCsv() async {
    final choice = await _confirmSaveOrShare();
    if (choice == null) return;

    final allData = [
      ['Fecha', 'Producto', 'Usuario', 'Tipo Ajuste', 'Antes', 'Después', 'Dif', 'Causa'],
      ..._adjustments.map((a) {
        final difference = (a['newStock'] ?? 0) - (a['oldStock'] ?? 0);
        return [
          a['date'] ?? '',
          a['productName'] ?? '',
          a['userName'] ?? '',
          a['adjustmentTypeName'] ?? '',
          a['oldStock'] ?? 0,
          a['newStock'] ?? 0,
          difference,
          a['reason'] ?? '',
        ];
      })
    ];

    final csvStr = allData.map((r) => r.map((v) => '"$v"').join(',')).join('\n');

    if (choice) {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final file = File(
          '$dir/inventory_adjustments_${DateTime.now().millisecondsSinceEpoch}.csv');
      await file.writeAsString(csvStr);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('CSV guardado en: ${file.path}')),
      );
    } else {
      final tempDir = await getTemporaryDirectory();
      final file = File(
          '${tempDir.path}/inventory_adjustments_${DateTime.now().millisecondsSinceEpoch}.csv');
      await file.writeAsString(csvStr);
      await Share.shareXFiles([XFile(file.path)],
          text: 'Reporte Ajustes de Inventario (CSV)');
    }
  }

  Future<void> _exportPdf() async {
    final choice = await _confirmSaveOrShare();
    if (choice == null) return;

    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text('Reporte de Ajustes de Inventario',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 10),
          pw.Table.fromTextArray(
            headers: ['Fecha', 'Producto', 'Usuario', 'Tipo Ajuste', 'Antes', 'Después', 'Dif', 'Causa'],
            data: _adjustments.map((a) {
              final difference = (a['newStock'] ?? 0) - (a['oldStock'] ?? 0);
              return [
                a['date'] ?? '',
                a['productName'] ?? '',
                a['userName'] ?? '',
                a['adjustmentTypeName'] ?? '',
                (a['oldStock'] ?? 0).toString(),
                (a['newStock'] ?? 0).toString(),
                difference.toString(),
                a['reason'] ?? '',
              ];
            }).toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey700),
            cellAlignment: pw.Alignment.centerLeft,
            cellStyle: const pw.TextStyle(fontSize: 10),
            border: pw.TableBorder.all(color: PdfColors.grey),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();

    if (choice) {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final file = File(
          '$dir/inventory_adjustments_${DateTime.now().millisecondsSinceEpoch}.pdf');
      await file.writeAsBytes(bytes);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF guardado en: ${file.path}')),
      );
    } else {
      final tempDir = await getTemporaryDirectory();
      final file = File(
          '${tempDir.path}/inventory_adjustments_${DateTime.now().millisecondsSinceEpoch}.pdf');
      await file.writeAsBytes(bytes);
      await Share.shareXFiles([XFile(file.path)],
          text: 'Reporte Ajustes de Inventario (PDF)');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reporte Ajustes de Inventario'),
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range),
            tooltip: 'Seleccionar fechas',
            onPressed: _selectDateRange,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refrescar',
            onPressed: _loadData,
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
                  label: const Text('Exportar CSV',
                      style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueGrey,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _adjustments.isEmpty ? null : _exportCsv,
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
                  label: const Text('Exportar PDF',
                      style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _adjustments.isEmpty ? null : _exportPdf,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
