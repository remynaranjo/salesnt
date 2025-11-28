import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:share_plus/share_plus.dart';
import 'package:printing/printing.dart';

import '../../helpers/database_helper.dart';

class ProductAnalyticsReportScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  final Color color;
  const ProductAnalyticsReportScreen({super.key, required this.user, this.color = Colors.blueGrey});

  @override
  State<ProductAnalyticsReportScreen> createState() => _ProductAnalyticsReportScreenState();
}

class _ProductAnalyticsReportScreenState extends State<ProductAnalyticsReportScreen> {
  final dbHelper = DatabaseHelper.instance;

  DateTime _start = DateTime.now().subtract(const Duration(days: 29));
  DateTime _end = DateTime.now();

  bool _loading = true;

  List<Map<String, dynamic>> _topSold = [];
  List<Map<String, dynamic>> _topProfit = [];
  List<Map<String, dynamic>> _leastSold = [];
  List<Map<String, dynamic>> _leastProfit = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final startStr = DateTime(_start.year, _start.month, _start.day).toIso8601String();
      final endStr = DateTime(_end.year, _end.month, _end.day, 23, 59, 59).toIso8601String();

      final db = await dbHelper.database;

      // Top vendidos
      _topSold = await db.rawQuery('''
        SELECT p.name AS product, SUM(si.quantity) AS quantity, SUM(si.quantity*si.price) AS total_sale,
               SUM(si.quantity*(si.price - COALESCE(p.cost,0))) AS total_profit
        FROM sale_items si
        JOIN sales s ON si.saleId = s.id
        JOIN products p ON si.productId = p.id
        WHERE s.date BETWEEN ? AND ?
        GROUP BY si.productId
        ORDER BY quantity DESC
        LIMIT 10
      ''', [startStr, endStr]);

      // Top ganancias
      _topProfit = await db.rawQuery('''
        SELECT p.name AS product, SUM(si.quantity) AS quantity, SUM(si.quantity*si.price) AS total_sale,
               SUM(si.quantity*(si.price - COALESCE(p.cost,0))) AS total_profit
        FROM sale_items si
        JOIN sales s ON si.saleId = s.id
        JOIN products p ON si.productId = p.id
        WHERE s.date BETWEEN ? AND ?
        GROUP BY si.productId
        ORDER BY total_profit DESC
        LIMIT 10
      ''', [startStr, endStr]);

      // Menos vendidos
      _leastSold = await db.rawQuery('''
        SELECT p.name AS product, SUM(si.quantity) AS quantity, SUM(si.quantity*si.price) AS total_sale,
               SUM(si.quantity*(si.price - COALESCE(p.cost,0))) AS total_profit
        FROM sale_items si
        JOIN sales s ON si.saleId = s.id
        JOIN products p ON si.productId = p.id
        WHERE s.date BETWEEN ? AND ?
        GROUP BY si.productId
        ORDER BY quantity ASC
        LIMIT 10
      ''', [startStr, endStr]);

