import 'dart:io';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../helpers/database_helper.dart';

class AddWarrantyScreen extends StatefulWidget {
  const AddWarrantyScreen({super.key});

  @override
  State<AddWarrantyScreen> createState() => _AddWarrantyScreenState();
}

class _AddWarrantyScreenState extends State<AddWarrantyScreen> {
  final dbHelper = DatabaseHelper.instance;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _customerNameController = TextEditingController();
  final TextEditingController _customerCIController = TextEditingController();
  final TextEditingController _customerPhoneController = TextEditingController();

  List<Map<String, dynamic>> _suggestions = [];
  Map<String, dynamic>? _selectedProduct;
  String _warrantyType = '1 mes';
  final List<String> _warrantyOptions = [
    '1 mes', '2 meses', '3 meses', '6 meses', '1 año', '2 años', '3 años', '5 años'
  ];
  bool _isScanning = false;

  Future<void> _updateSuggestions(String input) async {
    if (input.trim().isEmpty) {
      setState(() => _suggestions.clear());
      return;
    }

    final results = await dbHelper.searchProductsByName(input);
    setState(() => _suggestions = results.take(5).toList());
  }

  Future<void> _scanProduct() async {
    setState(() => _isScanning = true);

    await showDialog(
      context: context,
      builder: (context) {
        return Scaffold(
          appBar: AppBar(title: const Text('Escanear producto')),
          body: MobileScanner(
            onDetect: (capture) async {
              final barcode = capture.barcodes.first.rawValue ?? "";
              if (barcode.isNotEmpty) {
                Navigator.of(context).pop();
                await _handleBarcode(barcode);
              }
            },
          ),
        );
      },
    );

    setState(() => _isScanning = false);
  }

  Future<void> _handleBarcode(String barcode) async {
    final product = await dbHelper.getProductByBarcode(barcode);
    if (product != null) {
      setState(() {
        _selectedProduct = product;
        _searchController.text = product['name'];
        _suggestions.clear();
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Producto no encontrado')),
      );
    }
  }

  Future<void> _saveWarranty() async {
    if (_selectedProduct == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona un producto')),
      );
      return;
    }
    if (_customerNameController.text.trim().isEmpty ||
        _customerPhoneController.text.trim().isEmpty ||
        _customerCIController.text.trim().isEmpty ) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa nombre, teléfono del cliente y Carné de identidad')),
      );
      return;
    }

    final now = DateTime.now().toIso8601String();

    try {
      await dbHelper.insertWarranty(
        productId: _selectedProduct!['id'],
        date: now,
        warrantyType: _warrantyType,
        customerName: _customerNameController.text.trim(),
        customerPhone: _customerPhoneController.text.trim(),
        customerCI: _customerCIController.text.trim(),
      );

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Garantía registrada')),
      );

      setState(() {
        _selectedProduct = null;
        _searchController.clear();
        _customerNameController.clear();
        _customerPhoneController.clear();
        _customerCIController.clear();
        _warrantyType = '1 mes';
      });
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar garantía: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Registrar Garantía'),
        actions: [
          IconButton(icon: const Icon(Icons.save), onPressed: _saveWarranty),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // 🔹 Escanear o buscar producto
            ElevatedButton.icon(
              onPressed: _isScanning ? null : _scanProduct,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Escanear Producto'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                labelText: 'Buscar producto por nombre o código',
                border: OutlineInputBorder(),
              ),
              onChanged: _updateSuggestions,
            ),
            if (_suggestions.isNotEmpty)
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _suggestions.length,
                  itemBuilder: (context, index) {
                    final prod = _suggestions[index];
                    return ListTile(
                      title: Text(prod['name']),
                      subtitle: Text('Código: ${prod['barcode'] ?? '-'}'),
                      onTap: () {
                        setState(() {
                          _selectedProduct = prod;
                          _searchController.text = prod['name'];
                          _suggestions.clear();
                        });
                      },
                    );
                  },
                ),
              ),
            const SizedBox(height: 20),

            // 🔹 Mostrar producto seleccionado
            if (_selectedProduct != null)
              Card(
                child: ListTile(
                  leading: _selectedProduct!['imagePath'] != null &&
                      File(_selectedProduct!['imagePath']).existsSync()
                      ? Image.file(File(_selectedProduct!['imagePath']), width: 50)
                      : const Icon(Icons.image),
                  title: Text(_selectedProduct!['name']),
                  subtitle: Text('Código: ${_selectedProduct!['barcode'] ?? '-'}'),
                ),
              ),
            const SizedBox(height: 20),

            // 🔹 Tipo de garantía
            DropdownButtonFormField<String>(
              value: _warrantyType,
              items: _warrantyOptions
                  .map((w) => DropdownMenuItem(value: w, child: Text(w)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _warrantyType = v);
              },
              decoration: const InputDecoration(
                labelText: 'Tipo de garantía',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),

            // 🔹 Datos del cliente
            TextField(
              controller: _customerNameController,
              decoration: const InputDecoration(
                labelText: 'Nombre del cliente',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _customerCIController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Carné de identidad',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _customerPhoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Teléfono del cliente',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),

            // 🔹 Botón guardar
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _saveWarranty,
                icon: const Icon(Icons.save),
                label: const Text('Registrar Garantía'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
