import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:audioplayers/audioplayers.dart';
import '../helpers/database_helper.dart';

class ReturnsScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const ReturnsScreen({super.key, required this.user});

  @override
  State<ReturnsScreen> createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends State<ReturnsScreen> {
  final dbHelper = DatabaseHelper.instance;

  // UI controllers
  final TextEditingController _productSearchController = TextEditingController();
  final TextEditingController _saleIdController = TextEditingController();
  final TextEditingController _quantityController = TextEditingController(text: '1');
  final TextEditingController _reasonController = TextEditingController();

  // Scanner & audio
  final MobileScannerController _scannerController = MobileScannerController();
  final AudioPlayer _player = AudioPlayer();

  // State
  Map<String, dynamic>? _selectedProduct;
  int? _selectedSaleId;
  Map<String, dynamic>? _selectedSale;
  bool _isScanningProduct = false;
  bool _isScanningSale = false;
  List<Map<String, dynamic>> _productSearchResults = [];
  DateTimeRange? _saleDateRange;
  bool _restock = true; // true => Al stock, false => Rotura
  bool _loading = false;

  // history
  List<Map<String, dynamic>> _recentReturns = [];

  @override
  void initState() {
    super.initState();
    _loadRecentReturns();
  }

  @override
  void dispose() {
    _productSearchController.dispose();
    _saleIdController.dispose();
    _quantityController.dispose();
    _reasonController.dispose();
    _scannerController.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _loadRecentReturns() async {
    try {
      final rows = await dbHelper.getAllReturns();
      setState(() {
        _recentReturns = rows.take(10).toList();
      });
    } catch (e) {
      // ignore
    }
  }

  // Playback helpers
  Future<void> _playSuccess() async {
    try {
      await _player.play(AssetSource('sounds/beep.mp3'));
    } catch (_) {}
  }

  Future<void> _playError() async {
    try {
      await _player.play(AssetSource('sounds/error.mp3'));
    } catch (_) {}
  }

  // -------------------------
  // PRODUCT: scan or search
  // -------------------------
  Future<void> _scanProductIntegrated() async {
    if (_isScanningProduct) return;
    setState(() => _isScanningProduct = true);

    await showDialog(
      context: context,
      builder: (context) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Escanear producto'),
            backgroundColor: Colors.green.shade700,
            actions: [
              IconButton(
                icon: const Icon(Icons.flash_on),
                onPressed: () => _scannerController.toggleTorch(),
              )
            ],
          ),
          body: MobileScanner(
            controller: _scannerController,
            onDetect: (capture) async {
              final code = capture.barcodes.first.rawValue;
              if (code == null || code.isEmpty) return;
              Navigator.pop(context); // cerrar modal de escaner
              await _playSuccess();
              await _searchProductByBarcode(code);
            },
          ),
        );
      },
    );

    setState(() => _isScanningProduct = false);
  }

  Future<void> _searchProductByBarcode(String barcode) async {
    try {
      final product = await dbHelper.getProductByBarcode(barcode);
      if (product != null) {
        setState(() {
          _selectedProduct = product;
          _productSearchController.text = product['name'] ?? '';
          _productSearchResults = [];
        });
      } else {
        await _playError();
        _showSnackbar('Producto no encontrado para código: $barcode', isError: true);
      }
    } catch (e) {
      await _playError();
      _showSnackbar('Error buscando producto: $e', isError: true);
    }
  }

  Future<void> _searchProductsByName(String query) async {
    // Tu DatabaseHelper no tiene searchProductsByName en todas las versiones,
    // así que leemos todo y filtramos localmente para ser compatible.
    final all = await dbHelper.getAllProducts();
    final q = query.toLowerCase().trim();
    final matches = all.where((p) {
      final name = (p['name'] ?? '').toString().toLowerCase();
      final barcode = (p['barcode'] ?? '').toString().toLowerCase();
      return name.contains(q) || barcode.contains(q);
    }).toList();

    setState(() {
      _productSearchResults = matches;
    });

    if (matches.isEmpty) {
      _showSnackbar('No se encontraron productos coincidentes', isError: true);
    } else if (matches.length == 1) {
      // seleccion auto
      setState(() {
        _selectedProduct = matches.first;
        _productSearchController.text = matches.first['name'] ?? '';
        _productSearchResults = [];
      });
    } else {
      // mostrar modal para elegir
      await _showProductSelectionDialog(matches);
    }
  }

  Future<void> _showProductSelectionDialog(List<Map<String, dynamic>> matches) async {
    await showDialog(
      context: context,
      builder: (context) {
        return SimpleDialog(
          title: const Text('Selecciona producto'),
          children: matches.map((p) {
            return ListTile(
              leading: p['imagePath'] != null ? CircleAvatar(backgroundImage: FileImage(File(p['imagePath']))) : const CircleAvatar(child: Icon(Icons.inventory)),
              title: Text(p['name'] ?? '-'),
              subtitle: Text('Stock: ${p['stock'] ?? '-'} • \$${p['price'] ?? '-'}'),
              onTap: () {
                setState(() {
                  _selectedProduct = p;
                  _productSearchController.text = p['name'] ?? '';
                  _productSearchResults = [];
                });
                Navigator.pop(context);
              },
            );
          }).toList(),
        );
      },
    );
  }

  // -------------------------
  // SALE: scan / search by id / date range
  // -------------------------
  Future<void> _scanSaleIntegrated() async {
    if (_isScanningSale) return;
    setState(() => _isScanningSale = true);

    await showDialog(
      context: context,
      builder: (context) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Escanear venta (ID)'),
            backgroundColor: Colors.green.shade700,
            actions: [
              IconButton(
                icon: const Icon(Icons.flash_on),
                onPressed: () => _scannerController.toggleTorch(),
              )
            ],
          ),
          body: MobileScanner(
            controller: _scannerController,
            onDetect: (capture) async {
              final code = capture.barcodes.first.rawValue;
              if (code == null || code.isEmpty) return;
              Navigator.pop(context);
              // interpretamos el código como saleId (int)
              final id = int.tryParse(code);
              if (id == null) {
                await _playError();
                _showSnackbar('Código escaneado no es un ID válido', isError: true);
                return;
              }
              await _playSuccess();
              await _searchSaleById(id);
            },
          ),
        );
      },
    );

    setState(() => _isScanningSale = false);
  }

  Future<void> _searchSaleById(int id) async {
    try {
      final sale = await dbHelper.getSaleById(id);
      if (sale != null) {
        setState(() {
          _selectedSale = sale['sale'];
          _selectedSaleId = sale['sale']?['id'];
          _saleIdController.text = _selectedSaleId?.toString() ?? '';
        });
        _showSnackbar('Venta encontrada ID: ${_selectedSaleId}');
      } else {
        await _playError();
        _showSnackbar('Venta no encontrada para ID $id', isError: true);
      }
    } catch (e) {
      await _playError();
      _showSnackbar('Error buscando venta: $e', isError: true);
    }
  }

  Future<void> _pickSaleDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _saleDateRange ?? DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now),
    );

    if (picked != null) {
      setState(() {
        _saleDateRange = picked;
      });

      // cargar ventas en ese rango y mostrar seleccionable
      final sales = await dbHelper.getSalesByDateRange(picked.start, picked.end);
      if (sales.isEmpty) {
        _showSnackbar('No se encontraron ventas en ese rango', isError: true);
        return;
      }

      await showDialog(
        context: context,
        builder: (context) {
          return SimpleDialog(
            title: const Text('Selecciona venta'),
            children: sales.map((s) {
              final dateStr = s['date'] ?? '-';
              final total = s['total'] ?? '-';
              return ListTile(
                title: Text('ID: ${s['id']} • \$${total}'),
                subtitle: Text(dateStr),
                onTap: () {
                  setState(() {
                    _selectedSaleId = s['id'] as int?;
                    _selectedSale = s;
                    _saleIdController.text = _selectedSaleId?.toString() ?? '';
                  });
                  Navigator.pop(context);
                },
              );
            }).toList(),
          );
        },
      );
    }
  }

  // -------------------------
  // REGISTER RETURN
  // -------------------------
  Future<void> _registerReturn() async {
    if (_selectedProduct == null) {
      _showSnackbar('Selecciona un producto antes de registrar la devolución', isError: true);
      return;
    }

    final quantity = int.tryParse(_quantityController.text) ?? 0;
    if (quantity <= 0) {
      _showSnackbar('Cantidad inválida', isError: true);
      return;
    }

    final reason = _reasonController.text.trim();
    if (reason.isEmpty) {
      _showSnackbar('Agrega un motivo para la devolución', isError: true);
      return;
    }

    setState(() => _loading = true);

    try {
      // total: precio * qty (tomamos price del producto)
      final price = (double.tryParse((_selectedProduct!['price'] ?? 0).toString()) ?? 0.0);
      final totalValue = price * quantity;

      // crear return
      final returnId = await dbHelper.insertReturn(
        saleId: _selectedSaleId ?? 0,
        productId: _selectedProduct?['id'] ?? 0,
        userId: widget.user?['id'] ?? 0,
        reason: _reasonController.text.trim(),
        type: _restock ? 'Al stock' : 'Rotura',
        total: totalValue,
        quantity: _quantityController.text.trim().isEmpty
            ? 1
            : int.parse(_quantityController.text),
        date: DateTime.now().toIso8601String(),
      );

      // crear return_item
      await dbHelper.insertReturnItem(
        returnId: returnId,
        productId: _selectedProduct!['id'] as int,
        quantity: quantity,
        price: price,
        returnType: _restock ? 'Al stock' : 'Rotura',
        restock: _restock,
      );

      // recargar historial y limpiar form
      await _loadRecentReturns();
      setState(() {
        _selectedProduct = null;
        _productSearchController.clear();
        _saleIdController.clear();
        _selectedSale = null;
        _selectedSaleId = null;
        _quantityController.text = '1';
        _reasonController.clear();
        _saleDateRange = null;
      });

      // mostrar alert de éxito
      await showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: Row(
              children: const [
                Icon(Icons.check_circle, color: Colors.green, size: 28),
                SizedBox(width: 8),
                Text('Devolución registrada con éxito'),
              ],
            ),
            content: const Text('La devolución quedó registrada correctamente.'),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700),
                onPressed: () => Navigator.pop(context),
                child: const Text('Aceptar', style: TextStyle(color: Colors.white)),
              ),
            ],
          );
        },
      );
    } catch (e) {
      await _playError();
      _showSnackbar('Error registrando devolución: $e', isError: true);
    } finally {
      setState(() => _loading = false);
    }
  }

  // -------------------------
  // UI Helpers
  // -------------------------
  void _showSnackbar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.redAccent : Colors.green,
      ),
    );
  }

  Widget _buildTopPanel() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            // PRODUCT search row
            Row(
              children: [
                Expanded(
                  flex: 5,
                  child: TextField(
                    controller: _productSearchController,
                    decoration: InputDecoration(
                      labelText: 'Producto (nombre o código)',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: () async {
                          final q = _productSearchController.text.trim();
                          if (q.isEmpty) return _showSnackbar('Escribe para buscar');
                          await _searchProductsByName(q);
                        },
                      ),
                    ),
                    onSubmitted: (v) async {
                      if (v.trim().isEmpty) return;
                      await _searchProductsByName(v.trim());
                    },
                  ),
                ),
                const SizedBox(width: 8),
                // scan product button
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _scanProductIntegrated,
                  child: Row(
                    children: const [
                      Icon(Icons.qr_code_scanner),
                      SizedBox(width: 6),
                      Text('Escanear'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // SALE search row
            Row(
              children: [
                Expanded(
                  flex: 4,
                  child: TextField(
                    controller: _saleIdController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Venta (ID) - opcional',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: () async {
                          final text = _saleIdController.text.trim();
                          if (text.isEmpty) return _showSnackbar('Ingresa ID o usa el escáner/rango de fechas');
                          final id = int.tryParse(text);
                          if (id == null) return _showSnackbar('ID inválido', isError: true);
                          await _searchSaleById(id);
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _scanSaleIntegrated,
                  child: Row(children: const [
                    Icon(Icons.qr_code),
                    SizedBox(width: 6),
                    Text('Escanear venta'),
                  ]),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueGrey,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _pickSaleDateRange,
                  child: Row(children: const [
                    Icon(Icons.calendar_today),
                    SizedBox(width: 6),
                    Text('Buscar por fecha'),
                  ]),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormCard() {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            // Selected product summary
            if (_selectedProduct != null)
              ListTile(
                leading: _selectedProduct!['imagePath'] != null
                    ? CircleAvatar(backgroundImage: FileImage(File(_selectedProduct!['imagePath'])))
                    : const CircleAvatar(child: Icon(Icons.inventory)),
                title: Text(_selectedProduct!['name'] ?? '-'),
                subtitle: Text('Precio: \$${_selectedProduct!['price']} • Stock: ${_selectedProduct!['stock']}'),
                trailing: IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    setState(() {
                      _selectedProduct = null;
                      _productSearchController.clear();
                    });
                  },
                ),
              )
            else
              const ListTile(
                leading: CircleAvatar(child: Icon(Icons.inventory)),
                title: Text('Producto no seleccionado'),
                subtitle: Text('Escanea o busca por nombre para seleccionar uno'),
              ),
            const SizedBox(height: 8),

            // quantity & type
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _quantityController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Cantidad',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<bool>(
                    value: _restock,
                    decoration: const InputDecoration(
                      labelText: 'Tipo',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: true, child: Text('Al stock')),
                      DropdownMenuItem(value: false, child: Text('Rotura')),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _restock = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // reason
            TextField(
              controller: _reasonController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Motivo de la devolución',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 12),

            // selected sale
            if (_selectedSale != null)
              ListTile(
                leading: const Icon(Icons.receipt_long),
                title: Text('Venta asociada: ID ${_selectedSaleId ?? '-'}'),
                subtitle: Text('Fecha: ${_selectedSale?['date'] ?? '-'} • Total: \$${_selectedSale?['total'] ?? '-'}'),
                trailing: IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    setState(() {
                      _selectedSale = null;
                      _selectedSaleId = null;
                      _saleIdController.clear();
                    });
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentReturns() {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Últimas devoluciones', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (_recentReturns.isEmpty)
              const Text('No hay devoluciones registradas')
            else
              ..._recentReturns.map((r) {
                final date = r['date'] ?? '';
                final total = r['total'] ?? 0;
                final type = r['type'] ?? '';
                final id = r['id'] ?? '';
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('ID: $id • \$${total.toString()}'),
                  subtitle: Text('$type • $date'),
                  trailing: IconButton(
                    icon: const Icon(Icons.visibility),
                    onPressed: () async {
                      // mostrar detalles
                      final details = await dbHelper.getReturnDetails(r['id'] as int);
                      await showDialog(
                        context: context,
                        builder: (context) {
                          return AlertDialog(
                            title: const Text('Detalles de la devolución'),
                            content: SizedBox(
                              width: double.maxFinite,
                              child: ListView(
                                shrinkWrap: true,
                                children: details.map((d) {
                                  return ListTile(
                                    title: Text(d['productName'] ?? '-'),
                                    subtitle: Text('Cant: ${d['quantity']} • Tipo: ${d['returnType']}'),
                                  );
                                }).toList(),
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Cerrar'),
                              )
                            ],
                          );
                        },
                      );
                    },
                  ),
                );
              }).toList(),
          ],
        ),
      ),
    );
  }

  // -------------------------
  // Main build
  // -------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de Devoluciones'),
        backgroundColor: Colors.green.shade700,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _registerReturn,
        label: _loading ? const Text('Registrando...') : const Text('Registrar Devolución', style: TextStyle(color: Colors.white)),
        icon: const Icon(Icons.assignment_return),
        backgroundColor: Colors.green.shade700,
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Container(
          color: const Color(0xFFF6F7F9),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              _buildTopPanel(),
              _buildFormCard(),
              _buildRecentReturns(),
              const SizedBox(height: 80), // espacio para FAB
            ],
          ),
        ),
      ),
    );
  }
}
