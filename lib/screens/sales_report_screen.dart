import 'dart:io';
import 'package:flutter/material.dart';
import '../helpers/database_helper.dart';

class SalesReportScreen extends StatefulWidget {
  const SalesReportScreen({super.key});

  @override
  State<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends State<SalesReportScreen> {
  final dbHelper = DatabaseHelper.instance;
  bool _isLoading = true;
  double _totalRevenue = 0.0;
  List<Map<String, dynamic>> _sales = [];
  Map<int, List<Map<String, dynamic>>> _saleItems = {};

  DateTime? _startDate;
  DateTime? _endDate;

  @override
  void initState() {
    super.initState();
    _loadSales();
  }

  Future<void> _pickDateRange() async {
    final initialDateRange = DateTimeRange(
      start: _startDate ?? DateTime.now(),
      end: _endDate ?? DateTime.now(),
    );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: initialDateRange,
      locale: const Locale('es', 'ES'),
      helpText: 'Seleccionar rango de fechas',
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
      _loadSales();
    }
  }

  Future<void> _loadSales() async {
    setState(() => _isLoading = true);
    final db = await dbHelper.database;

    List<Map<String, dynamic>> sales;

    if (_startDate != null && _endDate != null) {
      final start = DateTime(_startDate!.year, _startDate!.month, _startDate!.day, 0, 0, 0);
      final end = DateTime(_endDate!.year, _endDate!.month, _endDate!.day, 23, 59, 59);
      sales = await db.query(
        'sales',
        where: 'date BETWEEN ? AND ?',
        whereArgs: [start.toIso8601String(), end.toIso8601String()],
        orderBy: 'date DESC',
      );
    } else {
      sales = await db.query('sales', orderBy: 'date DESC');
    }

    final Map<int, List<Map<String, dynamic>>> saleItems = {};
    double totalRevenue = 0.0;

    for (var sale in sales) {
      totalRevenue += (sale['total'] ?? 0).toDouble();
      final items = await dbHelper.getSaleItems(sale['id']);
      List<Map<String, dynamic>> detailedItems = [];

      for (var item in items) {
    /*    final dbProduct = await db.query(
          'products',
          where: 'id = ?',
          whereArgs: [item['productId']],
        ); */
        final dbProduct = await db.rawQuery('''
            SELECT 
                  p.*, 
                  u.name AS unit_name
                 FROM products p
                 LEFT JOIN units u ON p.unitId = u.id
                 WHERE p.id = ?
                  ''', [item['productId']]);

        if (dbProduct.isNotEmpty) {
          final product = dbProduct.first;
          detailedItems.add({
            'name': product['name'],
            'imagePath': product['imagePath'],
            'quantity': item['quantity'],
            'price': item['price'],
            'unit_name': product['unit_name'] ?? 'Sin unidad',
            'subtotal': item['quantity'] * item['price'],
          });
        }
      }

      saleItems[sale['id']] = detailedItems;
    }

    setState(() {
      _sales = sales;
      _saleItems = saleItems;
      _totalRevenue = totalRevenue;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final rangeText = _startDate != null && _endDate != null
        ? '(${_startDate!.day}/${_startDate!.month}/${_startDate!.year} - ${_endDate!.day}/${_endDate!.month}/${_endDate!.year})'
        : '(todas las fechas)';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reporte de Ventas'),
        backgroundColor: Colors.teal,
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_alt, color: Colors.white, size: 30),
            onPressed: _pickDateRange,
            tooltip: 'Filtrar por rango de fechas',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _sales.isEmpty
          ? const Center(child: Text('No hay ventas registradas.'))
          : Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Card(
              color: Colors.teal,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total de ingresos:',
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '\$${_totalRevenue.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 18,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      rangeText,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: _sales.length,
              itemBuilder: (context, index) {
                final sale = _sales[index];
                final saleId = sale['id'];
                final date = sale['date'] ?? 'Desconocida';
                final total = (sale['total'] ?? 0).toDouble().toStringAsFixed(2);
                final items = _saleItems[saleId] ?? [];
                final paymentType = sale['payment_type'] ?? 'Desconocido';

                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: ExpansionTile(
                    title: Text('Venta #$saleId'),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Fecha: ${dbHelper.formatDate(date)}'),
                        Text('Pago: $paymentType', style: const TextStyle(color: Colors.deepOrange)),
                      ],
                    ),
                    trailing: Text(
                      '\$$total',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                    children: items.isEmpty
                        ? [
                      const Padding(
                        padding: EdgeInsets.all(8.0),
                        child: Text('Sin productos'),
                      ),
                    ]
                        : items.map((item) {
                      final imagePath = item['imagePath'];
                      return ListTile(
                        leading: imagePath != null && File(imagePath).existsSync()
                            ? GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ImageZoomScreen(imagePath),
                              ),
                            );
                          },
                          child: Hero(
                            tag: imagePath,
                            child: CircleAvatar(
                              backgroundImage: FileImage(File(imagePath)),
                            ),
                          ),
                        )
                            : const CircleAvatar(
                          backgroundColor: Colors.teal,
                          child: Icon(Icons.image, color: Colors.white),
                        ),
                        title: Text(item['name'] ?? 'Producto'),
                        subtitle: Text('Cantidad: ${item['quantity']}  •  Precio: \$${item['price']}  •  U/M: ${item['unit_name']} '),
                        trailing: Text(
                          '\$${item['subtotal'].toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      );
                    }).toList(),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Pantalla para ver imágenes con zoom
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


