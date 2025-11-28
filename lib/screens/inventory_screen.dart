import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:audioplayers/audioplayers.dart';
import '../helpers/database_helper.dart';
import 'add_product_screen.dart';

class InventoryScreen extends StatefulWidget {
  final Map<String, dynamic>? user;

  const InventoryScreen({super.key, this.user});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final dbHelper = DatabaseHelper.instance;
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _adjustmentTypes = [];
  final ImagePicker _picker = ImagePicker();

  bool get isAdmin => widget.user?['role'] == 'admin';

  @override
  void initState() {
    super.initState();
    _loadProducts();
    _loadAdjustmentTypes();
  }

  Future<void> _loadProducts() async {
    final products = await dbHelper.getAllProducts();
    setState(() => _products = products);
  }

  Future<void> _loadAdjustmentTypes() async {
    final types = await dbHelper.getAllAdjustmentTypes();
    setState(() => _adjustmentTypes = types);
  }

  Future<void> _confirmDeleteProduct(Map<String, dynamic> product) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar eliminación'),
        content: Text('¿Estás seguro que deseas eliminar "${product['name']}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Aceptar')),
        ],
      ),
    );

    if (confirm != true) return;

    bool canDelete = await dbHelper.canDeleteProduct(product['id']);

    if (!canDelete) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('No se puede eliminar este producto. Tiene stock o ya fue vendido.'),
            backgroundColor: Colors.redAccent),
      );
      return;
    }

    await dbHelper.deleteProduct(product['id']);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Producto eliminado correctamente.'), backgroundColor: Colors.green),
    );
    _loadProducts();
  }

  void _showImageZoom(File imageFile) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black87,
        insetPadding: const EdgeInsets.all(16),
        child: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: InteractiveViewer(
            panEnabled: true,
            minScale: 0.8,
            maxScale: 4.0,
            child: Image.file(imageFile, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }

  Future<void> _showProductDialog({Map<String, dynamic>? product}) async {
    final nameController = TextEditingController(text: product?['name']);
    final priceController = TextEditingController(text: product?['price']?.toString());
    final costController = TextEditingController(text: product?['cost']?.toString());
    final stockController = TextEditingController(text: product?['stock']?.toString());
    final barcodeController = TextEditingController(text: product?['barcode']);
    File? imageFile = product?['imagePath'] != null ? File(product!['imagePath']) : null;

    final categories = await dbHelper.getAllCategories();
    int? selectedCategoryId = product?['categoryId'] ?? (categories.isNotEmpty ? categories.first['id'] : null);

    final units = await dbHelper.getAllUnits();
    int? selectedUnitId = product?['unitId'] ?? (units.isNotEmpty ? units.first['id'] : null);

    int? selectedAdjustmentTypeId = _adjustmentTypes.isNotEmpty ? _adjustmentTypes.first['id'] : null;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setStateDialog) {
          Future<void> scanBarcode() async {
            final code = await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
            );
            if (code != null) barcodeController.text = code;
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            title: Text(product == null ? 'Agregar producto' : 'Editar producto'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () async {
                      showModalBottomSheet(
                        context: context,
                        builder: (context) {
                          return SafeArea(
                            child: Wrap(
                              children: [
                                ListTile(
                                  leading: const Icon(Icons.photo_library, color: Colors.teal),
                                  title: const Text('Elegir de galería'),
                                  onTap: () async {
                                    final pickedFile = await _picker.pickImage(
                                        source: ImageSource.gallery, imageQuality: 80);
                                    if (pickedFile != null) setStateDialog(() => imageFile = File(pickedFile.path));
                                    Navigator.pop(context);
                                  },
                                ),
                                ListTile(
                                  leading: const Icon(Icons.photo_camera, color: Colors.teal),
                                  title: const Text('Tomar foto'),
                                  onTap: () async {
                                    final pickedFile =
                                    await _picker.pickImage(source: ImageSource.camera, imageQuality: 80);
                                    if (pickedFile != null) setStateDialog(() => imageFile = File(pickedFile.path));
                                    Navigator.pop(context);
                                  },
                                ),
                                if (imageFile != null)
                                  ListTile(
                                    leading: const Icon(Icons.zoom_in, color: Colors.blueAccent),
                                    title: const Text('Ver imagen'),
                                    onTap: () {
                                      Navigator.pop(context);
                                      _showImageZoom(imageFile!);
                                    },
                                  ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                    child: CircleAvatar(
                      radius: 50,
                      backgroundColor: Colors.grey[200],
                      backgroundImage: imageFile != null ? FileImage(imageFile!) : null,
                      child: imageFile == null
                          ? const Icon(Icons.add_a_photo, size: 30, color: Colors.teal)
                          : null,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Nombre')),
                  TextField(
                      controller: priceController,
                      decoration: const InputDecoration(labelText: 'Precio'),
                      keyboardType: TextInputType.number),
                  TextField(
                      controller: costController,
                      decoration: const InputDecoration(labelText: 'Costo del producto'),
                      keyboardType: TextInputType.number),
                  TextField(
                      controller: stockController,
                      decoration: const InputDecoration(labelText: 'Stock'),
                      keyboardType: TextInputType.number),
                  DropdownButtonFormField<int>(
                    decoration: const InputDecoration(labelText: 'Categoría'),
                    value: selectedCategoryId,
                    items: categories
                        .map((cat) => DropdownMenuItem<int>(value: cat['id'], child: Text(cat['name'])))
                        .toList(),
                    onChanged: (value) => setStateDialog(() => selectedCategoryId = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    decoration: const InputDecoration(labelText: 'Unidad'),
                    value: selectedUnitId,
                    items: units
                        .map((unit) => DropdownMenuItem<int>(value: unit['id'], child: Text(unit['name'])))
                        .toList(),
                    onChanged: (value) => setStateDialog(() => selectedUnitId = value),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: barcodeController,
                          decoration: const InputDecoration(labelText: 'Código de barras'),
                        ),
                      ),
                      IconButton(icon: const Icon(Icons.qr_code_scanner, color: Colors.teal), onPressed: scanBarcode),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                onPressed: () async {
                  if (nameController.text.isEmpty ||
                      priceController.text.isEmpty ||
                      costController.text.isEmpty ||
                      stockController.text.isEmpty ||
                      selectedCategoryId == null ||
                      selectedUnitId == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Complete todos los campos')),
                    );
                    return;
                  }

                  // REDUCCIÓN DE STOCK
                  // REDUCCIÓN DE STOCK
                  if (product != null) {
                    double oldStock = (product['stock'] ?? 0).toDouble();
                    double newStock = double.tryParse(stockController.text) ?? oldStock;

                    if (newStock < oldStock) {
                      final result = await showDialog<Map<String, dynamic>>(
                        context: context,
                        builder: (context) {
                          final reasonController = TextEditingController();
                          // ✅ Por defecto tomamos el primer tipo de ajuste si existe
                          int? localAdjustmentTypeId = _adjustmentTypes.isNotEmpty ? _adjustmentTypes.first['id'] : null;

                          return StatefulBuilder(
                            builder: (context, setDialog) {
                              return AlertDialog(
                                title: const Text('Reducción de stock'),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Estás reduciendo el stock de ${product['name']} de $oldStock a $newStock.\nExplica la razón:',
                                    ),
                                    const SizedBox(height: 10),
                                    TextField(
                                      controller: reasonController,
                                      decoration: const InputDecoration(hintText: 'Ej: producto dañado'),
                                    ),
                                    const SizedBox(height: 10),
                                    DropdownButtonFormField<int>(
                                      value: localAdjustmentTypeId,
                                      decoration: const InputDecoration(labelText: 'Tipo de ajuste'),
                                      items: _adjustmentTypes
                                          .map((type) => DropdownMenuItem<int>(
                                        value: type['id'],
                                        child: Text(type['name']),
                                      ))
                                          .toList(),
                                      onChanged: (value) => setDialog(() => localAdjustmentTypeId = value),
                                    ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Cancelar'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () {
                                      if (reasonController.text.isEmpty) return; // ya no chequeamos null
                                      Navigator.pop(context, {
                                        'reason': reasonController.text,
                                        'adjustmentTypeId': localAdjustmentTypeId, // ⚡ siempre tendrá valor
                                      });
                                    },
                                    child: const Text('Aceptar'),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      );


                      if (result == null) return; // Usuario canceló
                      if (result != null) {

                        await dbHelper.insertInventoryAdjustment(
                          productId: product['id'],
                          productName: product['name'],
                          oldStock: (product['stock'] ?? 0).toDouble(),
                          newStock: newStock.toDouble(),
                          reason: result['reason'],
                          userId: widget.user?['id'] ?? 0,
                          adjustmentTypeId: result['adjustmentTypeId'],
                        );
                      }

                    }
                  }


                  // AGREGAR O ACTUALIZAR PRODUCTO
                  if (product == null) {
                    await dbHelper.insertProduct(
                      name: nameController.text,
                      price: double.parse(priceController.text),
                      cost: double.parse(costController.text),
                      stock: int.parse(stockController.text),
                      categoryId: selectedCategoryId!,
                      unitId: selectedUnitId!,
                      barcode: barcodeController.text,
                      imagePath: imageFile?.path,
                    );
                  } else {
                    await dbHelper.updateProduct(
                      product['id'],
                      nameController.text,
                      double.parse(priceController.text),
                      int.parse(stockController.text),
                      selectedCategoryId!,
                      barcode: barcodeController.text,
                      imagePath: imageFile?.path,
                      cost: double.parse(costController.text),
                      unitId: selectedUnitId!,
                    );
                  }

                  Navigator.pop(context);
                  _loadProducts();
                },
                child: Text(product == null ? 'Agregar' : 'Actualizar'),
              ),
            ],
          );
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventario'),
        backgroundColor: Colors.teal,
        actions: [
          if (isAdmin)
            IconButton(
              icon: const Icon(Icons.add),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => AddProductScreen(user: widget.user)),
                ).then((_) => _loadProducts());
              },
            ),
        ],
      ),
      body: _products.isEmpty
          ? const Center(child: Text('No hay productos registrados'))
          : ListView.builder(
        itemCount: _products.length,
        itemBuilder: (context, index) {
          final p = _products[index];
          final isOutOfStock = (p['stock'] ?? 0) == 0;

          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: isOutOfStock ? Colors.red[50] : null,
            child: ListTile(
              leading: GestureDetector(
                onTap: p['imagePath'] != null ? () => _showImageZoom(File(p['imagePath'])) : null,
                child: p['imagePath'] != null
                    ? CircleAvatar(backgroundImage: FileImage(File(p['imagePath'])))
                    : const CircleAvatar(
                  backgroundColor: Colors.teal,
                  child: Icon(Icons.inventory, color: Colors.white),
                ),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      p['name'],
                      style: TextStyle(
                          color: isOutOfStock ? Colors.red : Colors.black,
                          fontWeight: isOutOfStock ? FontWeight.bold : FontWeight.normal),
                    ),
                  ),
                  if (isOutOfStock) const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 20),
                ],
              ),
              subtitle: Text(
                  'Precio: \$${p['price']} • Costo: \$${p['cost']} • Stock: ${p['stock']} • Unidad: ${p['unitName'] ?? ""}',
                  style: TextStyle(color: isOutOfStock ? Colors.red[700] : Colors.black87)),
              trailing: isAdmin
                  ? PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') _showProductDialog(product: p);
                  if (value == 'delete') _confirmDeleteProduct(p);
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Editar')),
                  PopupMenuItem(value: 'delete', child: Text('Eliminar')),
                ],
              )
                  : null,
            ),
          );
        },
      ),
    );
  }
}

// Pantalla escaneo de código
class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({super.key});

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  final MobileScannerController _controller = MobileScannerController();
  final AudioPlayer _player = AudioPlayer();
  bool _found = false;

  Future<void> _playBeep() async {
    try {
      await _player.play(AssetSource('sounds/beep.mp3'));
    } catch (e) {
      debugPrint('Error reproduciendo sonido: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Escanear código de barras'), backgroundColor: Colors.teal),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (barcodeCapture) async {
              if (_found) return;
              final code = barcodeCapture.barcodes.first.rawValue;
              if (code != null && code.isNotEmpty) {
                _found = true;
                await _playBeep();
                Navigator.pop(context, code);
              }
            },
          ),
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.teal, width: 3),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
