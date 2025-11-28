import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../helpers/database_helper.dart';

class ExportSalesScreen extends StatefulWidget {
  const ExportSalesScreen({super.key});

  @override
  State<ExportSalesScreen> createState() => _ExportSalesScreenState();
}

class _ExportSalesScreenState extends State<ExportSalesScreen> {
  final dbHelper = DatabaseHelper.instance;
  String exportStatus = '';

  Future<void> _exportSales() async {
    try {
      setState(() => exportStatus = 'Generando archivo XML...');
      final xmlData = await dbHelper.exportSalesToXML();

      final xfile = XFile.fromData(
        Uint8List.fromList(xmlData.codeUnits),
        name: 'ventas.xml',
        mimeType: 'text/xml',
      );

      await Share.shareXFiles([xfile]);

      setState(() => exportStatus = 'Archivo exportado correctamente.');
    } catch (e) {
      setState(() => exportStatus = 'Error al exportar ventas: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exportar Ventas')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: _exportSales,
                icon: const Icon(Icons.upload_file),
                label: const Text('Exportar Ventas a XML'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                ),
              ),
              const SizedBox(height: 30),
              Text(
                exportStatus,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


