import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import '../helpers/database_helper.dart';

class InventoryImportScreen extends StatefulWidget {
  const InventoryImportScreen({super.key});

  @override
  State<InventoryImportScreen> createState() => _InventoryImportScreenState();
}

class _InventoryImportScreenState extends State<InventoryImportScreen> {
  final dbHelper = DatabaseHelper.instance;
  bool _importing = false;

  Future<void> _importInventory() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xml'],
      );

      if (result == null) return;

      final filePath = result.files.single.path!;
      final xmlContent = await File(filePath).readAsString();

      setState(() => _importing = true);
      await dbHelper.importProductsFromXML(xmlContent);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Inventario importado correctamente'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al importar inventario: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Importar Inventario',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.pinkAccent,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.download_for_offline,
                  size: 80, color: Colors.pinkAccent),
              const SizedBox(height: 20),
              Text(
                'Selecciona un archivo XML para importar tus productos.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 16),
              ),
              const SizedBox(height: 40),
              _importing
                  ? const CircularProgressIndicator()
                  : ElevatedButton.icon(
                onPressed: _importInventory,
                icon: const Icon(Icons.download),
                label: const Text('Importar inventario'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.pinkAccent,
                  padding: const EdgeInsets.symmetric(
                      vertical: 14, horizontal: 24),
                  textStyle: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
