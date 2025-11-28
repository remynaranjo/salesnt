import 'dart:io';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../helpers/database_helper.dart';
import 'add_product_screen.dart';
import 'package:audioplayers/audioplayers.dart';

class SalesScreen extends StatefulWidget {
  final int userId;

  const SalesScreen({super.key, required this.userId});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  final dbHelper = DatabaseHelper.instance;
  final TextEditingController _manualSearchController = TextEditingController();
  final AudioPlayer _player = AudioPlayer();

  List<Map<String, dynamic>> _cart = [];
  List<Map<String, dynamic>> _suggestions = [];
  double _total = 0.0;
  bool _isScanning = false;

  // Tipo de pago
  String _paymentType = 'Efectivo';
  final List<String> _paymentOptions = ['Efectivo', 'Transferencia'];

  // QR de transferencia
  String? _businessQrPath;

  @override
  void initState() {
    super.initState();
    _loadBusinessQr();
  }

  Future<void> _loadBusinessQr() async {
    final info = await dbHelper.getBusinessInfo();
    setState(() {
      _businessQrPath = info != null ? info['qrPath'] : null;
    });
  }

  // Sonidos
  Future<void> _playBeep() async {
    try {
      await _player.play(AssetSource('sounds/beep.mp3'));
    } catch (e) {
      debugPrint('Error reproduciendo beep: $e');
    }
  }

  Future<void> _playError() async {
    try {
      await _player.play(AssetSource('sounds/error.mp3'));
    } catch (e) {
      debugPrint('Error reproduciendo error: $e');
    }
  }

  void _calculateTotal() {
    _total = _cart.fold(0.0, (sum, item) => sum + item['subtotal']);
  }

  void _removeFromCart(int index) {
    setState(() {
      _cart.removeAt(index);
      _calculateTotal();
    });
  }

