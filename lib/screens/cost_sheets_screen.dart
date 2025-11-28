import 'package:flutter/material.dart';
import '../helpers/database_helper.dart';
import 'product_cost_screen.dart';

class CostSheetsScreen extends StatefulWidget {
  const CostSheetsScreen({super.key});

  @override
  State<CostSheetsScreen> createState() => _CostSheetsScreenState();
}

class _CostSheetsScreenState extends State<CostSheetsScreen> {
  final dbHelper = DatabaseHelper.instance;
  List<Map<String, dynamic>> costSheets = [];

  @override
  void initState() {
    super.initState();
    _loadCostSheets();
  }

  Future<void> _loadCostSheets() async {
    costSheets = await dbHelper.getAllProductCosts();
    setState(() {});
  }

  Future<void> _deleteCost(int id) async {
    await dbHelper.deleteProductCost(id);
    _loadCostSheets();
  }

  void _goToAddCost() async {
    bool? saved = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProductCostScreen()),
    );
    if (saved == true) _loadCostSheets();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fichas de Costo')),
      body: ListView.builder(
        itemCount: costSheets.length,
        itemBuilder: (_, idx) {
          final sheet = costSheets[idx];
          return Card(
            margin: const EdgeInsets.all(8),
            child: ListTile(
              title: Text('Producto ID: ${sheet['productId']}'),
              subtitle: Text('Costo total: \$${(sheet['total_cost'] ?? 0).toStringAsFixed(2)}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit, color: Colors.blue),
                    onPressed: () async {
                      bool? saved = await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => ProductCostScreen(existingCostId: sheet['id'])),
                      );
                      if (saved == true) _loadCostSheets();
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () => _deleteCost(sheet['id']),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _goToAddCost,
        child: const Icon(Icons.add),
      ),
    );
  }
}
