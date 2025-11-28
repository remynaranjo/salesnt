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

class SalesByUserReportScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const SalesByUserReportScreen({super.key, required this.user});

  @override
  State<SalesByUserReportScreen> createState() => _SalesByUserReportScreenState();
}

class _SalesByUserReportScreenState extends State<SalesByUserReportScreen> {
  final dbHelper = DatabaseHelper.instance;

  DateTime _start = DateTime.now().subtract(const Duration(days: 29));
  DateTime _end = DateTime.now();

  bool _loading = true;
  List<Map<String, dynamic>> _usersTotal = [];
  Map<int, Map<String, double>> _salesByUserDaily = {};

  final GlobalKey _chartKey = GlobalKey();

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

      _usersTotal = await db.rawQuery('''
        SELECT u.id AS userId, u.username AS userName, SUM(s.total) AS total
        FROM sales s
        JOIN users u ON s.userId = u.id
        WHERE s.date BETWEEN ? AND ?
        GROUP BY u.id, u.username
        ORDER BY total DESC
      ''', [startStr, endStr]);

      _salesByUserDaily.clear();
      for (var user in _usersTotal) {
        final userId = user['userId'] as int;
        final daily = await db.rawQuery('''
          SELECT date(s.date) AS date, SUM(s.total) AS total
          FROM sales s
          WHERE s.userId = ? AND s.date BETWEEN ? AND ?
          GROUP BY date(s.date)
          ORDER BY date(s.date) DESC
        ''', [userId, startStr, endStr]);

        _salesByUserDaily[userId] = {
          for (var d in daily)
            (d['date']?.toString() ?? ''): (d['total'] != null ? (d['total'] as num).toDouble() : 0.0),
        };
      }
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

  Widget _buildTable() {
    return DataTable(
      columns: const [
        DataColumn(label: Text('Usuario')),
        DataColumn(label: Text('Total Venta')),
      ],
      rows: _usersTotal.map((user) {
        final userId = user['userId'] as int;
        final color = Colors.primaries[userId % Colors.primaries.length];
        return DataRow(cells: [
          DataCell(Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                ),
              ),
              const SizedBox(width: 6),
              Text(user['userName'].toString()),
            ],
          )),
          DataCell(Text((user['total'] ?? 0).toStringAsFixed(2))),
        ]);
      }).toList(),
    );
  }

  Widget _buildLineChart() {
    final dates = <String>{};
    for (var daily in _salesByUserDaily.values) {
      dates.addAll(daily.keys);
    }
    final sortedDates = dates.toList()..sort();

    return RepaintBoundary(
      key: _chartKey,
      child: SizedBox(
        height: 250,
        child: LineChart(
          LineChartData(
            gridData: FlGridData(show: true),
            titlesData: FlTitlesData(
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  getTitlesWidget: (value, meta) {
                    final index = value.toInt();
                    if (index < 0 || index >= sortedDates.length) return const SizedBox();
                    return Text(
                      DateFormat('dd/MM').format(DateTime.parse(sortedDates[index])),
                      style: const TextStyle(fontSize: 10),
                    );
                  },
                  interval: 1,
                ),
              ),
              leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true)),
            ),
            lineBarsData: _salesByUserDaily.entries.map((e) {
              final spots = <FlSpot>[];
              for (var i = 0; i < sortedDates.length; i++) {
                final total = e.value[sortedDates[i]] ?? 0.0;
                spots.add(FlSpot(i.toDouble(), total));
              }
              return LineChartBarData(
                spots: spots,
                isCurved: true,
                barWidth: 2,
                dotData: FlDotData(show: false),
                color: Colors.primaries[e.key % Colors.primaries.length],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Future<void> _saveOrShareCsv() async {
    if (_usersTotal.isEmpty) return;

    final share = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Exportar CSV'),
        content: const Text('¿Deseas guardar el archivo o compartirlo directamente?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Guardar')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Compartir')),
        ],
      ),
    );
    if (share == null) return;

    final allData = [
      ['Usuario', 'Total Venta'],
      ..._usersTotal.map((u) => [u['userName'], u['total']]),
    ];
    final csvStr = allData.map((r) => r.map((v) => '"$v"').join(',')).join('\n');

    if (share) {
      final tempDir = await getTemporaryDirectory();
      final path = '${tempDir.path}/sales_by_user_${DateTime.now().millisecondsSinceEpoch}.csv';
      final file = File(path);
      await file.writeAsString(csvStr);
      await Share.shareXFiles([XFile(path)], text: 'Ventas por usuario (CSV)');
    } else {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final path = '$dir/sales_by_user_${DateTime.now().millisecondsSinceEpoch}.csv';
      final file = File(path);
      await file.writeAsString(csvStr);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Archivo guardado en $path')));
    }
  }

  Future<void> _saveOrSharePdf() async {
    if (_usersTotal.isEmpty) return;

    final share = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Exportar PDF'),
        content: const Text('¿Deseas guardar el archivo o compartirlo directamente?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Guardar')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Compartir')),
        ],
      ),
    );
    if (share == null) return;

    final boundary = _chartKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final chartImage = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await chartImage.toByteData(format: ui.ImageByteFormat.png);
    final pngBytes = byteData!.buffer.asUint8List();

    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        build: (context) => [
          pw.Text('Ventas por Usuario',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 10),
          pw.Image(pw.MemoryImage(pngBytes), height: 250),
          pw.SizedBox(height: 10),
          pw.Table.fromTextArray(
            headers: ['Usuario', 'Total Venta'],
            data: _usersTotal
                .map((u) => [u['userName'], (u['total'] ?? 0).toStringAsFixed(2)])
                .toList(),
          ),
        ],
      ),
    );

    if (share) {
      final tempDir = await getTemporaryDirectory();
      final path = '${tempDir.path}/sales_by_user_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = File(path);
      await file.writeAsBytes(await pdf.save());
      await Share.shareXFiles([XFile(path)], text: 'Ventas por usuario (PDF)');
    } else {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final path = '$dir/sales_by_user_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = File(path);
      await file.writeAsBytes(await pdf.save());
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Archivo guardado en $path')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateRangeStr =
        '${DateFormat('dd/MM/yyyy').format(_start)} - ${DateFormat('dd/MM/yyyy').format(_end)}';

    return Scaffold(
      appBar: AppBar(
        title: Text('Ventas por Usuario ($dateRangeStr)'),
        actions: [
          IconButton(icon: const Icon(Icons.date_range), onPressed: _pickRange, tooltip: 'Seleccionar rango de fechas'),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData, tooltip: 'Refrescar'),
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
            _buildLineChart(),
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
            ),
          ],
        ),
      ),
    );
  }
}
