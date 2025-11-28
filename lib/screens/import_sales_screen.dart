import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../helpers/database_helper.dart';

class ImportSalesScreen extends StatefulWidget {
  const ImportSalesScreen({super.key});

  @override
  State<ImportSalesScreen> createState() => _ImportSalesScreenState();
}

class _ImportSalesScreenState extends State<ImportSalesScreen> {
  final dbHelper = DatabaseHelper.instance;
  String _status = 'Ningún archivo importado';

  Future<void> _importXML() async {
    try {
      // Abre el explorador de archivos para seleccionar el XML
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xml'],
      );

      if (result != null && result.files.single.path != null) {
        final filePath = result.files.single.path!;
        final file = File(filePath);

        // Lee el contenido del archivo XML
        final xmlContent = await file.readAsString();

        // IMPORTAR usando DatabaseHelper
        await dbHelper.importSalesFromXML(xmlContent);

        setState(() {
          _status = 'Importación completada correctamente ✅';
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ventas importadas con éxito')),
        );
      } else {
        setState(() {
          _status = 'No se seleccionó ningún archivo.';
        });
      }
    } catch (e) {
      setState(() {
        _status = 'Error al importar: $e';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al importar XML: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Importar Ventas desde XML')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.file_download, size: 80, color: Colors.blueAccent),
            const SizedBox(height: 20),
            Text(
              _status,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 30),
            ElevatedButton.icon(
              icon: const Icon(Icons.upload_file),
              label: const Text('Seleccionar archivo XML'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blueAccent,
                minimumSize: const Size(double.infinity, 50),
              ),
              onPressed: _importXML,
            ),
          ],
        ),
      ),
    );
  }
}
