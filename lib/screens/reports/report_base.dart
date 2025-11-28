import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';

import '../../helpers/database_helper.dart';

enum ReportMode { sales, returns, profit }

class ReportBase extends StatefulWidget {
  final String titlePrefix;
  final Color color;
  final String exportBaseName;
  final ReportMode mode;

  const ReportBase({
    super.key,
    required this.titlePrefix,
    required this.color,
    required this.exportBaseName,
    required this.mode,
  });

  @override
  State<ReportBase> createState() => _ReportBaseState();
}

class _ReportBaseState extends State<ReportBase> {
  final dbHelper = DatabaseHelper.instance;
  bool _loading = true;

  List<Map<String, dynamic>> _chartData = [];
  List<Map<String, dynamic>> _detailData = [];
  double _total = 0.0;

  DateTime _end = DateTime.now();
  DateTime _start = DateTime.now().subtract(const Duration(days: 29));

  final DateFormat _labelFmt = DateFormat('dd/MM');
  final GlobalKey _chartKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      switch (widget.mode) {
        case ReportMode.sales:
          await _loadSales();
          await _loadSalesDetail();
          break;
        case ReportMode.returns:
          await _loadReturns();
          await _loadReturnsDetail();
          break;
        case ReportMode.profit:
          await _loadProfit();
          await _loadProfitDetail();
          break;
      }
    } catch (e) {
      debugPrint('Error cargando reporte: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error cargando reporte: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // -------------------- VENTAS --------------------
  Future<void> _loadSales() async {
    final db = await dbHelper.database;
    final startStr = _start.toIso8601String().split('.').first;
    final endStr = DateTime(_end.year, _end.month, _end.day, 23, 59, 59)
        .toIso8601String()
        .split('.')
        .first;

    final rows = await db.rawQuery('''
      SELECT id, date, total
      FROM sales
      WHERE date BETWEEN ? AND ?
      ORDER BY date DESC
    ''', [startStr, endStr]);

    final Map<String, double> map = {};
    double runningTotal = 0.0;

    for (var r in rows) {
      final raw = r['date']?.toString() ?? '';
      String day;
      try {
        day = DateFormat('yyyy-MM-dd').format(DateTime.parse(raw));
      } catch (_) {
        day = raw.length >= 10 ? raw.substring(0, 10) : raw;
      }
      final total = (r['total'] is num)
          ? (r['total'] as num).toDouble()
          : double.tryParse('${r['total']}') ?? 0.0;
      map[day] = (map[day] ?? 0.0) + total;
      runningTotal += total;
    }

    final List<Map<String, dynamic>> list = [];
    for (int i = 0; i <= _end.difference(_start).inDays; i++) {
      final d = _start.add(Duration(days: i));
      final key = DateFormat('yyyy-MM-dd').format(d);
      list.add({'day': key, 'label': _labelFmt.format(d), 'value': map[key] ?? 0.0});
    }

    if (mounted) {
      setState(() {
        _chartData = list;
        _total = runningTotal;
      });
    }
  }

  Future<void> _loadSalesDetail() async {
    final db = await dbHelper.database;
    final startStr = _start.toIso8601String().split('.').first;
    final endStr = DateTime(_end.year, _end.month, _end.day, 23, 59, 59)
        .toIso8601String()
        .split('.')
        .first;

    final rows = await db.rawQuery('''
      SELECT s.date AS saleDate, p.name AS product, si.quantity, si.price, (si.quantity*si.price) AS total, u.name AS unit_name
      FROM sale_items si
      JOIN sales s ON si.saleId = s.id
      JOIN products p ON si.productId = p.id
      LEFT JOIN units u ON p.unitId = u.id
      WHERE s.date BETWEEN ? AND ?
      ORDER BY s.date DESC, p.name
    ''', [startStr, endStr]);

    final List<Map<String, dynamic>> list = [];
    double sumTotal = 0.0;
    for (var r in rows) {
      final qty = (r['quantity'] is num) ? (r['quantity'] as num).toInt() : 0;
      final price = (r['price'] is num) ? (r['price'] as num).toDouble() : 0.0;
      final total = (r['total'] is num) ? (r['total'] as num).toDouble() : 0.0;
      sumTotal += total;

      list.add({
        'day': r['saleDate']?.toString().substring(0, 10),
        'product': r['product'],
        'quantity': qty,
        'price': price,
        'total': total,
        'unit_name': r['unit_name'] ?? '',
      });
    }

    if (mounted) setState(() {
      _detailData = list;
      _total = sumTotal;
    });
  }

  // -------------------- DEVOLUCIONES --------------------
  Future<void> _loadReturns() async {
    final db = await dbHelper.database;
    final startStr = _start.toIso8601String();
    final endStr = DateTime(_end.year, _end.month, _end.day, 23, 59, 59)
        .toIso8601String();

    final rows = await db.rawQuery('''
      SELECT date, total
      FROM returns
      WHERE date BETWEEN ? AND ?
      ORDER BY date DESC
    ''', [startStr, endStr]);

    final Map<String, double> map = {};
    double runningTotal = 0.0;

    for (var r in rows) {
      final day = r['date']?.toString().substring(0, 10) ?? '';
      final total = (r['total'] is num) ? (r['total'] as num).toDouble() : 0.0;
      map[day] = (map[day] ?? 0.0) + total;
      runningTotal += total;
    }

    final List<Map<String, dynamic>> list = [];
    for (int i = 0; i <= _end.difference(_start).inDays; i++) {
      final d = _start.add(Duration(days: i));
      final key = DateFormat('yyyy-MM-dd').format(d);
      list.add({'day': key, 'label': _labelFmt.format(d), 'value': map[key] ?? 0.0});
    }

    if (mounted) setState(() {
      _chartData = list;
      _total = runningTotal;
    });
  }

  Future<void> _loadReturnsDetail() async {
    final db = await dbHelper.database;
    final startStr = _start.toIso8601String();
    final endStr = DateTime(_end.year, _end.month, _end.day, 23, 59, 59)
        .toIso8601String();

    final rows = await db.rawQuery('''
      SELECT r.date AS returnDate, p.name AS product, ri.quantity, ri.price, (ri.quantity*ri.price) AS total
      FROM return_items ri
      JOIN returns r ON ri.returnId = r.id
      JOIN products p ON ri.productId = p.id
      WHERE r.date BETWEEN ? AND ?
      ORDER BY r.date, p.name
    ''', [startStr, endStr]);

    final List<Map<String, dynamic>> list = [];
    double sumTotal = 0.0;

    for (var r in rows) {
      final qty = (r['quantity'] is num) ? (r['quantity'] as num).toInt() : 0;
      final price = (r['price'] is num) ? (r['price'] as num).toDouble() : 0.0;
      final total = (r['total'] is num) ? (r['total'] as num).toDouble() : 0.0;
      sumTotal += total;

      list.add({
        'day': r['returnDate']?.toString().substring(0, 10),
        'product': r['product'],
        'quantity': qty,
        'price': price,
        'total': total,
      });
    }
    if (mounted) setState(() {
      _detailData = list;
      _total = sumTotal;
    });
  }

  // -------------------- GANANCIAS --------------------
  Future<void> _loadProfit() async {
    final db = await dbHelper.database;
    final startStr = _start.toIso8601String().split('.').first;
    final endStr = DateTime(_end.year, _end.month, _end.day, 23, 59, 59)
        .toIso8601String()
        .split('.')
        .first;

    final rows = await db.rawQuery('''
      SELECT substr(s.date,1,10) AS day,
             SUM((si.price - COALESCE(p.cost,0)) * si.quantity) AS profit
      FROM sale_items si
      JOIN sales s ON si.saleId = s.id
      JOIN products p ON si.productId = p.id
      WHERE s.date BETWEEN ? AND ?
      GROUP BY day
      ORDER BY day ASC
    ''', [startStr, endStr]);

    final Map<String, double> map = {};
    double runningProfit = 0.0;

    for (var r in rows) {
      final day = r['day']?.toString() ?? '';
      final profit = (r['profit'] is num) ? (r['profit'] as num).toDouble() : 0.0;
      map[day] = profit;
      runningProfit += profit;
    }

    final List<Map<String, dynamic>> list = [];
    for (int i = 0; i <= _end.difference(_start).inDays; i++) {
      final d = _start.add(Duration(days: i));
      final key = DateFormat('yyyy-MM-dd').format(d);
      list.add({'day': key, 'label': _labelFmt.format(d), 'value': map[key] ?? 0.0});
    }

    if (mounted) setState(() {
      _chartData = list;
      _total = runningProfit;
    });
  }

  Future<void> _loadProfitDetail() async {
    final db = await dbHelper.database;
    final startStr = _start.toIso8601String().split('.').first;
    final endStr = DateTime(_end.year, _end.month, _end.day, 23, 59, 59)
        .toIso8601String()
        .split('.')
        .first;

    final rows = await db.rawQuery('''
      SELECT s.date AS saleDate, p.name AS product, si.quantity, (si.price - COALESCE(p.cost,0)) AS profitPerUnit, ((si.price - COALESCE(p.cost,0))*si.quantity) AS total, u.name AS unit_name
      FROM sale_items si
      JOIN sales s ON si.saleId = s.id
      JOIN products p ON si.productId = p.id
      LEFT JOIN units u ON p.unitId = u.id
      WHERE s.date BETWEEN ? AND ?
      ORDER BY s.date, p.name
    ''', [startStr, endStr]);

    final List<Map<String, dynamic>> list = [];
    double sumTotal = 0.0;

    for (var r in rows) {
      final qty = (r['quantity'] is num) ? (r['quantity'] as num).toInt() : 0;
      final price = (r['profitPerUnit'] is num) ? (r['profitPerUnit'] as num).toDouble() : 0.0;
      final total = (r['total'] is num) ? (r['total'] as num).toDouble() : 0.0;
      sumTotal += total;

      list.add({
        'day': r['saleDate']?.toString().substring(0, 10),
        'product': r['product'],
        'quantity': qty,
        'price': price,
        'total': total,
        'unit_name': r['unit_name'] ?? '',
      });
    }

    if (mounted) setState(() {
      _detailData = list;
      _total = sumTotal;
    });
  }

  // -------------------- EXPORT CSV / PDF --------------------
  Future<void> _saveOrShareCsv() async {
    if (_detailData.isEmpty) return;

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
      _detailData.first.keys.toList(),
      ..._detailData.map((e) => e.values.toList())
    ];

    final csvStr = allData.map((r) => r.map((v) => '"$v"').join(',')).join('\n');

    if (share) {
      final tempDir = await getTemporaryDirectory();
      final path = '${tempDir.path}/${widget.exportBaseName}_${DateTime.now().millisecondsSinceEpoch}.csv';
      final file = File(path);
      await file.writeAsString(csvStr);
      await Share.shareXFiles([XFile(path)]);
    } else {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final path = '$dir/${widget.exportBaseName}_${DateTime.now().millisecondsSinceEpoch}.csv';
      final file = File(path);
      await file.writeAsString(csvStr);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Archivo guardado en $path')));
    }
  }

  Future<void> _saveOrSharePdf() async {
    if (_detailData.isEmpty) return;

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
    final image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();

    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        build: (context) => [
          pw.Text(widget.titlePrefix, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 10),
          pw.Image(pw.MemoryImage(bytes)),
          pw.SizedBox(height: 10),
          pw.Table.fromTextArray(
            headers: _detailData.first.keys.toList(),
            data: _detailData.map((e) => e.values.toList()).toList(),
          ),
        ],
      ),
    );

    final bytesPdf = await pdf.save();

    if (share) {
      final tempDir = await getTemporaryDirectory();
      final path = '${tempDir.path}/${widget.exportBaseName}_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = File(path);
      await file.writeAsBytes(bytesPdf);
      await Share.shareXFiles([XFile(path)]);
    } else {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final path = '$dir/${widget.exportBaseName}_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = File(path);
      await file.writeAsBytes(bytesPdf);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Archivo guardado en $path')));
    }
  }

  // -------------------- GRÁFICO --------------------
  Widget _buildLineChart() {
    if (_chartData.isEmpty) return const Center(child: Text('Sin datos'));

    final spots = <FlSpot>[];
    for (var i = 0; i < _chartData.length; i++) {
      final v = _chartData[i]['value'];
      final y = (v is num) ? v.toDouble() : double.tryParse('$v') ?? 0.0;
      spots.add(FlSpot(i.toDouble(), y));
    }

    return RepaintBoundary(
      key: _chartKey,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: LineChart(
          LineChartData(
            minY: 0,
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                barWidth: 3,
                color: widget.color,
                belowBarData: BarAreaData(show: true, color: widget.color.withOpacity(0.15)),
                dotData: const FlDotData(show: false),
              )
            ],
            titlesData: FlTitlesData(
              leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40)),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: (_chartData.length / 6).ceilToDouble(),
                  getTitlesWidget: (val, meta) {
                    final idx = val.toInt();
                    if (idx < 0 || idx >= _chartData.length) return const SizedBox();
                    return Text(_chartData[idx]['label'].toString(), style: const TextStyle(fontSize: 10));
                  },
                  reservedSize: 28,
                ),
              ),
            ),
            gridData: FlGridData(show: true),
          ),
        ),
      ),
    );
  }

  // -------------------- TABLA --------------------
  Widget _buildDetailTable() {
    if (_detailData.isEmpty) return const Center(child: Text("Sin datos"));

    int totalQty = 0;
    double totalSum = 0.0;

    return Container(
      height: 250,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Scrollbar(
        child: ListView.builder(
          itemCount: _detailData.length + 1,
          itemBuilder: (context, index) {
            if (index < _detailData.length) {
              final row = _detailData[index];
              totalQty += (row['quantity'] as num).toInt();
              totalSum += (row['total'] as num).toDouble();
              return ListTile(
                dense: true,
                title: Text('${row['product']} (${row['unit_name'] ?? ''})'),
                subtitle: Text(row['day']),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('x${row['quantity']}'),
                    const SizedBox(width: 12),
                    Text((row['price'] as double).toStringAsFixed(2)),
                    const SizedBox(width: 12),
                    Text((row['total'] as double).toStringAsFixed(2)),
                  ],
                ),
              );
            } else {
              return ListTile(
                dense: true,
                title: const Text('Total', style: TextStyle(fontWeight: FontWeight.bold)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('x$totalQty', style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(width: 12),
                    const SizedBox(width: 12),
                    Text(totalSum.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
              );
            }
          },
        ),
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    final title =
        '${widget.titlePrefix} (${DateFormat('dd/MM/yyyy').format(_start)} - ${DateFormat('dd/MM/yyyy').format(_end)})';

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Seleccionar rango de fechas',
            onPressed: _pickRange,
            icon: const Icon(Icons.date_range),
          ),
          IconButton(
            tooltip: 'Refrescar',
            onPressed: _loadData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _loading ? const Center(child: CircularProgressIndicator()) : _buildLineChart()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${widget.titlePrefix} — Total: ${_total.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          _buildDetailTable(),
          Padding(
            padding: const EdgeInsets.only(bottom: 14.0, top: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: _detailData.isEmpty ? null : _saveOrShareCsv,
                  icon: const Icon(Icons.table_chart, color: Colors.white),
                  label: const Text('Exportar CSV', style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.blueGrey),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: _detailData.isEmpty ? null : _saveOrSharePdf,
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
