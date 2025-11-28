import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';

import '../../helpers/database_helper.dart';

class WeekdaySalesReportScreen extends StatefulWidget {
  const WeekdaySalesReportScreen({super.key});

  @override
  State<WeekdaySalesReportScreen> createState() =>
      _WeekdaySalesReportScreenState();
}

class _WeekdaySalesReportScreenState extends State<WeekdaySalesReportScreen> {
  DateTime _start = DateTime.now().subtract(const Duration(days: 29));
  DateTime _end = DateTime.now();

  bool _loading = true;

  Map<String, dynamic>? _mostDay; // Día que más vende
  Map<String, dynamic>? _leastDay; // Día que menos vende
  List<Map<String, dynamic>> _mostDayProducts = [];
  List<Map<String, dynamic>> _leastDayProducts = [];
  List<Map<String, dynamic>> _mostDayLeastProducts = [];
  List<Map<String, dynamic>> _leastDayLeastProducts = [];

  final dbHelper = DatabaseHelper.instance;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final db = await dbHelper.database;
      final startStr = DateTime(_start.year, _start.month, _start.day).toIso8601String();
      final endStr = DateTime(_end.year, _end.month, _end.day, 23, 59, 59).toIso8601String();

      // Obtenemos total de ventas por día de la semana
      final daysSales = await db.rawQuery('''
        SELECT strftime('%w', date) AS weekday, SUM(total) AS total_sales
        FROM sales
        WHERE date BETWEEN ? AND ?
        GROUP BY weekday
      ''', [startStr, endStr]);

      if (daysSales.isEmpty) {
        setState(() => _loading = false);
        return;
      }

      daysSales.sort((a, b) => (b['total_sales'] as num).compareTo(a['total_sales'] as num));
      _mostDay = daysSales.first;
      _leastDay = daysSales.last;

      // Productos más vendidos del día que más vende
      _mostDayProducts = await _getProductsByWeekday(_mostDay!['weekday'], startStr, endStr, true);
      // Productos más vendidos del día que menos vende
      _leastDayProducts = await _getProductsByWeekday(_leastDay!['weekday'], startStr, endStr, true);
      // Productos menos vendidos del día que más vende
      _mostDayLeastProducts = await _getProductsByWeekday(_mostDay!['weekday'], startStr, endStr, false);
      // Productos menos vendidos del día que menos vende
      _leastDayLeastProducts = await _getProductsByWeekday(_leastDay!['weekday'], startStr, endStr, false);

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error cargando datos: $e')));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<List<Map<String, dynamic>>> _getProductsByWeekday(String weekday, String startStr, String endStr, bool most) async {
    final db = await dbHelper.database;
    final order = most ? 'DESC' : 'ASC';
    return await db.rawQuery('''
      SELECT p.categoryId AS categoryId, c.name AS category, p.name AS product, SUM(si.quantity) AS quantity,
             SUM(si.quantity * si.price) AS total_sale,
             SUM(si.quantity * (si.price - COALESCE(p.cost,0))) AS profit
      FROM sale_items si
      JOIN sales s ON si.saleId = s.id
      JOIN products p ON si.productId = p.id
      LEFT JOIN categories c ON p.categoryId = c.id
      WHERE strftime('%w', s.date) = ? AND s.date BETWEEN ? AND ?
      GROUP BY si.productId
      ORDER BY quantity $order
      LIMIT 10
    ''', [weekday, startStr, endStr]);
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

