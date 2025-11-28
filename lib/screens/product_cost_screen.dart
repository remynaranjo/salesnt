import 'package:flutter/material.dart';
import '../helpers/database_helper.dart';

class ProductCostScreen extends StatefulWidget {
  final int? existingCostId; // para edición
  final int? productId;      // para nueva ficha

  const ProductCostScreen({super.key, this.existingCostId, this.productId});

  @override
  State<ProductCostScreen> createState() => _ProductCostScreenState();
}

class _ProductCostScreenState extends State<ProductCostScreen> {
  final dbHelper = DatabaseHelper.instance;

  List<Map<String, dynamic>> products = [];
  Map<String, dynamic>? selectedProduct;
  int? selectedProductId;

  final TextEditingController laborCostController = TextEditingController();
  final List<Map<String, dynamic>> ingredients = [];
  final List<Map<String, dynamic>> otherCosts = [];

  double totalCost = 0.0;

  @override
  void initState() {
    super.initState();
    _loadProducts();
    if (widget.existingCostId != null) {
      _loadExistingCost(widget.existingCostId!);
    }
  }

  Future<void> _loadProducts() async {
    products = await dbHelper.getAllProducts(); // método que devuelve todos los productos
    if (widget.productId != null) {
      selectedProductId = widget.productId;
      selectedProduct = products.firstWhere((p) => p['id'] == widget.productId);
    }
    setState(() {});
  }

  Future<void> _loadExistingCost(int costId) async {
    final cost = await dbHelper.getProductCost(costId);
    if (cost == null) return;

    selectedProductId = cost['productId'];
    selectedProduct = (await dbHelper.getAllProducts())
        .firstWhere((p) => p['id'] == selectedProductId);

    laborCostController.text = (cost['labor_cost'] ?? 0).toStringAsFixed(2);
    totalCost = (cost['total_cost'] ?? 0).toDouble();

    ingredients.clear();
    ingredients.addAll(await dbHelper.getProductIngredients(costId));

    otherCosts.clear();
    otherCosts.addAll(await dbHelper.getProductOtherCosts(costId));

    setState(() {});
  }

  void _calculateTotal() {
    double labor = double.tryParse(laborCostController.text) ?? 0;
    double ingredientsCost = ingredients.fold(0, (sum, i) => sum + (i['cost'] ?? 0));
    double otherCost = otherCosts.fold(0, (sum, o) => sum + (o['cost'] ?? 0));
    setState(() {
      totalCost = labor + ingredientsCost + otherCost;
    });
  }

  Future<void> _saveCostSheet() async {
    if (selectedProductId == null) return;

    double labor = double.tryParse(laborCostController.text) ?? 0;

    int costId;
    if (widget.existingCostId != null) {
      costId = widget.existingCostId!;
      await dbHelper.updateProductCosto(
        id: costId,
        laborCost: labor,
        ingredients: ingredients,
        otherCosts: otherCosts,
        totalCost: totalCost,
      );
    } else {
      costId = await dbHelper.insertProductCost(
        productId: selectedProductId!,
        laborCost: labor,
        totalCost: totalCost,
      );

      for (var ing in ingredients) {
        await dbHelper.insertProductIngredient(
          productCostId: costId,
          name: ing['name'],
          quantity: ing['quantity'],
          unit: ing['unit'],
          cost: ing['cost'],
        );
      }

      for (var o in otherCosts) {
        await dbHelper.insertProductOtherCost(
          productCostId: costId,
          name: o['name'],
          cost: o['cost'],
        );
      }
    }

    Navigator.pop(context, true); // salir de la pantalla
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existingCostId != null ? 'Editar Ficha de Costo' : 'Nueva Ficha de Costo'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButton<int>(
              value: selectedProductId,
              hint: const Text('Seleccionar Producto'),
              isExpanded: true,
              items: products.map((p) {
                return DropdownMenuItem<int>(
                  value: p['id'],
                  child: Text(p['name']),
                );
              }).toList(),
              onChanged: (val) {
                setState(() {
                  selectedProductId = val!;
                  selectedProduct = products.firstWhere((p) => p['id'] == val);
                });
              },
            ),
            const SizedBox(height: 16),

            // Labor
            TextFormField(
              controller: laborCostController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Costo de mano de obra', border: OutlineInputBorder()),
              onChanged: (_) => _calculateTotal(),
            ),
            const SizedBox(height: 16),

            // Ingredientes
            const Text('Ingredientes', style: TextStyle(fontWeight: FontWeight.bold)),
            ...ingredients.asMap().entries.map((entry) {
              int idx = entry.key;
              var ing = entry.value;
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  title: TextFormField(
                    initialValue: ing['name'],
                    decoration: const InputDecoration(labelText: 'Nombre'),
                    onChanged: (val) => ing['name'] = val,
                  ),
                  subtitle: Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: ing['quantity'].toString(),
                          decoration: const InputDecoration(labelText: 'Cantidad'),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (val) => ing['quantity'] = double.tryParse(val) ?? 0,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          initialValue: ing['unit'] ?? '',
                          decoration: const InputDecoration(labelText: 'Unidad'),
                          onChanged: (val) => ing['unit'] = val,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          initialValue: ing['cost'].toString(),
                          decoration: const InputDecoration(labelText: 'Costo'),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (val) {
                            ing['cost'] = double.tryParse(val) ?? 0;
                            _calculateTotal();
                          },
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () {
                          setState(() {
                            ingredients.removeAt(idx);
                            _calculateTotal();
                          });
                        },
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  ingredients.add({'name': '', 'quantity': 0.0, 'unit': '', 'cost': 0.0});
                });
              },
              child: const Text('Agregar Ingrediente'),
            ),
            const SizedBox(height: 16),

            // Otros costos
            const Text('Otros Costos', style: TextStyle(fontWeight: FontWeight.bold)),
            ...otherCosts.asMap().entries.map((entry) {
              int idx = entry.key;
              var o = entry.value;
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  title: TextFormField(
                    initialValue: o['name'],
                    decoration: const InputDecoration(labelText: 'Nombre'),
                    onChanged: (val) => o['name'] = val,
                  ),
                  trailing: SizedBox(
                    width: 120,
                    child: TextFormField(
                      initialValue: o['cost'].toString(),
                      decoration: const InputDecoration(labelText: 'Costo'),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (val) {
                        o['cost'] = double.tryParse(val) ?? 0;
                        _calculateTotal();
                      },
                    ),
                  ),
                  leading: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () {
                      setState(() {
                        otherCosts.removeAt(idx);
                        _calculateTotal();
                      });
                    },
                  ),
                ),
              );
            }).toList(),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  otherCosts.add({'name': '', 'cost': 0.0});
                });
              },
              child: const Text('Agregar Otro Costo'),
            ),
            const SizedBox(height: 16),

            Text('Costo Total: \$${totalCost.toStringAsFixed(2)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),

            Center(
              child: ElevatedButton(
                onPressed: _saveCostSheet,
                child: const Text('Guardar Ficha de Costo'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
