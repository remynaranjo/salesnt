import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import '../helpers/database_helper.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen>
    with SingleTickerProviderStateMixin {
  final dbHelper = DatabaseHelper.instance;
  late TabController _tabController;

  bool _loading = true;

  // Datos para gráficos diarios
  List<Map<String, dynamic>> _salesByDay = [];
  List<Map<String, dynamic>> _returnsByDay = [];
  List<Map<String, dynamic>> _profitByDay = [];

  // Datos de detalle por producto
  List<Map<String, dynamic>> _salesDetail = [];
  List<Map<String, dynamic>> _returnsDetail = [];
  List<Map<String, dynamic>> _profitDetail = [];

  double _totalSales = 0.0;
  double _totalReturns = 0.0;
  double _totalProfit = 0.0;

  // default range: last 30 days
  DateTime _end = DateTime.now();
  DateTime _start = DateTime.now().subtract(const Duration(days: 29));

  final DateFormat _labelFmt = DateFormat('dd/MM');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      await _loadSales();
      await _loadReturns();
      await _loadProfit();
      await _loadSalesDetail();
      await _loadReturnsDetail();
      await _loadProfitDetail();
    } catch (e) {
      debugPrint('Error cargando reportes: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error cargando reportes: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // -------------------- CARGA DE GRÁFICOS --------------------
  Future<void> _loadSales() async {
    final startStr = DateTime(_start.year, _start.month, _start.day)
        .toIso8601String()
        .split('.')
        .first;
    final endStr = DateTime(_end.year, _end.month, _end.day, 23, 59, 59)
        .toIso8601String()
        .split('.')
        .first;

    final db = await dbHelper.database;
    final saleRows = await db.rawQuery('''
      SELECT id, date, total
      FROM sales
      WHERE date BETWEEN ? AND ?
      ORDER BY date ASC
    ''', [startStr, endStr]);

    final Map<String, double> map = {};
    double runningTotal = 0.0;
    for (var s in saleRows) {
      final raw = s['date']?.toString() ?? '';
      String day;
      try {
        final dt = DateTime.parse(raw);
        day = DateFormat('yyyy-MM-dd').format(dt);
      } catch (_) {
        day = raw.length >= 10 ? raw.substring(0, 10) : raw;
      }
      final total = (s['total'] is num)
          ? (s['total'] as num).toDouble()
          : double.tryParse('${s['total']}') ?? 0.0;
      map[day] = (map[day] ?? 0.0) + total;
      runningTotal += total;
    }

    final List<Map<String, dynamic>> list = [];
    for (int i = 0; i <= _end.difference(_start).inDays; i++) {
      final d = _start.add(Duration(days: i));
      final key = DateFormat('yyyy-MM-dd').format(d);
      list.add({
        'day': key,
        'label': _labelFmt.format(d),
        'value': (map[key] ?? 0.0),
      });
    }

    if (mounted) {
      setState(() {
        _salesByDay = list;
        _totalSales = runningTotal;
      });
    }
  }

  Future<void> _loadReturns() async {
    final rows = await dbHelper.getAllReturns();

    final Map<String, double> map = {};
    double runningTotal = 0.0;
    for (var r in rows) {
      final raw = r['date']?.toString() ?? '';
      String day;
      try {
        final dt = DateTime.parse(raw);
        day = DateFormat('yyyy-MM-dd').format(dt);
      } catch (_) {
        day = raw.length >= 10 ? raw.substring(0, 10) : raw;
      }
      final tot = (r['total'] is num)
          ? (r['total'] as num).toDouble()
          : double.tryParse('${r['total']}') ?? 0.0;
      map[day] = (map[day] ?? 0.0) + tot;
      runningTotal += tot;
    }

    final List<Map<String, dynamic>> list = [];
    for (int i = 0; i <= _end.difference(_start).inDays; i++) {
      final d = _start.add(Duration(days: i));
      final key = DateFormat('yyyy-MM-dd').format(d);
      list.add({
        'day': key,
        'label': _labelFmt.format(d),
        'value': (map[key] ?? 0.0),
      });
    }

    if (mounted) {
      setState(() {
        _returnsByDay = list;
        _totalReturns = runningTotal;
      });
    }
  }

  Future<void> _loadProfit() async {
    final startIso = DateTime(_start.year, _start.month, _start.day)
        .toIso8601String()
        .split('.')
        .first;
    final endIso = DateTime(_end.year, _end.month, _end.day, 23, 59, 59)
        .toIso8601String()
        .split('.')
        .first;
    final db = await dbHelper.database;

    final rows = await db.rawQuery('''
      SELECT substr(s.date,1,10) AS day,
             SUM((si.price - COALESCE(p.cost,0)) * si.quantity) AS profit
      FROM sale_items si
      JOIN sales s ON si.saleId = s.id
      JOIN products p ON si.productId = p.id
      WHERE s.date BETWEEN ? AND ?
      GROUP BY day
      ORDER BY day ASC
    ''', [startIso, endIso]);

    final Map<String, double> map = {};
    double runningProfit = 0.0;
    for (var r in rows) {
      final day = r['day']?.toString() ?? '';
      final profit = (r['profit'] is num)
          ? (r['profit'] as num).toDouble()
          : double.tryParse('${r['profit']}') ?? 0.0;
      map[day] = profit;
      runningProfit += profit;
    }

    final List<Map<String, dynamic>> list = [];
    for (int i = 0; i <= _end.difference(_start).inDays; i++) {
      final d = _start.add(Duration(days: i));
      final key = DateFormat('yyyy-MM-dd').format(d);
      list.add({
        'day': key,
        'label': _labelFmt.format(d),
        'value': (map[key] ?? 0.0),
      });
    }

    if (mounted) {
      setState(() {
        _profitByDay = list;
        _totalProfit = runningProfit;
      });
    }
  }

  // -------------------- DETALLE POR PRODUCTO --------------------
  Future<void> _loadSalesDetail() async {
    final startStr = DateTime(_start.year, _start.month, _start.day)
        .toIso8601String()
        .split('.')
        .first;
    final endStr = DateTime(_end.year, _end.month, _end.day, 23, 59, 59)
        .toIso8601String()
        .split('.')
        .first;
    final db = await dbHelper.database;

    final rows = await db.rawQuery('''
  SELECT 
    s.date AS saleDate, 
    p.name AS product, 
    si.quantity, 
    si.price, 
    (si.quantity * si.price) AS total,
    u.name AS unit_name
  FROM sale_items si
  JOIN sales s ON si.saleId = s.id
  JOIN products p ON si.productId = p.id
  LEFT JOIN units u ON p.unitId = u.id
  WHERE s.date BETWEEN ? AND ?
  ORDER BY s.date, p.name
''', [startStr, endStr]);

    final List<Map<String, dynamic>> list = [];
    double sumTotal = 0.0;
    int sumQty = 0;
    for (var r in rows) {
      final qty = (r['quantity'] is num) ? (r['quantity'] as num).toInt() : 0;
      final price = (r['price'] is num) ? (r['price'] as num).toDouble() : 0.0;
      final total = (r['total'] is num) ? (r['total'] as num).toDouble() : 0.0;
      sumQty += qty;
      sumTotal += total;

      list.add({
        'day': r['saleDate']?.toString().substring(0,10),
        'product': r['product'],
        'quantity': qty,
        'price': price,
        'total': total,
        'unit_name': r['unit_name'] ?? '',
      });
    }

    if (mounted) {
      setState(() {
        _salesDetail = list;
        _totalSales = sumTotal;
      });
    }
  }

  Future<void> _loadReturnsDetail() async {
    final rows = await dbHelper.getAllReturns();
    final List<Map<String, dynamic>> list = [];
    double sumTotal = 0.0;
    int sumQty = 0;
    for (var r in rows) {
      final qty = (r['quantity'] is num) ? (r['quantity'] as num).toInt() : 1;
      final price = (r['total'] is num) ? (r['total'] as num).toDouble() : 0.0;
      sumQty += qty;
      sumTotal += price;

      list.add({
        'day': r['date']?.toString().substring(0,10),
        'product': r['product'] ?? 'Producto',
        'quantity': qty,
        'price': price,
        'total': price,
      });
    }

    if (mounted) {
      setState(() {
        _returnsDetail = list;
        _totalReturns = sumTotal;
      });
    }
  }

  Future<void> _loadProfitDetail() async {
    final startIso = DateTime(_start.year, _start.month, _start.day)
        .toIso8601String()
        .split('.')
        .first;
    final endIso = DateTime(_end.year, _end.month, _end.day, 23, 59, 59)
        .toIso8601String()
        .split('.')
        .first;
    final db = await dbHelper.database;

    final rows = await db.rawQuery('''
  SELECT 
    s.date AS saleDate, 
    p.name AS product, 
    si.quantity, 
    (si.price - COALESCE(p.cost,0)) AS profitPerUnit, 
    ((si.price - COALESCE(p.cost,0))*si.quantity) AS total,
    u.name AS unit_name
  FROM sale_items si
  JOIN sales s ON si.saleId = s.id
  JOIN products p ON si.productId = p.id
  LEFT JOIN units u ON p.unitId = u.id
  WHERE s.date BETWEEN ? AND ?
  ORDER BY s.date, p.name
''', [startIso, endIso]);

    final List<Map<String, dynamic>> list = [];
    double sumTotal = 0.0;
    int sumQty = 0;
    for (var r in rows) {
      final qty = (r['quantity'] is num) ? (r['quantity'] as num).toInt() : 0;
      final price = (r['profitPerUnit'] is num) ? (r['profitPerUnit'] as num).toDouble() : 0.0;
      final total = (r['total'] is num) ? (r['total'] as num).toDouble() : 0.0;
      sumQty += qty;
      sumTotal += total;

      list.add({
        'day': r['saleDate']?.toString().substring(0,10),
        'product': r['product'],
        'quantity': qty,
        'price': price,
        'total': total,
        'unit_name': r['unit_name'] ?? '',
      });
    }

    if (mounted) {
      setState(() {
        _profitDetail = list;
        _totalProfit = sumTotal;
      });
    }
  }

  // -------------------- CSV export --------------------
  Future<String> _exportCsv(List<Map<String, dynamic>> data, String name) async {
    if (data.isEmpty) {
      throw Exception('No hay datos para exportar.');
    }

    final headers = data.first.keys.toList();
    final sb = StringBuffer();
    sb.writeln(headers.join(','));

    for (var row in data) {
      final values = headers.map((h) {
        final v = row[h];
        if (v == null) return '';
        String s;
        if (v is num) {
          s = v.toString();
        } else {
          s = v.toString().replaceAll('"', '""');
          if (s.contains(',') || s.contains('\n')) s = '"$s"';
        }
        return s;
      }).join(',');
      sb.writeln(values);
    }

    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$name.csv');
    await file.writeAsString(sb.toString(), encoding: utf8);

    return file.path;
  }

  // -------------------- PDF export --------------------
  Future<void> _exportPdfFromList(
      List<Map<String, dynamic>> data, String title, String filename) async {
    final pdf = pw.Document();
    final businessInfo = await dbHelper.getBusinessInfo();
    final logoPath = businessInfo?['logoPath'];
    pw.ImageProvider? logo;
    if (logoPath != null && File(logoPath).existsSync()) {
      final bytes = File(logoPath).readAsBytesSync();
      logo = pw.MemoryImage(bytes);
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) {
          return [
            if (logo != null) pw.Center(child: pw.Image(logo, height: 70)),
            pw.SizedBox(height: 8),
            pw.Center(
              child: pw.Text(
                businessInfo?['name'] ?? 'Reporte',
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.SizedBox(height: 10),
            pw.Text(title, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            pw.Table.fromTextArray(
              headers: data.isNotEmpty ? data.first.keys.toList() : [],
              data: data.map((r) => r.values.toList()).toList(),
              cellHeight: 24,
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey),
            ),
            pw.SizedBox(height: 12),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                'Generado: ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())}',
                style: pw.TextStyle(fontSize: 9, color: PdfColors.grey800),
              ),
            ),
          ];
        },
      ),
    );

    final bytes = await pdf.save();
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  // -------------------- Chart helper --------------------
  Widget _buildLineChart(List<Map<String, dynamic>> data,
      {Color color = Colors.indigo}) {
    if (data.isEmpty) {
      return const Center(child: Text('Sin datos'));
    }

    final spots = <FlSpot>[];
    for (var i = 0; i < data.length; i++) {
      final v = data[i]['value'];
      final y = (v is num) ? v.toDouble() : double.tryParse('$v') ?? 0.0;
      spots.add(FlSpot(i.toDouble(), y));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: LineChart(
        LineChartData(
          minY: 0,
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              barWidth: 3,
              color: color,
              belowBarData: BarAreaData(show: true, color: color.withOpacity(0.15)),
              dotData: const FlDotData(show: false),
            )
          ],
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(showTitles: true, reservedSize: 40),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: (data.length / 6).ceilToDouble(),
                getTitlesWidget: (val, meta) {
                  final idx = val.toInt();
                  if (idx < 0 || idx >= data.length) return const SizedBox();
                  return Text(data[idx]['label'].toString(),
                      style: const TextStyle(fontSize: 10));
                },
                reservedSize: 28,
              ),
            ),
          ),
          gridData: FlGridData(show: true),
        ),
      ),
    );
  }

  // -------------------- Tabla de detalle --------------------
  Widget _buildDetailTable(List<Map<String, dynamic>> data) {
    if (data.isEmpty) return const Center(child: Text("Sin datos"));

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
          itemCount: data.length + 1, // +1 para resumen
          itemBuilder: (context, index) {
            if (index < data.length) {
              final row = data[index];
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

  Widget _buildTabContent({
    required String title,
    required List<Map<String, dynamic>> chartData,
    required List<Map<String, dynamic>> detailData,
    required double total,
    required Color color,
    required String exportBaseName,
  }) {
    return Column(
      children: [
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _buildLineChart(chartData, color: color),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$title — Total: ${total.toStringAsFixed(2)}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        _buildDetailTable(detailData),
        Padding(
          padding: const EdgeInsets.only(bottom: 14.0, top: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: detailData.isEmpty
                    ? null
                    : () async {
                  try {
                    final path = await _exportCsv(
                        detailData, '${exportBaseName}_${DateTime.now().millisecondsSinceEpoch}');
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('CSV guardado: $path')),
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error exportando CSV: $e')),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.table_chart, color: Colors.white),
                label: const Text('Exportar CSV', style: TextStyle(color: Colors.white)),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.blueGrey),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: detailData.isEmpty
                    ? null
                    : () async {
                  try {
                    await _exportPdfFromList(detailData, title, '$exportBaseName.pdf');
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error exportando PDF: $e')),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
                label: const Text('Exportar PDF', style: TextStyle(color: Colors.white)),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // -------------------- Date picker --------------------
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
      await _loadAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final salesTitle =
        'Ventas (${DateFormat('dd/MM/yyyy').format(_start)} - ${DateFormat('dd/MM/yyyy').format(_end)})';
    final returnsTitle =
        'Devoluciones (${DateFormat('dd/MM/yyyy').format(_start)} - ${DateFormat('dd/MM/yyyy').format(_end)})';
    final profitTitle =
        'Ganancias (${DateFormat('dd/MM/yyyy').format(_start)} - ${DateFormat('dd/MM/yyyy').format(_end)})';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reportes'),
        actions: [
          IconButton(
            tooltip: 'Seleccionar rango de fechas',
            onPressed: _pickRange,
            icon: const Icon(Icons.date_range),
          ),
          IconButton(
            tooltip: 'Refrescar',
            onPressed: _loadAll,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Ventas'),
            Tab(text: 'Devoluciones'),
            Tab(text: 'Ganancias'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildTabContent(
            title: salesTitle,
            chartData: _salesByDay,
            detailData: _salesDetail,
            total: _totalSales,
            color: Colors.indigo,
            exportBaseName: 'ventas_report',
          ),
          _buildTabContent(
            title: returnsTitle,
            chartData: _returnsByDay,
            detailData: _returnsDetail,
            total: _totalReturns,
            color: Colors.redAccent,
            exportBaseName: 'devoluciones_report',
          ),
          _buildTabContent(
            title: profitTitle,
            chartData: _profitByDay,
            detailData: _profitDetail,
            total: _totalProfit,
            color: Colors.green,
            exportBaseName: 'ganancias_report',
          ),
        ],
      ),
    );
  }
}

