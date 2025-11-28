import 'dart:io';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:intl/intl.dart';
import '../helpers/database_helper.dart';
import 'add_product_screen.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:file_picker/file_picker.dart';
import 'ticket_screen.dart';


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
  List<Map<String, dynamic>> _topProducts = [];
  double _total = 0.0;
  double _vuelto = 0.0;
  bool _isScanning = false;

  String _paymentType = 'Efectivo';
  final List<String> _paymentOptions = ['Efectivo', 'Transferencia'];
  String? _businessQrPath;

  String _calcDisplay = "0";

  @override
  void initState() {
    super.initState();
    _loadBusinessQr();
    _loadTopProducts();
  }

  Future<void> _loadBusinessQr() async {
    final info = await dbHelper.getBusinessInfo();
    setState(() {
      _businessQrPath = info != null ? info['qrPath'] : null;
    });
  }

  Future<void> _loadTopProducts() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 30));
    final end = now;
    final top = await dbHelper.getTopProductsSales(start: start, end: end, limit: 8);
    setState(() => _topProducts = top);
  }

  // --------------------- SONIDOS ---------------------
  Future<void> _playBeep() async {
    try {
      await _player.play(AssetSource('sounds/beep.mp3'));
    } catch (e) {
      debugPrint('Error reproducir beep: $e');
    }
  }

  Future<void> _playError() async {
    try {
      await _player.play(AssetSource('sounds/error.mp3'));
    } catch (e) {
      debugPrint('Error reproducir error: $e');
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

  // --------------------- ESCANEAR ---------------------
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
      await _playBeep();
      _askQuantityAndAdd(product);
    } else {
      await _playError();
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
    String? transferphone;

    if (_paymentType == 'Transferencia') {
      final result = await showDialog<Map<String, String?>>(
        context: context,
        builder: (context) {
          final nameController = TextEditingController();
          final idController = TextEditingController();
          final phoneController = TextEditingController();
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
                const SizedBox(height: 10),
                TextField(
                  controller: phoneController,
                  decoration: const InputDecoration(
                    labelText: 'Número de celular',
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
                  'phone': phoneController.text,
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
        transferphone = result['phone'];
      }
    }

    final saleItemsCopy = List<Map<String, dynamic>>.from(_cart);
    final totalCopy = _total;

    try {
      // 🔹 Insertar venta y obtener el ID
      final saleId = await dbHelper.insertSaleWithItems(
        widget.userId,
        _total,
        DateTime.now().toIso8601String(),
        saleItemsCopy,
        paymentType: _paymentType,
        transferName: transferName,
        transferId: transferId,
        transferphone: transferphone,
      );

      // 🔹 Reproducir sonido de caja
      try {
        await _player.play(AssetSource('sounds/caja.mp3'));
      } catch (e) {
        debugPrint('Error reproduciendo sonido de venta: $e');
      }

      // 🔹 Limpiar carrito
      setState(() {
        _cart.clear();
        _total = 0.0;
        _paymentType = 'Efectivo';
      });

      // 🔹 Obtener info del negocio para el ticket
      final info = await dbHelper.getBusinessInfo();

      // 🔹 Navegar al TicketScreen
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TicketScreen(
            saleId: saleId,
            businessInfo: info != null
                ? {
              'name': info['name'] ?? '',
              'address': info['address'] ?? '',
              'phone': info['phone'] ?? '',
            }
                : null,
          ),
        ),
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
          content: Text('No hay QR disponible en datos del Negocio'),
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
              Center(child: Image.file(File(qrPath), fit: BoxFit.contain)),
              Positioned(
                top: 40,
                right: 20,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cerrar', style: TextStyle(color: Colors.white)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final tabHeight = screenHeight * 0.45;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nueva Venta'),
        actions: [IconButton(icon: const Icon(Icons.save), onPressed: _saveSale)],
      ),
      body: Stack(
          children: [
      Positioned.fill(
      child: SingleChildScrollView(
      padding: EdgeInsets.only(bottom: tabHeight + 16),
      child: Column(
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
                              builder: (_) => ImageZoomScreen(prod['imagePath']!),
                            ),
                          );
                        },
                        child: Hero(
                          tag: prod['imagePath']!,
                          child: CircleAvatar(
                            backgroundImage: FileImage(File(prod['imagePath']!)),
                          ),
                        ),
                      )
                          : const CircleAvatar(
                        backgroundColor: Colors.indigo,
                        child: Icon(Icons.image, color: Colors.white),
                      ),
                      title: Text(prod['name']),
                      subtitle: Text('Código: ${prod['barcode'] ?? '-'} • \$${prod['price']}'),
                      onTap: () => _askQuantityAndAdd(prod),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
          const Divider(),
          // Carrito
          _cart.isEmpty
              ? const Center(child: Text('No hay productos agregados'))
              : ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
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
                        builder: (_) => ImageZoomScreen(item['imagePath']!),
                      ),
                    );
                  },
                  child: Hero(
                    tag: item['imagePath']!,
                    child: CircleAvatar(
                      backgroundImage: FileImage(File(item['imagePath']!)),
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
          // Tipo de pago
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
                  const Text('Tipo de pago:', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(width: 12),
                  DropdownButton<String>(
                    value: _paymentType,
                    items: _paymentOptions
                        .map((p) => DropdownMenuItem(
                      value: p,
                      child: Text(p, style: const TextStyle(fontWeight: FontWeight.bold)),
                    ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _paymentType = v);
                        if (v == 'Transferencia') _showQrFullScreen();
                      }
                    },
                    dropdownColor: Colors.orange.shade100,
                    underline: Container(height: 0),
                  ),
                ],
              ),
            ),
          ),
          // Total
          Container(
            color: Colors.blueGrey.shade50,
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('TOTAL', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text('\$${_total.toStringAsFixed(2)}', style: const TextStyle(fontSize: 18)),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
      ),
      ),
            // --- TABS ABAJO ---
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Container(
                  height: 250,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.95),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                    boxShadow: [
                      BoxShadow(color: Colors.black26, blurRadius: 6, offset: const Offset(0, -3)),
                    ],
                  ),
                  child: DefaultTabController(
                    length: 2,
                    child: Column(
                      children: [
                        Container(
                          color: Colors.greenAccent,
                          child: const TabBar(
                            indicatorColor: Colors.white,
                            tabs: [
                              Tab(text: 'Top Productos'),
                              Tab(text: 'Vuelto'),
                              Tab(text: 'Calculadora'),
                            ],
                          ),
                        ),
                        Expanded(
                          child: TabBarView(
                            children: [
                              // TAB 1: TOP PRODUCTOS
                              _topProducts.isEmpty
                                  ? const Center(child: Text('No hay productos top en los últimos 30 días'))
                                  : GridView.builder(
                                padding: const EdgeInsets.all(4),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 4,
                                  childAspectRatio: 0.65,
                                  crossAxisSpacing: 4,
                                  mainAxisSpacing: 4,
                                ),
                                itemCount: _topProducts.length,
                                itemBuilder: (context, index) {
                                  final product = _topProducts[index];
                                  return GestureDetector(
                                    onTap: () async {
                                      final prod = await dbHelper.getProductByName(product['productName']);
                                      if (prod != null) _askQuantityAndAdd(prod);
                                    },
                                    child: Card(
                                      elevation: 2,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Expanded(
                                            child: ClipRRect(
                                              borderRadius: const BorderRadius.only(
                                                topLeft: Radius.circular(8),
                                                topRight: Radius.circular(8),
                                              ),
                                              child: product['imagePath'] != null &&
                                                  File(product['imagePath']).existsSync()
                                                  ? Image.file(File(product['imagePath']), fit: BoxFit.cover, width: double.infinity)
                                                  : Container(
                                                color: Colors.grey.shade200,
                                                child: const Icon(Icons.image, size: 30),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            product['productName'],
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(fontSize: 10),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text('Vend: ${product['totalQuantity']}', style: const TextStyle(fontSize: 9)),
                                          const SizedBox(height: 2),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
// TAB 2: VUELTO
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text('Total a pagar: \$${_total.toStringAsFixed(2)}',
                                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 20),
                                    TextField(
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'Pago que realizó el cliente',
                                        border: OutlineInputBorder(),
                                      ),
                                      onChanged: (valor) {
                                        final pago = double.tryParse(valor.replaceAll(',', '')) ?? 0;
                                        setState(() {});
                                        _vuelto = pago - _total;
                                      },
                                    ),
                                    const SizedBox(height: 30),
                                    Text('Vuelto: \$${_vuelto.toStringAsFixed(2)}',
                                        style: const TextStyle(fontSize: 22, color: Colors.green)),
                                  ],
                                ),
                              ),

                              // TAB 2: CALCULADORA
                              Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    alignment: Alignment.centerRight,
                                    color: Colors.black12,
                                    child: Text(_calcDisplay, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                                  ),
                                  Expanded(child: _buildCalcButtons()),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          ],
      ),
    );
  }

  // Vuelto



  // ---------------- CALCULADORA ----------------
  Widget _buildCalcButtons() {
    final buttons = [
      ['7', '8', '9', '÷'],
      ['4', '5', '6', '×'],
      ['1', '2', '3', '-'],
      ['C', '0', '=', '+'],
    ];

    return Column(
      children: buttons.map((row) {
        return Expanded(
          child: Row(
            children: row.map((b) {
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(2.0),
                  child: ElevatedButton(
                    onPressed: () => _onCalcButtonPressed(b),
                    child: Text(b, style: const TextStyle(fontSize: 20)),
                  ),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }

  void _onCalcButtonPressed(String value) {
    setState(() {
      if (value == 'C') {
        _calcDisplay = '0';
      } else if (value == '=') {
        try {
          _calcDisplay = _calculateExpression(_calcDisplay).toString();
        } catch (_) {
          _calcDisplay = 'Error';
        }
      } else {
        if (_calcDisplay == '0' || _calcDisplay == 'Error') {
          _calcDisplay = value;
        } else {
          _calcDisplay += value;
        }
      }
    });
  }

  double _calculateExpression(String expr) {
    expr = expr.replaceAll('×', '*').replaceAll('÷', '/');
    try {
      final parser = _SimpleCalculatorParser();
      return parser.evaluate(expr);
    } catch (_) {
      return 0.0;
    }
  }

  // ------------------- TICKET -------------------
  Future<void> _showTicketDialog(List<Map<String, dynamic>> items, double total) async {
    final info = await dbHelper.getBusinessInfo();
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(info?['name'] ?? 'Mi Negocio', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 5),
              pw.Text(info?['address'] ?? ''),
              pw.Text(info?['phone'] ?? ''),
              pw.Divider(),
              pw.Column(
                children: items.map((item) {
                  return pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('${item['quantity']} x ${item['productId']}'),
                      pw.Text('\$${(item['quantity'] * item['price']).toStringAsFixed(2)}'),
                    ],
                  );
                }).toList(),
              ),
              pw.Divider(),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [pw.Text('TOTAL', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)), pw.Text('\$${total.toStringAsFixed(2)}')],
              ),
            ],
          );
        },
      ),
    );

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Ticket de Venta'),
        content: const Text('Opciones: imprimir o exportar PDF'),
        actions: [
          TextButton(
            onPressed: () async {
              await Printing.layoutPdf(onLayout: (format) => pdf.save());
            },
            child: const Text('Imprimir'),
          ),
          TextButton(
            onPressed: () async {
              final path = await FilePicker.platform.getDirectoryPath();
              if (path != null) {
                final file = File('$path/ticket_${DateTime.now().millisecondsSinceEpoch}.pdf');
                await file.writeAsBytes(await pdf.save());
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('PDF guardado')));
              }
            },
            child: const Text('Exportar PDF'),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
        ],
      ),
    );
  }
}

// ---------------- IMAGE ZOOM ----------------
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

// ---------------- PARSER CALCULADORA ----------------
class _SimpleCalculatorParser {
  double evaluate(String expr) {
    expr = expr.replaceAll(' ', '');
    List<String> tokens = [];
    int i = 0;
    while (i < expr.length) {
      String ch = expr[i];
      if ('+-*/'.contains(ch)) {
        tokens.add(ch);
        i++;
      } else {
        String num = '';
        while (i < expr.length && '0123456789.'.contains(expr[i])) {
          num += expr[i];
          i++;
        }
        tokens.add(num);
      }
    }

    double result = double.parse(tokens[0]);
    for (int j = 1; j < tokens.length - 1; j += 2) {
      double next = double.parse(tokens[j + 1]);
      switch (tokens[j]) {
        case '+':
          result += next;
          break;
        case '-':
          result -= next;
          break;
        case '*':
          result *= next;
          break;
        case '/':
          result /= next;
          break;
      }
    }
    return result;
  }


}