  String _weekdayName(String w) {
    switch (w) {
      case '0': return 'Domingo';
      case '1': return 'Lunes';
      case '2': return 'Martes';
      case '3': return 'Miércoles';
      case '4': return 'Jueves';
      case '5': return 'Viernes';
      case '6': return 'Sábado';
      default: return '';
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
            headingRowColor: MaterialStateProperty.all(Colors.grey[300]),
            columns: const [
              DataColumn(label: Text('Categoría')),
              DataColumn(label: Text('Producto')),
              DataColumn(label: Text('Cantidad')),
              DataColumn(label: Text('Precio Venta')),
              DataColumn(label: Text('Ganancia')),
            ],
            rows: data.map((item) {
              return DataRow(cells: [
                DataCell(Text(item['category'] ?? '')),
                DataCell(Text(item['product'] ?? '')),
                DataCell(Text(item['quantity'].toString())),
                DataCell(Text((item['total_sale'] ?? 0).toStringAsFixed(2))),
                DataCell(Text((item['profit'] ?? 0).toStringAsFixed(2))),
              ]);
            }).toList(),
          ),
        ),
      ],
    );
  }

  Future<String> _generateCsvContent() async {
    List<List<dynamic>> rows = [];

    void addSection(String title, List<Map<String, dynamic>> data) {
      rows.add([title]);
      rows.add(['Categoría','Producto','Cantidad','Precio Venta','Ganancia']);
      for (var e in data) {
        rows.add([
          e['category'] ?? '',
          e['product'] ?? '',
          e['quantity'],
          (e['total_sale'] ?? 0).toStringAsFixed(2),
          (e['profit'] ?? 0).toStringAsFixed(2),
        ]);
      }
      rows.add([]);
    }

    addSection('Día de la semana que más vende: ${_weekdayName(_mostDay!['weekday'])}', _mostDayProducts);
    addSection('Día de la semana que menos vende: ${_weekdayName(_leastDay!['weekday'])}', _leastDayProducts);
    addSection('Productos menos vendidos del día que más vende', _mostDayLeastProducts);
    addSection('Productos menos vendidos del día que menos vende', _leastDayLeastProducts);

    return rows.map((r) => r.map((v) => '"$v"').join(',')).join('\n');
  }

  Future<void> _exportCsv() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Exportar CSV'),
        content: const Text('¿Deseas guardar el archivo o compartirlo?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'guardar'), child: const Text('Guardar')),
          TextButton(onPressed: () => Navigator.pop(context, 'compartir'), child: const Text('Compartir')),
        ],
      ),
    );

    if (choice == 'guardar') {
      String? dir = await FilePicker.platform.getDirectoryPath();
      if (dir != null) {
        final path = '$dir/weekday_sales_report_${DateTime.now().millisecondsSinceEpoch}.csv';
        final csvContent = await _generateCsvContent();
        final file = File(path);
        await file.writeAsString(csvContent);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Archivo guardado en $path')));
      }
    } else if (choice == 'compartir') {
      final tempDir = await getTemporaryDirectory();
      final path = '${tempDir.path}/weekday_sales_report.csv';
      final csvContent = await _generateCsvContent();
      final file = File(path);
      await file.writeAsString(csvContent);
      await Share.shareXFiles([XFile(path)], text: 'Reporte por día de la semana (CSV)');
    }
  }

  Future<void> _exportPdf() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Exportar PDF'),
        content: const Text('¿Deseas guardar el archivo o compartirlo?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'guardar'), child: const Text('Guardar')),
          TextButton(onPressed: () => Navigator.pop(context, 'compartir'), child: const Text('Compartir')),
        ],
      ),
    );

    final pdf = pw.Document();

    void addSection(String title, List<Map<String, dynamic>> data) {
      pdf.addPage(
        pw.MultiPage(
          build: (context) => [
            pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            pw.Table.fromTextArray(
              headers: ['Categoría','Producto','Cantidad','Precio Venta','Ganancia'],
              data: data.map((e) => [
                e['category'] ?? '',
                e['product'] ?? '',
                e['quantity'],
                (e['total_sale'] ?? 0).toStringAsFixed(2),
                (e['profit'] ?? 0).toStringAsFixed(2),
              ]).toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            ),
          ],
        ),
      );
    }

    addSection('Día de la semana que más vende: ${_weekdayName(_mostDay!['weekday'])}', _mostDayProducts);
    addSection('Día de la semana que menos vende: ${_weekdayName(_leastDay!['weekday'])}', _leastDayProducts);
    addSection('Productos menos vendidos del día que más vende', _mostDayLeastProducts);
    addSection('Productos menos vendidos del día que menos vende', _leastDayLeastProducts);

    final bytes = await pdf.save();

    if (choice == 'guardar') {
      String? dir = await FilePicker.platform.getDirectoryPath();
      if (dir != null) {
        final path = '$dir/weekday_sales_report_${DateTime.now().millisecondsSinceEpoch}.pdf';
        final file = File(path);
        await file.writeAsBytes(bytes);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Archivo guardado en $path')));
      }
    } else if (choice == 'compartir') {
      final tempDir = await getTemporaryDirectory();
      final path = '${tempDir.path}/weekday_sales_report.pdf';
      final file = File(path);
      await file.writeAsBytes(bytes);
      await Share.shareXFiles([XFile(path)], text: 'Reporte por día de la semana (PDF)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateRangeStr = '${DateFormat('dd/MM/yyyy').format(_start)} - ${DateFormat('dd/MM/yyyy').format(_end)}';
    return Scaffold(
      appBar: AppBar(
        title: Text('Reporte por día de la semana ($dateRangeStr)'),
        actions: [
          IconButton(icon: const Icon(Icons.date_range), onPressed: _pickRange),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_mostDay != null) _buildTable('Día de la semana que más vende: ${_weekdayName(_mostDay!['weekday'])}', _mostDayProducts),
            if (_leastDay != null) _buildTable('Día de la semana que menos vende: ${_weekdayName(_leastDay!['weekday'])}', _leastDayProducts),
            _buildTable('Productos menos vendidos del día que más vende', _mostDayLeastProducts),
            _buildTable('Productos menos vendidos del día que menos vende', _leastDayLeastProducts),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.table_chart, color: Colors.white),
                  label: const Text('Exportar CSV', style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent),
                  onPressed: _exportCsv,
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
                  label: const Text('Exportar PDF', style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                  onPressed: _exportPdf,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
