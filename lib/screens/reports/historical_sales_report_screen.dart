import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:share_plus/share_plus.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../helpers/database_helper.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';

class HistoricalSalesReportScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const HistoricalSalesReportScreen({super.key, required this.user});

  @override
  State<HistoricalSalesReportScreen> createState() =>
      _HistoricalSalesReportScreenState();
}

class _HistoricalSalesReportScreenState
    extends State<HistoricalSalesReportScreen> {
  final dbHelper = DatabaseHelper.instance;

  DateTime _start = DateTime(DateTime.now().year, 1, 1);
  DateTime _end = DateTime.now();

  bool _loading = true;
  List<Map<String, dynamic>> _monthlySales = [];

  final GlobalKey _chartKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final startStr =
      DateTime(_start.year, _start.month, _start.day).toIso8601String();
      final endStr =
      DateTime(_end.year, _end.month, _end.day, 23, 59, 59).toIso8601String();

      final db = await dbHelper.database;

      _monthlySales = await db.rawQuery('''
        SELECT strftime('%Y-%m', date) AS period, SUM(total) AS total
        FROM sales
        WHERE date BETWEEN ? AND ?
        GROUP BY strftime('%Y-%m', date)
        ORDER BY period ASC
      ''', [startStr, endStr]);
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error cargando datos: $e')));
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

  Widget _buildChartWidget() {
    if (_monthlySales.isEmpty) return const SizedBox.shrink();

    final spots = <FlSpot>[];
    for (int i = 0; i < _monthlySales.length; i++) {
      final total = _monthlySales[i]['total'] ?? 0.0;
      spots.add(FlSpot(i.toDouble(), (total as num).toDouble()));
    }

    return SizedBox(
      height: 250,
      child: LineChart(
        LineChartData(
          titlesData: FlTitlesData(
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= _monthlySales.length)
                    return const SizedBox.shrink();
                  return Text(_monthlySales[index]['period']);
                },
                interval: 1,
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(showTitles: true, interval: 100),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              barWidth: 3,
              color: Colors.blueAccent,
              dotData: FlDotData(show: true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChart() {
    return RepaintBoundary(
      key: _chartKey,
      child: _buildChartWidget(),
    );
  }

  Widget _buildTable() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('Periodo')),
          DataColumn(label: Text('Total Ventas')),
        ],
        rows: _monthlySales
            .map(
              (item) => DataRow(cells: [
            DataCell(Text(item['period'])),
            DataCell(Text((item['total'] ?? 0.0).toStringAsFixed(2))),
          ]),
        )
            .toList(),
      ),
    );
  }

  Future<void> _saveOrShareCsv() async {
    if (_monthlySales.isEmpty) return;

    final share = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Exportar CSV'),
        content: const Text('¿Deseas guardar el archivo o compartirlo directamente?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Guardar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Compartir'),
          ),
        ],
      ),
    );

    if (share == null) return;

    final allData = [
      ['Periodo', 'Total Ventas'],
      ..._monthlySales.map((e) => [e['period'], e['total'] ?? 0.0])
    ];
    final csvStr = allData.map((r) => r.map((v) => '"$v"').join(',')).join('\n');

    if (share) {
      // Compartir usando temp
      final tempDir = await getTemporaryDirectory();
      final path =
          '${tempDir.path}/historical_sales_${DateTime.now().millisecondsSinceEpoch}.csv';
      final file = File(path);
      await file.writeAsString(csvStr);
      await Share.shareXFiles([XFile(path)]);
    } else {
      // Guardar en carpeta elegida
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final path =
          '$dir/historical_sales_${DateTime.now().millisecondsSinceEpoch}.csv';
      final file = File(path);
      await file.writeAsString(csvStr);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Archivo guardado en $path')),
      );
    }
  }

  Future<void> _saveOrSharePdf() async {
    if (_monthlySales.isEmpty) return;

    final share = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Exportar PDF'),
        content: const Text('¿Deseas guardar el archivo o compartirlo directamente?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Guardar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Compartir'),
          ),
        ],
      ),
    );

    if (share == null) return;

    final boundary =
    _chartKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();

    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        build: (context) => [
          pw.Text('Reporte Histórico de Ventas',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 10),
          pw.Image(pw.MemoryImage(bytes)),
          pw.SizedBox(height: 10),
          pw.Table.fromTextArray(
            headers: ['Periodo', 'Total Ventas'],
            data: _monthlySales
                .map((e) => [e['period'], (e['total'] ?? 0.0).toStringAsFixed(2)])
                .toList(),
          ),
        ],
      ),
    );

    if (share) {
      final tempDir = await getTemporaryDirectory();
      final path =
          '${tempDir.path}/historical_sales_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = File(path);
      await file.writeAsBytes(await pdf.save());
      await Share.shareXFiles([XFile(path)]);
    } else {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final path =
          '$dir/historical_sales_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = File(path);
      await file.writeAsBytes(await pdf.save());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Archivo guardado en $path')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateRangeStr =
        '${DateFormat('dd/MM/yyyy').format(_start)} - ${DateFormat('dd/MM/yyyy').format(_end)}';

    return Scaffold(
      appBar: AppBar(
        title: Text('Histórico de Ventas ($dateRangeStr)'),
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range),
            onPressed: _pickRange,
            tooltip: 'Seleccionar rango de fechas',
          ),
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
            _buildChart(),
            const SizedBox(height: 20),
            _buildTable(),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.table_chart),
                  label: const Text('Exportar CSV'),
                  onPressed: _saveOrShareCsv,
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('Exportar PDF'),
                  onPressed: _saveOrSharePdf,
                ),
              ],
            )
          ],
        ),
      ),
    );
  }
}