  Future<void> _editQuantity(int index) async {
    final item = _cart[index];
    final controller = TextEditingController(text: item['quantity'].toString());

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Editar cantidad de ${item['name']}'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Cantidad'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          TextButton(
            onPressed: () {
              final qty = int.tryParse(controller.text) ?? 1;
              if (qty > 0) {
                setState(() {
                  _cart[index]['quantity'] = qty;
                  _cart[index]['subtotal'] = _cart[index]['price'] * qty;
                  _calculateTotal();
                });
              }
              Navigator.pop(context);
            },
            child: const Text('Actualizar'),
          ),
        ],
      ),
    );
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
      await _playBeep(); // sonido correcto
      _askQuantityAndAdd(product);
    } else {
      await _playError(); // sonido error

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Producto no encontrado. Redirigiendo para agregarlo...'),
            backgroundColor: Colors.orange,
          ),
        );

        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AddProductScreen(prefilledBarcode: barcode),
          ),
        );
      }
    }
  }

  Future<void> _askQuantityAndAdd(Map<String, dynamic> product) async {
    final controller = TextEditingController(text: '1');

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Agregar ${product['name']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (product['imagePath'] != null && File(product['imagePath']).existsSync())
              GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ImageZoomScreen(product['imagePath']!)),
                  );
                },
                child: Hero(
                  tag: product['imagePath']!,
                  child: Image.file(File(product['imagePath']!), height: 100),
                ),
              ),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Cantidad'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          TextButton(
            onPressed: () {
              final qty = int.tryParse(controller.text) ?? 1;
              if (qty > 0 && qty <= (product['stock'] ?? 0)) {
                setState(() {
                  _cart.add({
                    'productId': product['id'],
                    'name': product['name'],
                    'price': product['price'],
                    'quantity': qty,
                    'subtotal': product['price'] * qty,
                    'imagePath': product['imagePath'],
                  });
                  _calculateTotal();
                  _manualSearchController.clear();
                  _suggestions.clear();
                });
                Navigator.pop(context);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Cantidad inválida o sin stock')),
                );
              }
            },
            child: const Text('Agregar'),
          ),
        ],
      ),
    );
  }

  Future<void> _updateSuggestions(String input) async {
    if (input.trim().isEmpty) {
      setState(() => _suggestions.clear());
      return;
    }

    final results = await dbHelper.searchProductsByName(input);
    setState(() => _suggestions = results.take(5).toList());
  }

  Future<void> _saveSale() async {
    if (_cart.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay productos en la venta')),
      );
      return;
    }

    String? transferName;
    String? transferId;

    // Si el pago es por transferencia, mostrar cuadro de diálogo
    if (_paymentType == 'Transferencia') {
      final result = await showDialog<Map<String, String?>>(
        context: context,
        builder: (context) {
          final nameController = TextEditingController();
          final idController = TextEditingController();

          return AlertDialog(
            title: const Text('Datos de Transferencia'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nombre y Apellidos',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: idController,
                  decoration: const InputDecoration(
                    labelText: 'ID de Transferencia',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, null),
                child: const Text('Omitir'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, {
                  'name': nameController.text,
                  'id': idController.text,
                }),
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      );

      if (result != null) {
        transferName = result['name'];
        transferId = result['id'];
      }
    }

    final saleItems = _cart.map((item) {
      return {
        'productId': item['productId'],
        'quantity': item['quantity'],
        'price': item['price'],
      };
    }).toList();

    try {
      await dbHelper.insertSaleWithItems(
        widget.userId,
        _total,
        DateTime.now().toIso8601String(),
        saleItems,
        paymentType: _paymentType,
        transferName: transferName,
        transferId: transferId,
      );

      // 🔹 Reproducir sonido de venta exitosa
      try {
        await _player.play(AssetSource('sounds/caja.mp3'));
      } catch (e) {
        debugPrint('Error reproduciendo sonido de venta: $e');
      }

      setState(() {
        _cart.clear();
        _total = 0.0;
        _paymentType = 'Efectivo';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Venta registrada con éxito ✅')),
      );
    } catch (e) {
      try {
        await _player.play(AssetSource('sounds/error.mp3'));
      } catch (_) {}

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar la venta: $e')),
      );
    }
  }


  Future<void> _showQrFullScreen() async {
    final info = await dbHelper.getBusinessInfo();
    final qrPath = info?['qrCodePath'];

    if (qrPath == null || qrPath.isEmpty || !File(qrPath).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay QR disponible en  datos del Negocio'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.black,
          insetPadding: EdgeInsets.zero,
          child: Stack(
            children: [
              Center(
                child: Image.file(File(qrPath), fit: BoxFit.contain),
              ),
              Positioned(
                top: 40,
                right: 20,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'Cerrar',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nueva Venta'),
        actions: [IconButton(icon: const Icon(Icons.save), onPressed: _saveSale)],
      ),
      body: Column(
        children: [
          ElevatedButton.icon(
            onPressed: _isScanning ? null : _scanProduct,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Escanear Producto'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.indigo,
              foregroundColor: Colors.white,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              children: [
                TextField(
                  controller: _manualSearchController,
                  decoration: const InputDecoration(
                    labelText: 'Buscar por código o nombre',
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
                      boxShadow: [
                        BoxShadow(
                          color: Colors.grey.withOpacity(0.3),
                          blurRadius: 5,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _suggestions.length,
                      itemBuilder: (context, index) {
                        final prod = _suggestions[index];
                        return ListTile(
                          leading: prod['imagePath'] != null &&
                              File(prod['imagePath']).existsSync()
                              ? GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      ImageZoomScreen(prod['imagePath']!),
                                ),
                              );
                            },
                            child: Hero(
                              tag: prod['imagePath']!,
                              child: CircleAvatar(
                                backgroundImage:
                                FileImage(File(prod['imagePath']!)),
                              ),
                            ),
                          )
                              : const CircleAvatar(
                            backgroundColor: Colors.indigo,
                            child: Icon(Icons.image, color: Colors.white),
                          ),
                          title: Text(prod['name']),
                          subtitle: Text(
                              'Código: ${prod['barcode'] ?? '-'} • \$${prod['price']}'),
                          onTap: () => _askQuantityAndAdd(prod),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: _cart.isEmpty
                ? const Center(child: Text('No hay productos agregados'))
                : ListView.builder(
              itemCount: _cart.length,
              itemBuilder: (context, index) {
                final item = _cart[index];
                return ListTile(
                  leading: item['imagePath'] != null &&
                      File(item['imagePath']).existsSync()
                      ? GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              ImageZoomScreen(item['imagePath']!),
                        ),
                      );
                    },
                    child: Hero(
                      tag: item['imagePath']!,
                      child: CircleAvatar(
                        backgroundImage:
                        FileImage(File(item['imagePath']!)),
                      ),
                    ),
                  )
                      : const CircleAvatar(
                    backgroundColor: Colors.indigo,
                    child: Icon(Icons.image, color: Colors.white),
                  ),
                  title: Text('${item['name']} x${item['quantity']}'),
                  subtitle: Text('\$${item['price']} c/u'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.blue),
                        onPressed: () => _editQuantity(index),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () => _removeFromCart(index),
                      ),
                      Text('\$${item['subtotal'].toStringAsFixed(2)}'),
                    ],
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.orange.shade100,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade700, width: 2),
              ),
              child: Row(
                children: [
                  const Text(
                    'Tipo de pago:',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 12),
                  DropdownButton<String>(
                    value: _paymentType,
                    items: _paymentOptions
                        .map(
                          (p) => DropdownMenuItem(
                        value: p,
                        child: Text(
                          p,
                          style:
                          const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _paymentType = v);
                        if (v == 'Transferencia') {
                          _showQrFullScreen();
                        }
                      }
                    },

                    dropdownColor: Colors.orange.shade100,
                    underline: Container(height: 0),
                  ),
                ],
              ),
            ),
          ),
          Container(
            color: Colors.blueGrey.shade50,
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('TOTAL',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text('\$${_total.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 18)),
              ],
            ),
          ),
        ],
      ),
    );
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

/// Extensión para búsqueda
extension ProductSearchHelper on DatabaseHelper {
  Future<List<Map<String, dynamic>>> searchProductsByName(String query) async {
    final db = await database;
    return db.query(
      'products',
      where: 'name LIKE ? OR barcode LIKE ?',
      whereArgs: ['%$query%', '%$query%'],
      orderBy: 'name ASC',
    );
  }
}
