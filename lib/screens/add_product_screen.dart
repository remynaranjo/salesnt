import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../helpers/database_helper.dart';
import 'package:audioplayers/audioplayers.dart';

class AddProductScreen extends StatefulWidget {
  final String? prefilledBarcode;
  final Map<String, dynamic>? user; // Usuario actual

  const AddProductScreen({super.key, this.prefilledBarcode, this.user});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final dbHelper = DatabaseHelper.instance;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _costController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _stockController = TextEditingController();
  final TextEditingController _barcodeController = TextEditingController();

  File? _image;
  bool _isSaving = false;
  bool _isScanning = false;

  // Categorías y unidades
  List<Map<String, dynamic>> _categories = [];
  int? _selectedCategoryId;

  List<Map<String, dynamic>> _units = [];
  int? _selectedUnitId;

  // Tipos de ajuste
  List<Map<String, dynamic>> _adjustmentTypes = [];
  int? _selectedAdjustmentTypeId;

  int? _existingProductId;

  final AudioPlayer _player = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _loadUnits();
    _loadAdjustmentTypes();

    if (widget.prefilledBarcode != null) {
      _barcodeController.text = widget.prefilledBarcode!;
      _fillProductByBarcode(widget.prefilledBarcode!);
    }
  }

  Future<void> _loadCategories() async {
    final categories = await dbHelper.getAllCategories();
    setState(() {
      _categories = categories;
      if (categories.isNotEmpty) _selectedCategoryId = categories.first['id'];
    });
  }

  Future<void> _loadUnits() async {
    final units = await dbHelper.getAllUnits();
    setState(() {
      _units = units;
      if (units.isNotEmpty) _selectedUnitId = units.first['id'];
    });
  }

  Future<void> _loadAdjustmentTypes() async {
    final types = await dbHelper.getAllAdjustmentTypes();
    setState(() {
      _adjustmentTypes = types;
      if (types.isNotEmpty) _selectedAdjustmentTypeId = types.first['id'];
    });
  }

  Future<void> _fillProductByBarcode(String barcode) async {
    final existingProducts = await dbHelper.getProductByBarcodeC(barcode);
    if (existingProducts.isNotEmpty) {
      final product = existingProducts.first;
      setState(() {
        _existingProductId = product['id'];
        _nameController.text = product['name'] ?? '';
        _costController.text = (product['cost'] ?? '').toString();
        _priceController.text = (product['price'] ?? '').toString();
        _stockController.text = (product['stock'] ?? '').toString();
        _selectedCategoryId = product['categoryId'];
        _selectedUnitId = product['unitId'];
        if (product['imagePath'] != null) _image = File(product['imagePath']);
      });
    } else {
      _existingProductId = null;
    }
  }

  Future<void> _pickImage() async {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Colors.indigo),
                title: const Text('Tomar foto'),
                onTap: () async {
                  final picked =
                  await ImagePicker().pickImage(source: ImageSource.camera);
                  if (picked != null) setState(() => _image = File(picked.path));
                  Navigator.pop(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo, color: Colors.indigo),
                title: const Text('Elegir desde galería'),
                onTap: () async {
                  final picked =
                  await ImagePicker().pickImage(source: ImageSource.gallery);
                  if (picked != null) setState(() => _image = File(picked.path));
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _scanBarcode() async {
    setState(() => _isScanning = true);

    await showDialog(
      context: context,
      builder: (context) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Escanear Código de Barras'),
            backgroundColor: Colors.indigo,
          ),
          body: MobileScanner(
            onDetect: (capture) async {
              final barcode = capture.barcodes.first.rawValue ?? "";
              if (barcode.isNotEmpty) {
                await _playBeep();
                _barcodeController.text = barcode;
                await _fillProductByBarcode(barcode);
                Navigator.of(context).pop();
              }
            },
          ),
        );
      },
    );

    setState(() => _isScanning = false);
  }

  Future<void> _playBeep() async {
    try {
      await _player.play(AssetSource('sounds/beep.mp3'));
    } catch (e) {
      debugPrint('Error al reproducir beep: $e');
    }
  }

  // Función reutilizable para mostrar diálogo de ajuste de stock
  Future<Map<String, dynamic>?> _showStockAdjustmentDialog({
    required String title,
    required String productName,
    required double oldStock,
    required double newStock,
  }) async {
    final reasonController = TextEditingController();
    _selectedAdjustmentTypeId ??= _adjustmentTypes.isNotEmpty ? _adjustmentTypes.first['id'] : null;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
                'Producto: $productName\nStock anterior: $oldStock\nNuevo stock: $newStock\nExplica la razón:'),
            const SizedBox(height: 10),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                hintText: 'Ej: producto dañado, ajuste manual...',
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              value: _selectedAdjustmentTypeId,
              decoration: const InputDecoration(
                labelText: 'Tipo de Ajuste',
                border: OutlineInputBorder(),
              ),
              items: _adjustmentTypes
                  .map((type) => DropdownMenuItem<int>(
                value: type['id'],
                child: Text(type['name']),
              ))
                  .toList(),
              onChanged: (value) => setState(() => _selectedAdjustmentTypeId = value),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, null),
              child: const Text('Cancelar')),
          ElevatedButton(
              onPressed: () {
                if (reasonController.text.isEmpty || _selectedAdjustmentTypeId == null) return;
                Navigator.pop(context, {
                  'reason': reasonController.text,
                  'adjustmentTypeId': _selectedAdjustmentTypeId,
                });
              },
              child: const Text('Aceptar')),
        ],
      ),
    );

    return result;
  }

  Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedCategoryId == null || _selectedUnitId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Debe seleccionar categoría y unidad de medida antes de guardar.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final newStock = int.tryParse(_stockController.text) ?? 0;

      if (_existingProductId != null) {
        // Producto existente: verificar reducción de stock
        final existingProduct = await dbHelper.getProductById(id: _existingProductId!);
        final oldStock = existingProduct['stock'] ?? 0;

        if (newStock < oldStock) {
          // Mostrar diálogo de razón + tipo de ajuste
          final reasonController = TextEditingController();
          final reason = await showDialog<String>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Reducción de Stock'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                      'Estás reduciendo el stock de ${existingProduct['name']} de $oldStock a $newStock unidades.\nExplica la razón:'),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonController,
                    decoration: const InputDecoration(
                      hintText: 'Ejemplo: producto dañado, ajuste manual...',
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int>(
                    value: _selectedAdjustmentTypeId,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de Ajuste',
                      border: OutlineInputBorder(),
                    ),
                    items: _adjustmentTypes
                        .map((type) => DropdownMenuItem<int>(
                      value: type['id'],
                      child: Text(type['name']),
                    ))
                        .toList(),
                    onChanged: (value) => setState(() => _selectedAdjustmentTypeId = value),
                  ),
                ],
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, null),
                    child: const Text('Cancelar')),
                ElevatedButton(
                    onPressed: () =>
                        Navigator.pop(context, reasonController.text),
                    child: const Text('Aceptar')),
              ],
            ),
          );

          if (reason == null || reason.isEmpty || _selectedAdjustmentTypeId == null) {
            setState(() => _isSaving = false);
            return;
          }
          final userId = widget.user?['id'];
          if (userId == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Error: no hay usuario logueado')),
            );
            setState(() => _isSaving = false);
            return;
          }