      // Menos ganancias
      _leastProfit = await db.rawQuery('''
        SELECT p.name AS product, SUM(si.quantity) AS quantity, SUM(si.quantity*si.price) AS total_sale,
               SUM(si.quantity*(si.price - COALESCE(p.cost,0))) AS total_profit
        FROM sale_items si
        JOIN sales s ON si.saleId = s.id
        JOIN products p ON si.productId = p.id
        WHERE s.date BETWEEN ? AND ?
        GROUP BY si.productId
        ORDER BY total_profit ASC
        LIMIT 10
      ''', [startStr, endStr]);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error cargando datos: $e')));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _start, end: _end),
    );
    if (picked != null) {
      setState(() {
        _start = picked.start;
        _end = picked.end;
      });
      await _loadData();
    }
  }

  Widget _buildTable(String title, List<Map<String, dynamic>> data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: MaterialStateProperty.resolveWith((states) => Colors.grey.shade300),
            columns: const [
              DataColumn(label: Text('Producto')),
              DataColumn(label: Text('Cantidad')),
              DataColumn(label: Text('Total Venta')),
              DataColumn(label: Text('Ganancia')),
            ],
            rows: data
                .map(
                  (item) => DataRow(cells: [
                DataCell(Text(item['product'].toString())),
                DataCell(Text(item['quantity'].toString())),
                DataCell(Text((item['total_sale'] ?? 0).toStringAsFixed(2))),
                DataCell(Text((item['total_profit'] ?? 0).toStringAsFixed(2))),
              ]),
            )
                .toList(),
          ),
        ),
      ],
    );
  }

  Future<String> _exportCsv() async {
    final allData = [
      ['Productos más vendidos'],
      ['Producto', 'Cantidad', 'Total Venta', 'Ganancia'],
      ..._topSold.map((e) => [e['product'], e['quantity'], e['total_sale'], e['total_profit']]),
      [],
      ['Productos con más ganancias'],
      ['Producto', 'Cantidad', 'Total Venta', 'Ganancia'],
      ..._topProfit.map((e) => [e['product'], e['quantity'], e['total_sale'], e['total_profit']]),
      [],
      ['Productos menos vendidos'],
      ['Producto', 'Cantidad', 'Total Venta', 'Ganancia'],
      ..._leastSold.map((e) => [e['product'], e['quantity'], e['total_sale'], e['total_profit']]),
      [],
      ['Productos con menos ganancias'],
      ['Producto', 'Cantidad', 'Total Venta', 'Ganancia'],
      ..._leastProfit.map((e) => [e['product'], e['quantity'], e['total_sale'], e['total_profit']]),
    ];

    final csvStr = allData.map((r) => r.map((v) => '"$v"').join(',')).join('\n');
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/product_report_${DateTime.now().millisecondsSinceEpoch}.csv';
    final file = File(path);
    await file.writeAsString(csvStr);
    return path;
  }

  Future<void> _exportPdf() async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        build: (context) {
          return [
            pw.Text('Reporte de estadísticas de ventas',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            for (var section in [
              ['Productos más vendidos', _topSold],
              ['Productos con más ganancias', _topProfit],
              ['Productos menos vendidos', _leastSold],
              ['Productos con menos ganancias', _leastProfit]
            ])
              pw.Column(children: [
                pw.Text(section[0] as String, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 4),
                pw.Table.fromTextArray(
                  headers: ['Producto', 'Cantidad', 'Total Venta', 'Ganancia'],
                  data: (section[1] as List<Map<String, dynamic>>)
                      .map((e) => [
                    e['product'],
                    e['quantity'],
                    (e['total_sale'] ?? 0).toStringAsFixed(2),
                    (e['total_profit'] ?? 0).toStringAsFixed(2)
                  ])
                      .toList(),
                  cellAlignment: pw.Alignment.centerLeft,
                  headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                  headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
                ),
                pw.SizedBox(height: 8),
              ]),
          ];
        },
      ),
    );

    final bytes = await pdf.save();
    await Printing.sharePdf(bytes: bytes, filename: 'product_report.pdf');
  }

  @override
  Widget build(BuildContext context) {
    final dateRangeStr =
        '${DateFormat('dd/MM/yyyy').format(_start)} - ${DateFormat('dd/MM/yyyy').format(_end)}';

    return Scaffold(
      appBar: AppBar(
        title: Text('Reporte de estadísticas de productos ($dateRangeStr)'),
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range),
            tooltip: 'Seleccionar rango de fechas',
            onPressed: _pickRange,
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
            _buildTable('Productos más vendidos', _topSold),
            _buildTable('Productos con más ganancias', _topProfit),
            _buildTable('Productos menos vendidos', _leastSold),
            _buildTable('Productos con menos ganancias', _leastProfit),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.table_chart, color: Colors.white),
                  label: const Text('Exportar CSV', style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: widget.color),
                  onPressed: _topSold.isEmpty
                      ? null
                      : () async {
                    final path = await _exportCsv();
                    await Share.shareXFiles([XFile(path)], text: 'Reporte de productos (CSV)');
                  },
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
                  label: const Text('Exportar PDF', style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                  onPressed: _topSold.isEmpty ? null : _exportPdf,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
