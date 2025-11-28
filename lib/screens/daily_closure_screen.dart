import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../helpers/database_helper.dart';

class DailyClosureScreen extends StatefulWidget {
  const DailyClosureScreen({super.key});

  @override
  State<DailyClosureScreen> createState() => _DailyClosureScreenState();
}

class _DailyClosureScreenState extends State<DailyClosureScreen> {
  DateTime? fromDate;
  DateTime? toDate;
  int? selectedProductId;

  List<Map<String, dynamic>> products = [];
  List<Map<String, dynamic>> salesData = [];

  double totalEfectivo = 0;
  double totalTransferencia = 0;

  bool isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadProducts();
    _loadData();
  }

  Future<void> _loadProducts() async {
    final result = await DatabaseHelper.instance.getProductsSoldInRange(
      from: fromDate,
      to: toDate,
    );
    setState(() => products = result);
  }

  Future<void> _loadData() async {
    setState(() => isLoading = true);

    final result = await DatabaseHelper.instance.getDailyClosure(
      from: fromDate,
      to: toDate,
      productId: selectedProductId,
    );

    setState(() {
      salesData = List<Map<String, dynamic>>.from(result['salesData']);
      totalEfectivo = result['efectivo'];
      totalTransferencia = result['transferencia'];
      isLoading = false;
    });
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 1),
    );
    if (picked != null) {
      setState(() {
        if (isFrom) fromDate = picked; else toDate = picked;
      });
      _loadProducts();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cierre del Día'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 🔹 Filtros
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _pickDate(isFrom: true),
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Desde'),
                      child: Text(
                        fromDate != null
                            ? dateFormat.format(fromDate!)
                            : 'Hoy',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: () => _pickDate(isFrom: false),
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Hasta'),
                      child: Text(
                        toDate != null
                            ? dateFormat.format(toDate!)
                            : 'Hoy',
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // 🔹 Combo de productos
    DropdownButtonFormField<int?>(
    value: selectedProductId,
    decoration: const InputDecoration(labelText: 'Producto'),
    items: [
    DropdownMenuItem<int?>(
    value: null,
    child: Text('Todos los productos'),
    ),
    ...products.map((p) => DropdownMenuItem<int?>(
    value: p['id'] as int?,
    child: Text(p['name'] ?? 'Producto sin nombre'),
    )),
    ],
      onChanged: (value) {
        setState(() => selectedProductId = value);
        _loadData(); // ← ACTUALIZA DE INMEDIATO
      },
    ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.search),
              label: const Text('Buscar'),
            ),
            const SizedBox(height: 10),

            // 🔹 Resultados
            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : salesData.isEmpty
                  ? const Center(child: Text('No hay ventas registradas.'))
                  : ListView.builder(
                itemCount: salesData.length,
                itemBuilder: (context, index) {
                  final item = salesData[index];
                  return Card(
                    child: ListTile(
                      title: Text(item['productName']),
                      subtitle: Text(
                          'Vendidos: ${item['totalSold']}  |  Stock: ${item['stock']}'),
                    ),
                  );
                },
              ),
            ),

            // 🔹 Totales
            if (!isLoading)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(),
                  Text(
                    '💵 Total en Efectivo: \$${totalEfectivo.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '🏦 Total en Transferencia: \$${totalTransferencia.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