// Guardar ajuste de inventario
          await dbHelper.insertInventoryAdjustment(
            productId: _existingProductId!,
            productName: existingProduct['name'],
            oldStock: oldStock.toDouble(),
            newStock: newStock.toDouble(),
            reason: reason!,
            userId: userId,
            adjustmentTypeId: _selectedAdjustmentTypeId!,
          );
        }

        // Actualizar producto existente
        await dbHelper.updateProduct(
          _existingProductId!,
          _nameController.text.trim(),
          double.tryParse(_priceController.text) ?? 0.0,
          newStock,
          _selectedCategoryId!,
          barcode: _barcodeController.text.trim(),
          imagePath: _image?.path,
          cost: double.tryParse(_costController.text) ?? 0.0,
          unitId: _selectedUnitId!,
        );

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Producto actualizado correctamente.'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        // Producto nuevo: solo insertar
        await dbHelper.insertProduct(
          name: _nameController.text.trim(),
          cost: double.tryParse(_costController.text) ?? 0.0,
          price: double.tryParse(_priceController.text) ?? 0.0,
          stock: newStock,
          categoryId: _selectedCategoryId!,
          unitId: _selectedUnitId!,
          barcode: _barcodeController.text.trim(),
          imagePath: _image?.path,
        );

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Producto agregado correctamente.'),
            backgroundColor: Colors.green,
          ),
        );
      }

      // Limpiar formulario
      if (mounted) {
        _nameController.clear();
        _costController.clear();
        _priceController.clear();
        _stockController.clear();
        _barcodeController.clear();
        setState(() {
          _image = null;
          _selectedCategoryId =
          _categories.isNotEmpty ? _categories.first['id'] : null;
          _selectedUnitId = _units.isNotEmpty ? _units.first['id'] : null;
          _existingProductId = null;
          _selectedAdjustmentTypeId =
          _adjustmentTypes.isNotEmpty ? _adjustmentTypes.first['id'] : null;
        });
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Error al guardar producto: $e'),
            backgroundColor: Colors.red),
      );
    } finally {
      setState(() => _isSaving = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Agregar Producto'),
        backgroundColor: Colors.indigo,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              // Código de barras
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _barcodeController,
                      decoration: const InputDecoration(
                        labelText: 'Código de Barras',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.qr_code_scanner, size: 32),
                    color: Colors.indigo,
                    onPressed: _isScanning ? null : _scanBarcode,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Nombre
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Nombre del Producto',
                  border: OutlineInputBorder(),
                ),
                validator: (value) =>
                value!.isEmpty ? 'Ingrese un nombre válido' : null,
              ),
              const SizedBox(height: 16),
              // Costo
              TextFormField(
                controller: _costController,
                decoration: const InputDecoration(
                  labelText: 'Costo del Producto',
                  border: OutlineInputBorder(),
                ),
                keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
                validator: (value) =>
                value!.isEmpty ? 'Ingrese el costo del producto' : null,
              ),
              const SizedBox(height: 16),
              // Precio
              TextFormField(
                controller: _priceController,
                decoration: const InputDecoration(
                  labelText: 'Precio de Venta',
                  border: OutlineInputBorder(),
                ),
                keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
                validator: (value) =>
                value!.isEmpty ? 'Ingrese un precio válido' : null,
              ),
              const SizedBox(height: 16),
              // Stock
              TextFormField(
                controller: _stockController,
                decoration: const InputDecoration(
                  labelText: 'Cantidad en Stock',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                validator: (value) =>
                value!.isEmpty ? 'Ingrese una cantidad válida' : null,
              ),
              const SizedBox(height: 16),
              // Categoría
              DropdownButtonFormField<int>(
                value: _selectedCategoryId,
                decoration: const InputDecoration(
                  labelText: 'Categoría',
                  border: OutlineInputBorder(),
                ),
                items: _categories
                    .map((cat) => DropdownMenuItem<int>(
                  value: cat['id'],
                  child: Text(cat['name']),
                ))
                    .toList(),
                onChanged: (value) => setState(() => _selectedCategoryId = value),
              ),
              const SizedBox(height: 16),
              // Unidad
              DropdownButtonFormField<int>(
                value: _selectedUnitId,
                decoration: const InputDecoration(
                  labelText: 'Unidad de Medida',
                  border: OutlineInputBorder(),
                ),
                items: _units
                    .map((unit) => DropdownMenuItem<int>(
                  value: unit['id'],
                  child: Text(unit['name']),
                ))
                    .toList(),
                onChanged: (value) => setState(() => _selectedUnitId = value),
              ),
              const SizedBox(height: 24),
              // Imagen
              GestureDetector(
                onTap: _pickImage,
                child: Container(
                  width: double.infinity,
                  height: 200,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey),
                    color: Colors.grey[100],
                  ),
                  child: _image == null
                      ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.camera_alt_outlined,
                              size: 60, color: Colors.grey),
                          SizedBox(height: 8),
                          Text('Tocar para agregar foto del producto',
                              style: TextStyle(color: Colors.grey)),
                        ],
                      ))
                      : ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(_image!, fit: BoxFit.cover),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _isSaving
                  ? const CircularProgressIndicator()
                  : ElevatedButton.icon(
                onPressed: _saveProduct,
                icon: const Icon(Icons.save),
                label: const Text('Guardar Producto'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  backgroundColor: Colors.indigo,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
