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

class TransferSalesReportScreen extends StatefulWidget {
  const TransferSalesReportScreen({super.key});

  @override
  State<TransferSalesReportScreen> createState() =>
      _TransferSalesReportScreenState();
}

class _TransferSalesReportScreenState extends State<TransferSalesReportScreen> {
  DateTimeRange? _selectedDateRange;
  List<Map<String, dynamic>> salesData = [];
  double totalAmount = 0;
  double totalProfit = 0;

  @override
  void initState() {
    super.initState();
    _selectedDateRange = DateTimeRange(
      start: DateTime.now(),
      end: DateTime.now(),
    );
    _loadSales();
  }

  Future<void> _loadSales() async {
    if (_selectedDateRange == null) return;
    final data = await DatabaseHelper.instance.getSalesByPaymentType(
      'Transferencia',
      _selectedDateRange!.start,
      _selectedDateRange!.end,
    );

    double total = 0;
    double profit = 0;
    for (var item in data) {
      total += item['total'] ?? 0;
      profit += item['profit'] ?? 0;
    }

    setState(() {
      salesData = data;
      totalAmount = total;
      totalProfit = profit;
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
      setState(() {
        _selectedDateRange = picked;
      });
      _loadSales();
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
    ) ??
        false;
  }

  // ================= EXPORTAR CSV =================
  Future<String?> _exportCsv({String? toDir}) async {
    List<List<dynamic>> rows = [];

    // Encabezados generales
    rows.add([
      'ID Venta (Fecha)',
      'Categoría',
      'Producto',
      'Cantidad',
      'Precio',
      'Ganancia',
      'Total',
      'Persona',
      'Celular'
    ]);

    // Agrupar por ID de transferencia
    Map<String, List<Map<String, dynamic>>> groupedSales = {};
    for (var e in salesData) {
      final id = e['idTransferencia']?.toString() ?? 'Sin ID';
      if (!groupedSales.containsKey(id)) groupedSales[id] = [];
      groupedSales[id]!.add(e);
    }

    groupedSales.forEach((saleId, items) {
      double totalSale = 0;
      double totalProfitSale = 0;

      for (var e in items) {
        totalSale += e['total'] ?? 0;
        totalProfitSale += e['profit'] ?? 0;
        final dateStr = e['date'] != null
            ? DateFormat('yyyy-MM-dd').format(DateTime.parse(e['date']))
            : '';
        rows.add([
          '$saleId ($dateStr)',
          e['category'] ?? '',
          e['product'] ?? '',
          e['quantity'],
          e['price'].toStringAsFixed(2),
          e['profit'].toStringAsFixed(2),
          e['total'].toStringAsFixed(2),
          e['nombrePersona'] ?? '',
          e['phonePersona'] ?? '',
        ]);
      }

      // Totales por venta
      rows.add([
        '$saleId TOTAL',
        '',
        '',
        '',
        '',
        totalProfitSale.toStringAsFixed(2),
        totalSale.toStringAsFixed(2),
        '',
        ''
      ]);

      rows.add([]); // Línea en blanco entre ventas
    });

    // Totales generales
    rows.add([
      'GENERAL',
      'Total Ganancia',
      '',
      '',
      '',
      totalProfit.toStringAsFixed(2),
      'Total General',
      totalAmount.toStringAsFixed(2),
      ''
    ]);

    final csvStr = const ListToCsvConverter().convert(rows);

    final dir = toDir ?? await FilePicker.platform.getDirectoryPath();
    if (dir == null) return null;

    final path =
        '$dir/transfer_sales_report_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv';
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
            [XFile(path)], text: 'Reporte de ventas por Transferencia (CSV)');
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

    // Agrupar por ID de transferencia
    Map<String, List<Map<String, dynamic>>> groupedSales = {};
    for (var e in salesData) {
      final id = e['idTransferencia']?.toString() ?? 'Sin ID';
      if (!groupedSales.containsKey(id)) groupedSales[id] = [];
      groupedSales[id]!.add(e);
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) {
          List<pw.Widget> content = [
            pw.Text('Reporte de Ventas por Transferencia',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
          ];

          groupedSales.forEach((saleId, items) {
            double totalSale = 0;
            double totalProfitSale = 0;

            final dateStr = items.first['date'] != null
                ? DateFormat('yyyy-MM-dd')
                .format(DateTime.parse(items.first['date']))
                : '';

            content.add(
              pw.Text('Venta ID: $saleId ($dateStr)',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            );
            content.add(pw.SizedBox(height: 4));

            final tableData = items.map((e) {
              totalSale += e['total'] ?? 0;
              totalProfitSale += e['profit'] ?? 0;
              return [
                e['category'] ?? '',
                e['product'] ?? '',
                e['quantity'].toString(),
                e['price'].toStringAsFixed(2),
                e['profit'].toStringAsFixed(2),
                e['total'].toStringAsFixed(2),
              ];
            }).toList();

            content.add(
              pw.Table.fromTextArray(
                headers: ['Categoría','Producto','Cantidad','Precio','Ganancia','Total'],
                data: tableData,
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.grey),
                cellAlignment: pw.Alignment.centerLeft,
              ),
            );

            content.add(pw.SizedBox(height: 2));
            content.add(pw.Text('Total Ganancia: \$${totalProfitSale.toStringAsFixed(2)}'));
            content.add(pw.Text('Total Venta: \$${totalSale.toStringAsFixed(2)}'));
            content.add(pw.Divider(height: 10, thickness: 1));
          });

          // Totales generales
          content.add(pw.SizedBox(height: 10));
          content.add(pw.Text('Total General Ganancia: \$${totalProfit.toStringAsFixed(2)}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold)));
          content.add(pw.Text('Total General: \$${totalAmount.toStringAsFixed(2)}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold)));

          return content;
        },
      ),
    );

    final bytes = await pdf.save();
    final dir = toDir ?? await FilePicker.platform.getDirectoryPath();
    if (dir == null) return null;

    final path =
        '$dir/transfer_sales_report_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf';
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
        await Share.shareXFiles(
            [XFile(path)], text: 'Reporte de ventas por Transferencia (PDF)');
      }
    } else {
      final path = await _exportPdf();
      if (path != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Archivo guardado en: $path')));
      }
    }
  }

  // ==================== DataTable agrupado ====================
  List<DataRow> _buildGroupedRows() {
    Map<String, List<Map<String, dynamic>>> groupedSales = {};
    for (var e in salesData) {
      final id = e['idTransferencia']?.toString() ?? 'Sin ID';
      if (!groupedSales.containsKey(id)) groupedSales[id] = [];
      groupedSales[id]!.add(e);
    }

    List<DataRow> rows = [];
    groupedSales.forEach((saleId, items) {
      double totalSale = 0;
      double totalProfitSale = 0;

      final dateStr = items.first['date'] != null
          ? DateFormat('yyyy-MM-dd').format(DateTime.parse(items.first['date']))
          : '';

      // Fila de encabezado de la venta
      rows.add(DataRow(
        cells: [
          DataCell(Text('Venta ID: $saleId ($dateStr)',
              style: const TextStyle(fontWeight: FontWeight.bold))),
          const DataCell(Text('')),
          const DataCell(Text('')),
          const DataCell(Text('')),
          const DataCell(Text('')),
          const DataCell(Text('')),
          const DataCell(Text('')),
          const DataCell(Text('')),
          const DataCell(Text('')),
        ],
      ));

      for (var e in items) {
        totalSale += e['total'] ?? 0;
        totalProfitSale += e['profit'] ?? 0;

        rows.add(DataRow(cells: [
          DataCell(Text(e['category'] ?? '')),
          DataCell(Text(e['product'] ?? '')),
          DataCell(Text(e['quantity'].toString())),
          DataCell(Text(e['price'].toStringAsFixed(2))),
          DataCell(Text(e['profit'].toStringAsFixed(2))),
          DataCell(Text(e['total'].toStringAsFixed(2))),
          DataCell(Text('${e['idTransferencia']} ($dateStr)')),
          DataCell(Text(e['nombrePersona'] ?? '')),
          DataCell(Text(e['phonePersona'] ?? '')),
        ]));
      }

      // Fila de totales de la venta
      rows.add(DataRow(
        cells: [
          const DataCell(Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold))),
          const DataCell(Text('')),
          const DataCell(Text('')),
          const DataCell(Text('')),
          DataCell(Text(totalProfitSale.toStringAsFixed(2))),
          DataCell(Text(totalSale.toStringAsFixed(2))),
          const DataCell(Text('')),
          const DataCell(Text('')),
          const DataCell(Text('')),
        ],
      ));

      // Fila en blanco entre ventas
      rows.add(const DataRow(cells: [
        DataCell(Text('')),
        DataCell(Text('')),
        DataCell(Text('')),
        DataCell(Text('')),
        DataCell(Text('')),
        DataCell(Text('')),
        DataCell(Text('')),
        DataCell(Text('')),
        DataCell(Text('')),
      ]));
    });

    return rows;
  }

  // ==================== BUILD ====================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Reporte de Ventas por Transferencia"),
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
                    DataColumn(label: Text('Categoría')),
                    DataColumn(label: Text('Producto')),
                    DataColumn(label: Text('Cantidad')),
                    DataColumn(label: Text('Precio')),
                    DataColumn(label: Text('Ganancia')),
                    DataColumn(label: Text('Total')),
                    DataColumn(label: Text('ID Transf. (Fecha)')),
                    DataColumn(label: Text('Persona')),
                    DataColumn(label: Text('Celular')),
                  ],
                  rows: _buildGroupedRows(),
                ),
              ),
            ),
          ),
          const Divider(thickness: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Total Ganancia: \$${totalProfit.toStringAsFixed(2)}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text(
                  'Total General: \$${totalAmount.toStringAsFixed(2)}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ElevatedButton.icon(
                icon: const Icon(Icons.table_chart),
                label: const Text('Exportar CSV'),
                onPressed: salesData.isEmpty ? null : _handleCsvExport,
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('Exportar PDF'),
                onPressed: salesData.isEmpty ? null : _handlePdfExport,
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
