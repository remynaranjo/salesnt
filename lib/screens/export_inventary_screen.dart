import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:archive/archive_io.dart';
import '../helpers/database_helper.dart';

class InventoryBackupZipScreen extends StatelessWidget {
  const InventoryBackupZipScreen({super.key});

  /// ================= EXPORTAR INVENTARIO A ZIP =================
  Future<void> exportInventoryZip(BuildContext context) async {
    try {
      final db = await DatabaseHelper.instance.database;
      final List<Map<String, dynamic>> products = await db.query('products');

      if (products.isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('No hay productos para exportar')));
        return;
      }

      // Crear JSON de productos
      final List<Map<String, dynamic>> exportData = products.map((p) {
        return {
          'name': p['name'],
          'barcode': p['barcode'],
          'price': p['price'],
          'cost': p['cost'],
          'stock': p['stock'],
          'categoryId': p['categoryId'],
          'unitId': p['unitId'],
          'imagePath': p['imagePath'] != null ? p['imagePath'] : '',
        };
      }).toList();

      final String jsonStr = jsonEncode(exportData);

      // Directorio temporal
      final tempDir = await getTemporaryDirectory();
      final tempJson = File('${tempDir.path}/products.json');
      await tempJson.writeAsString(jsonStr);

      // Crear archivo ZIP
      final encoder = ZipFileEncoder();
      final timestamp = DateTime.now().millisecondsSinceEpoch;

      // Preguntar donde guardar
      String? outputPath = await FilePicker.platform.getDirectoryPath();
      if (outputPath == null) return;

      final zipPath = '$outputPath/products_backup_$timestamp.zip';
      encoder.create(zipPath);

      // Agregar JSON
      encoder.addFile(tempJson);

      // Agregar imágenes si existen
      for (var product in products) {
        String? imagePath = product['imagePath'];
        if (imagePath != null && imagePath.isNotEmpty) {
          File imgFile = File(imagePath);
          if (await imgFile.exists()) {
            encoder.addFile(imgFile);
          }
        }
      }

      encoder.close();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup exportado a: $zipPath')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error al exportar ZIP: $e')));
    }
  }

  /// ================= IMPORTAR INVENTARIO DESDE ZIP =================
  Future<void> importInventoryZip(BuildContext context) async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
      );

      if (result == null) return;

      File zipFile = File(result.files.single.path!);

      // Directorio temporal para extraer
      final tempDir = await getTemporaryDirectory();
      final bytes = await zipFile.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);

      // Extraer archivos
      for (var file in archive) {
        final filename = file.name;
        final filePath = p.join(tempDir.path, filename);
        if (file.isFile) {
          final outFile = File(filePath);
          await outFile.create(recursive: true);
          await outFile.writeAsBytes(file.content as List<int>);
        }
      }

      // Leer JSON
      final productsJsonFile = File('${tempDir.path}/products.json');
      if (!await productsJsonFile.exists()) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('No se encontró products.json en el ZIP')));
        return;
      }

      final String jsonStr = await productsJsonFile.readAsString();
      final List<dynamic> data = jsonDecode(jsonStr);

      final db = await DatabaseHelper.instance.database;
      int importedCount = 0;

      for (var item in data) {
        final product = Map<String, dynamic>.from(item);

        // Revisar si ya existe el producto por barcode o name
        final existing = await db.query(
          'products',
          where: '(barcode = ? AND barcode IS NOT NULL) OR name = ?',
          whereArgs: [product['barcode'], product['name']],
        );

        if (existing.isEmpty) {
          // Actualizar ruta de imagen al extraído en temp
          if (product['imagePath'] != null && product['imagePath'].isNotEmpty) {
            final extractedImage = File(p.join(tempDir.path, p.basename(product['imagePath'])));
            if (await extractedImage.exists()) {
              product['imagePath'] = extractedImage.path;
            }
          }
          await db.insert('products', product);
          importedCount++;
        }
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Productos importados: $importedCount')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error al importar ZIP: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Backup de Inventario con Imágenes'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.start,   // ⬅ Subidos hacia arriba
          children: [
            const SizedBox(height: 30), // Margen superior elegante

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => exportInventoryZip(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 4,
                ),
                child: const Text(
                  'Exportar inventario a ZIP',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,        // ⬅ Texto blanco
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => importInventoryZip(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 4,
                ),
                child: const Text(
                  'Importar inventario desde ZIP',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,        // ⬅ Texto blanco
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }


}
