import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../helpers/database_helper.dart';

class SalesHistoryScreen extends StatefulWidget {
  const SalesHistoryScreen({super.key});

  @override
  State<SalesHistoryScreen> createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends State<SalesHistoryScreen> {
  final dbHelper = DatabaseHelper.instance;
  List<Map<String, dynamic>> _sales = [];
  DateTimeRange? _selectedRange;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadSales();
  }

  Future<void> _loadSales({DateTimeRange? range}) async {
    setState(() => _isLoading = true);
    try {
      DateTime start = range?.start ?? DateTime(2000);
      DateTime end = range?.end ?? DateTime.now();

      if (range != null && range.start == range.end) {
        start = DateTime(range.start.year, range.start.month, range.start.day, 0, 0, 0);
        end = DateTime(range.end.year, range.end.month, range.end.day, 23, 59, 59);
      }

      final sales = await dbHelper.getSalesByDateRange(start, end);
      setState(() => _sales = sales);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al cargar ventas: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 1)),
      initialDateRange: _selectedRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 7)),
            end: now,
          ),
      locale: const Locale('es', 'ES'),
      helpText: 'Seleccionar rango de fechas',
    );

    if (range != null) {
      setState(() => _selectedRange = range);
      _loadSales(range: range);
    }
  }

  String _formatDate(String date) {
    final parsed = DateTime.tryParse(date);
    return parsed != null
        ? DateFormat('dd/MM/yyyy – HH:mm').format(parsed)
        : date;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historial de Ventas'),
        backgroundColor: Colors.indigo,
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range, color: Colors.white, size: 30),
            onPressed: _pickDateRange,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _sales.isEmpty
          ? const Center(
        child: Text(
          'No hay ventas registradas en este rango.',
          style: TextStyle(fontSize: 16, color: Colors.black54),
        ),
      )
          : ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _sales.length,
        itemBuilder: (context, index) {
          final sale = _sales[index];
          final dateStr = (sale['date'] ?? '').toString();
          final formattedDate = _formatDate(dateStr);
          final totalValue = (sale['total'] ?? 0).toDouble();
          final totalStr = totalValue.toStringAsFixed(2);
          final paymentType = (sale['payment_type'] ?? 'Desconocido').toString();

          return Card(
            elevation: 3,
            margin: const EdgeInsets.symmetric(vertical: 6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListTile(
              leading: const Icon(Icons.receipt_long, color: Colors.indigo, size: 32),
              title: Text(
                'Venta #${sale['id']}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              subtitle: Text(
                'Fecha: $formattedDate\nTotal: \$$totalStr\nPago: $paymentType',
                style: const TextStyle(fontSize: 14, color: Colors.deepOrange),
              ),
              trailing: const Icon(Icons.arrow_forward_ios, color: Colors.indigo),
              onTap: () => _showSaleDetails(sale['id']),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _pickDateRange,
        label: const Text('Filtrar por fecha', style: TextStyle(color: Colors.white)),
        icon: const Icon(Icons.filter_alt, color: Colors.white),
        backgroundColor: Colors.indigo,
      ),
    );
  }

  Future<void> _showSaleDetails(int saleId) async {
    try {
      final details = await dbHelper.getSaleDetails(saleId);
      final saleInfo = await dbHelper.getSaleWithUser(saleId);

      final paymentType = (saleInfo?['payment_type'] ?? 'Desconocido').toString();
      final username = (saleInfo?['username'] ?? 'Desconocido').toString();
      final saleDate = _formatDate((saleInfo?['date'] ?? '').toString());

      double totalFactura = 0.0;
      for (var d in details) {
        totalFactura += (d['price'] ?? 0) * (d['quantity'] ?? 0);
      }

      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Text('Detalles de Venta #$saleId'),
          content: details.isEmpty
              ? const Text('No hay detalles para esta venta.')
              : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('🧍‍♂️ Vendedor: $username', style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('📅 Fecha: $saleDate'),
              Text('💳 Tipo de pago: $paymentType',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange)),
              const Divider(),
              SizedBox(
                width: double.maxFinite,
                height: 250,
                child: ListView.builder(
                  itemCount: details.length,
                  itemBuilder: (context, index) {
                    final d = details[index];

                    // Columna correcta de imagen en tu DB
                    final imagePath = d['image'] ?? d['imagePath'] ?? '';

                    return ListTile(
                      leading: imagePath.isNotEmpty && File(imagePath).existsSync()
                          ? GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => ImageZoomScreen(imagePath)),
                          );
                        },
                        child: Hero(
                          tag: imagePath,
                          child: Image.file(File(imagePath), width: 40, height: 40, fit: BoxFit.cover),
                        ),
                      )
                          : const Icon(Icons.image_not_supported, size: 40, color: Colors.grey),
                      title: Text(d['productName'] ?? 'Producto'),
                      subtitle: Text('Cantidad: ${d['quantity']} • Precio: \$${d['price']}  • U/M: ${d['unit_name']}'),
                    );
                  },
                ),
              ),
              const Divider(),
              Text('💵 Total de factura: \$${totalFactura.toStringAsFixed(2)}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al cargar detalles: $e'), backgroundColor: Colors.red),
      );
    }
  }
}

class ImageZoomScreen extends StatelessWidget {
  final String imagePath;
  const ImageZoomScreen(this.imagePath, {super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Center(
          child: Hero(
            tag: imagePath,
            child: InteractiveViewer(
              maxScale: 5.0,
              child: Image.file(File(imagePath)),
            ),
          ),
        ),
      ),
    );
  }
}
