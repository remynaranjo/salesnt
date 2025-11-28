import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';
import '../../helpers/database_helper.dart';

class InventoryAdjustmentsFilteredReportScreen extends StatefulWidget {
  const InventoryAdjustmentsFilteredReportScreen({super.key});

  @override
  State<InventoryAdjustmentsFilteredReportScreen> createState() =>
      _InventoryAdjustmentsFilteredReportScreenState();
}

class _InventoryAdjustmentsFilteredReportScreenState
    extends State<InventoryAdjustmentsFilteredReportScreen> {
  final dbHelper = DatabaseHelper.instance;
  bool _loading = true;
  List<Map<String, dynamic>> _adjustments = [];
  List<Map<String, dynamic>> _adjustmentTypes = [];
  int? _selectedAdjustmentTypeId;
  String? _selectedAdjustmentTypeName;
  DateTimeRange? _selectedRange;
  double _totalDifference = 0;

  @override
  void initState() {
    super.initState();
    _loadAdjustmentTypes();
  }

  Future<void> _loadAdjustmentTypes() async {
    final db = await dbHelper.database;
    final types =
    await db.rawQuery('SELECT id, name FROM adjustment_types ORDER BY name');
    setState(() {
      _adjustmentTypes = types;
    });
    await _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);

    String? startDate;
    String? endDate;
    if (_selectedRange != null) {
      startDate = DateFormat('yyyy-MM-dd HH:mm:ss').format(_selectedRange!.start);
      endDate = DateFormat('yyyy-MM-dd HH:mm:ss')
          .format(_selectedRange!.end.add(const Duration(hours: 23, minutes: 59, seconds: 59)));
    }

    final typeCondition =
    _selectedAdjustmentTypeId != null ? 'ia.adjustment_type_id = ?' : '1=1';
    final dateCondition =
    (startDate != null && endDate != null) ? 'AND ia.date BETWEEN ? AND ?' : '';

    final args = <dynamic>[];
    if (_selectedAdjustmentTypeId != null) args.add(_selectedAdjustmentTypeId);
    if (startDate != null && endDate != null) {
      args.addAll([startDate, endDate]);
    }

    final db = await dbHelper.database;
    final result = await db.rawQuery('''
      SELECT 
        strftime('%d/%m/%Y %H:%M', ia.date) AS date,
        ia.product_name AS productName,
        u.username AS userName,
        at.name AS adjustmentTypeName,
        ia.old_stock AS oldStock,
        ia.new_stock AS newStock,
       ABS(ia.new_stock - ia.old_stock) AS difference,
        ia.reason
      FROM inventory_adjustments ia
      LEFT JOIN users u ON ia.user_id = u.id
      LEFT JOIN adjustment_types at ON ia.adjustment_type_id = at.id
      WHERE $typeCondition $dateCondition
      ORDER BY datetime(ia.date) DESC
    ''', args);

    double totalDiff = 0;
    for (var row in result) {
      totalDiff += (row['difference'] as num?)?.toDouble() ?? 0.0;
    }

    setState(() {
      _adjustments = result;
      _totalDifference = totalDiff;
      _loading = false;
    });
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
      setState(() => _selectedRange = picked);
      await _loadData();
    }
  }

  Future<void> _selectAdjustmentType() async {
    final id = await showDialog<int>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Seleccionar tipo de ajuste'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: _adjustmentTypes.length,
            itemBuilder: (_, i) {
              final t = _adjustmentTypes[i];
              return ListTile(
                title: Text(t['name'] ?? ''),
                onTap: () => Navigator.pop(context, t['id'] as int),
              );
            },
          ),
        ),
      ),
    );

    if (id != null) {
      final type = _adjustmentTypes.firstWhere((e) => e['id'] == id);
      setState(() {
        _selectedAdjustmentTypeId = id;
        _selectedAdjustmentTypeName = type['name'];
      });
      await _loadData();
    }
  }

  Widget _buildTable() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowColor: MaterialStateProperty.all(Colors.grey[700]),
        headingTextStyle: const TextStyle(color: Colors.white),
        columns: const [
          DataColumn(label: Text('Fecha')),
          DataColumn(label: Text('Producto')),
          DataColumn(label: Text('Usuario')),
          DataColumn(label: Text('Antes')),
          DataColumn(label: Text('Después')),
          DataColumn(label: Text('Dif')),
          DataColumn(label: Text('Causa')),
        ],
        rows: _adjustments.map((a) {
          return DataRow(cells: [
            DataCell(Text(a['date'] ?? '')),
            DataCell(Text(a['productName'] ?? '')),
            DataCell(Text(a['userName'] ?? '')),
            DataCell(Text('${a['oldStock'] ?? 0}')),
            DataCell(Text('${a['newStock'] ?? 0}')),
            DataCell(Text('${a['difference'] ?? 0}')),
            DataCell(Text(a['reason'] ?? '')),
          ]);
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
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Guardar')),
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Compartir')),
          TextButton(onPressed: () => Navigator.pop(context, null), child: const Text('Cancelar')),
        ],
      ),
    );
  }

  Future<void> _exportCsv() async {
    final choice = await _confirmSaveOrShare();
    if (choice == null) return;

    final allData = [
      ['Fecha', 'Producto', 'Usuario', 'Antes', 'Después', 'Dif', 'Causa'],
      ..._adjustments.map((a) => [
        a['date'] ?? '',
        a['productName'] ?? '',
        a['userName'] ?? '',
        a['oldStock'] ?? 0,
        a['newStock'] ?? 0,
        a['difference'] ?? 0,
        a['reason'] ?? '',
      ])
    ];

    allData.add([]);
    allData.add(['TOTAL DIFERENCIA', '', '', '', '', _totalDifference, '']);

    final csvStr = allData.map((r) => r.map((v) => '"$v"').join(',')).join('\n');

    final filename =
        'reporte_ajustes_${_selectedAdjustmentTypeName ?? 'todos'}_${DateTime.now().millisecondsSinceEpoch}.csv';
    if (choice) {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final file = File('$dir/$filename');
      await file.writeAsString(csvStr);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('CSV guardado en: ${file.path}')));
    } else {
      final temp = await getTemporaryDirectory();
      final file = File('${temp.path}/$filename');
      await file.writeAsString(csvStr);
      await Share.shareXFiles([XFile(file.path)], text: 'Reporte de Ajustes de Inventario');
    }
  }

  Future<void> _exportPdf() async {
    final choice = await _confirmSaveOrShare();
    if (choice == null) return;

    final pdf = pw.Document();
    final title = 'Ajustes de Inventario - ${_selectedAdjustmentTypeName ?? 'Todos'}';
    final dateRange = _selectedRange != null
        ? 'Desde ${DateFormat('dd/MM/yyyy').format(_selectedRange!.start)} '
        'hasta ${DateFormat('dd/MM/yyyy').format(_selectedRange!.end)}'
        : '';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text(title, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          if (dateRange.isNotEmpty) pw.Text(dateRange),
          pw.SizedBox(height: 10),
          pw.Table.fromTextArray(
            headers: ['Fecha', 'Producto', 'Usuario', 'Antes', 'Después', 'Dif', 'Causa'],
            data: _adjustments.map((a) {
              return [
                a['date'] ?? '',
                a['productName'] ?? '',
                a['userName'] ?? '',
                '${a['oldStock'] ?? 0}',
                '${a['newStock'] ?? 0}',
                '${a['difference'] ?? 0}',
                a['reason'] ?? '',
              ];
            }).toList(),
            headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey700),
            cellStyle: const pw.TextStyle(fontSize: 9),
          ),
          pw.SizedBox(height: 10),
          pw.Text('Total diferencia: $_totalDifference',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );

    final bytes = await pdf.save();
    final filename =
        'reporte_ajustes_${_selectedAdjustmentTypeName ?? 'todos'}_${DateTime.now().millisecondsSinceEpoch}.pdf';

    if (choice) {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final file = File('$dir/$filename');
      await file.writeAsBytes(bytes);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF guardado en: ${file.path}')));
    } else {
      final temp = await getTemporaryDirectory();
      final file = File('${temp.path}/$filename');
      await file.writeAsBytes(bytes);
      await Share.shareXFiles([XFile(file.path)], text: 'Reporte de Ajustes de Inventario');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reporte de Ajustes de Inventario'),
        actions: [
          IconButton(icon: const Icon(Icons.category), onPressed: _selectAdjustmentType),
          IconButton(icon: const Icon(Icons.date_range), onPressed: _selectDateRange),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            if (_selectedAdjustmentTypeName != null)
              Text('Tipo de ajuste: $_selectedAdjustmentTypeName',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            if (_selectedRange != null)
              Text(
                'Rango: ${DateFormat('dd/MM/yyyy').format(_selectedRange!.start)} - ${DateFormat('dd/MM/yyyy').format(_selectedRange!.end)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            const SizedBox(height: 10),
            Expanded(child: _buildTable()),
            const SizedBox(height: 10),
            Text('Total diferencia: $_totalDifference',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.table_chart),
                  label: const Text('Exportar CSV'),
                  onPressed: _adjustments.isEmpty ? null : _exportCsv,
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('Exportar PDF'),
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
