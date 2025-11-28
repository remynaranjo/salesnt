import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class ScanProductScreen extends StatelessWidget {
  const ScanProductScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Escanear código de barras')),
      body: MobileScanner(
        onDetect: (capture) {
          final List<Barcode> barcodes = capture.barcodes;
          if (barcodes.isNotEmpty) {
            // Devuelve el código escaneado al archivo anterior
            Navigator.pop(context, barcodes.first.rawValue);
          }
        },
      ),
    );
  }
}

