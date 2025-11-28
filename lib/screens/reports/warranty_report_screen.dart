import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:csv/csv.dart';
import '../../helpers/database_helper.dart';

class WarrantyReportScreen extends StatefulWidget {
  const WarrantyReportScreen({super.key});

  @override
  State<WarrantyReportScreen> createState() => _WarrantyReportScreenState();
}

class _WarrantyReportScreenState extends State<WarrantyReportScreen> {
  DateTimeRange? _selectedDateRange;
  List<Map<String, dynamic>> warrantyData = [];

  @override
  void initState() {
    super.initState();
    _selectedDateRange = DateTimeRange(
      start: DateTime.now(),
      end: DateTime.now(),
    );
    _loadWarranty();
  }

  Future<void> _loadWarranty() async {
    if (_selectedDateRange == null) return;

    // Trae todas las garantías entre las fechas seleccionadas
    final data = await DatabaseHelper.instance.getWarrantyByDateRange(
      _selectedDateRange!.start,
      _selectedDateRange!.end,
    );

    setState(() {
      warrantyData = data;
    });
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _selectedDateRange,
    );
    if (picked != null) {
      setState(() => _selectedDateRange = picked);
      _loadWarranty();
    }
  }

  Future<bool> _confirmShare() async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Compartir archivo'),
        content: const Text('¿Deseas compartir el archivo o solo guardarlo?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Guardar')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Compartir')),
        ],
      ),
    ) ?? false;
  }

  // ================= EXPORTAR CSV =================
  Future<String?> _exportCsv({String? toDir}) async {
    List<List<dynamic>> rows = [];

    rows.add([
      'ID Garantía',
      'Fecha',
      'Producto',
      'Tipo Garantía',
      'Carné de identidad',
      'Cliente',
      'Teléfono'
    ]);

    for (var e in warrantyData) {
      final dateStr = e['date'] != null
          ? DateFormat('yyyy-MM-dd').format(DateTime.parse(e['date']))
          : '';
      rows.add([
        e['id'] ?? '',
        dateStr,
        e['productName'] ?? '',
        e['warrantyType'] ?? '',
        e['customerCI'] ?? '',
        e['customerName'] ?? '',
        e['customerPhone'] ?? ''
      ]);
    }

    final csvStr = const ListToCsvConverter().convert(rows);

    final dir = toDir ?? await FilePicker.platform.getDirectoryPath();
    if (dir == null) return null;

    final path =
        '$dir/warranty_report_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv';
    final file = File(path);
    await file.writeAsString(csvStr);
    return path;
  }

  Future<void> _handleCsvExport() async {
    final share = await _confirmShare();
    if (share) {
      final tempDir = await getTemporaryDirectory();
      final path = await _exportCsv(toDir: tempDir.path);
      if (path != null) {
        await Share.shareXFiles(
            [XFile(path)], text: 'Reporte de Garantías (CSV)');
      }
    } else {
      final path = await _exportCsv();
      if (path != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Archivo guardado en: $path')));
      }
    }
  }

  // ================= EXPORTAR PDF =================
  Future<String?> _exportPdf({String? toDir}) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) {
          List<pw.Widget> content = [
            pw.Text('Reporte de Garantías',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
          ];

          final tableData = warrantyData.map((e) {
            final dateStr = e['date'] != null
                ? DateFormat('yyyy-MM-dd').format(DateTime.parse(e['date']))
                : '';
            return [
              e['id'] ?? '',
              dateStr,
              e['productName'] ?? '',
              e['warrantyType'] ?? '',
              e['customerCI'] ?? '',
              e['customerName'] ?? '',
              e['customerPhone'] ?? ''
            ];
          }).toList();

          content.add(
            pw.Table.fromTextArray(
              headers: ['ID', 'Fecha', 'Producto', 'Tipo Garantía', 'Carné de identidad', 'Cliente', 'Teléfono'],
              data: tableData,
              headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey),
              cellAlignment: pw.Alignment.centerLeft,
            ),
          );

          return content;
        },
      ),
    );

    final bytes = await pdf.save();
    final dir = toDir ?? await FilePicker.platform.getDirectoryPath();
    if (dir == null) return null;

    final path =
        '$dir/warranty_report_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf';
    final file = File(path);
    await file.writeAsBytes(bytes);
    return path;
  }

  Future<void> _handlePdfExport() async {
    final share = await _confirmShare();
    if (share) {
      final tempDir = await getTemporaryDirectory();
      final path = await _exportPdf(toDir: tempDir.path);
      if (path != null) {
        await Share.shareXFiles([XFile(path)], text: 'Reporte de Garantías (PDF)');
      }
    } else {
      final path = await _exportPdf();
      if (path != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Archivo guardado en: $path')));
      }
    }
  }

  // ==================== DataTable ====================
  List<DataRow> _buildRows() {
    return warrantyData.map((e) {
      final dateStr = e['date'] != null
          ? DateFormat('yyyy-MM-dd').format(DateTime.parse(e['date']))
          : '';
      return DataRow(cells: [
        DataCell(Text(e['id']?.toString() ?? '')),
        DataCell(Text(dateStr)),
        DataCell(Text(e['productName'] ?? '')),
        DataCell(Text(e['warrantyType'] ?? '')),
        DataCell(Text(e['customerCI'] ?? '')),
        DataCell(Text(e['customerName'] ?? '')),
        DataCell(Text(e['customerPhone'] ?? '')),
      ]);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Reporte de Garantías"),
        actions: [
          IconButton(onPressed: _pickDateRange, icon: const Icon(Icons.date_range))
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SingleChildScrollView(
                child: DataTable(
                  headingRowColor: MaterialStateProperty.all(Colors.grey[300]),
                  columns: const [
                    DataColumn(label: Text('ID')),
                    DataColumn(label: Text('Fecha')),
                    DataColumn(label: Text('Producto')),
                    DataColumn(label: Text('Tipo Garantía')),
                    DataColumn(label: Text('Carné de identidad')),
                    DataColumn(label: Text('Cliente')),
                    DataColumn(label: Text('Teléfono')),
                  ],
                  rows: _buildRows(),
                ),
              ),
            ),
          ),
          const Divider(thickness: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ElevatedButton.icon(
                icon: const Icon(Icons.table_chart),
                label: const Text('Exportar CSV'),
                onPressed: warrantyData.isEmpty ? null : _handleCsvExport,
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('Exportar PDF'),
                onPressed: warrantyData.isEmpty ? null : _handlePdfExport,
              ),
              const SizedBox(width: 16),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
