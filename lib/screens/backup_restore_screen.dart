import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:archive/archive_io.dart';
import 'package:share_plus/share_plus.dart';
import '../helpers/database_helper.dart';
import 'package:sqflite/sqflite.dart';
import 'export_inventary_screen.dart';


class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  final dbHelper = DatabaseHelper.instance;
  bool _isLoading = false;
  String _statusMessage = '';

  void _showMessage(String message, {bool success = true}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message,
            style: const TextStyle(color: Colors.white, fontSize: 15)),
        backgroundColor: success ? Colors.green : Colors.redAccent,
      ),
    );
  }

  // 🔹 Crear respaldo
  Future<void> _backupDatabase() async {
    setState(() {
      _isLoading = true;
      _statusMessage = 'Creando copia de seguridad...';
    });

    try {
      String? selectedDir = await FilePicker.platform.getDirectoryPath();
      if (selectedDir == null) {
        setState(() => _statusMessage = 'Operación cancelada por el usuario.');
        return;
      }

      // Directorio temporal para copiar DB e imágenes
      final tempDir = await getTemporaryDirectory();
      final backupDir = Directory('${tempDir.path}/salesnt_backup_temp');
      if (await backupDir.exists()) await backupDir.delete(recursive: true);
      await backupDir.create(recursive: true);

      // Copiar DB
      final dbPath = await getDatabasesPath();
      final dbFile = File('$dbPath/${DatabaseHelper.dbName}');
      if (!await dbFile.exists()) throw 'Base de datos no encontrada.';
      await dbFile.copy('${backupDir.path}/${DatabaseHelper.dbName}');

      // Copiar imágenes
      final appDir = await getApplicationDocumentsDirectory();
      final imagesDir = Directory('${appDir.path}/images');
      if (await imagesDir.exists()) {
        for (var f in imagesDir.listSync()) {
          if (f is File) {
            await f.copy('${backupDir.path}/${f.uri.pathSegments.last}');
          }
        }
      }

      // Crear ZIP
      final timestamp =
      DateTime.now().toIso8601String().replaceAll(':', '-');
      final zipPath = '$selectedDir/salesnt_backup_$timestamp.zip';
      final encoder = ZipFileEncoder();
      encoder.create(zipPath);
      for (var file in backupDir.listSync()) {
        encoder.addFile(File(file.path));
      }
      encoder.close();

      // Eliminar directorio temporal
      await backupDir.delete(recursive: true);

      // Preguntar si quiere compartir
      bool? share = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Backup creado'),
          content: const Text('¿Desea compartir el ZIP del respaldo?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('No')),
            ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Sí')),
          ],
        ),
      );

      if (share == true) {
        await Share.shareXFiles([XFile(zipPath)], text: 'Respaldo SalesNT');
      }

      setState(() =>
      _statusMessage = 'Copia de seguridad creada correctamente.\n$zipPath');
      _showMessage('✅ Backup completado');
    } catch (e, st) {
      _showMessage('❌ Error al crear Backup: $e', success: false);
      debugPrint(st.toString());
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // 🔹 Restaurar DB o ZIP
  Future<void> _restoreDatabase() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['db', 'zip'],
    );

    if (result == null || result.files.single.path == null) return;

    setState(() {
      _isLoading = true;
      _statusMessage = 'Restaurando base de datos y archivos...';
    });

    try {
      final file = File(result.files.single.path!);
      final dbPath = await getDatabasesPath();
      final destDbPath = '$dbPath/${DatabaseHelper.dbName}';
      final destDbFile = File(destDbPath);
      final appDir = await getApplicationDocumentsDirectory();
      final imagesDir = Directory('${appDir.path}/images');

      // 🔸 Cerrar y eliminar base de datos actual
      try {
        final db = await dbHelper.database;
        await db.close();
      } catch (_) {}
      if (await destDbFile.exists()) {
        await deleteDatabase(destDbPath); // Usa método oficial de sqflite
      }

      // 🔸 Asegurar carpeta de imágenes
      if (!await imagesDir.exists()) {
        await imagesDir.create(recursive: true);
      }

      if (file.path.endsWith('.zip')) {
        // Descomprimir ZIP
        final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
        for (final f in archive) {
          if (f.isFile) {
            if (f.name.endsWith('.db')) {
              await destDbFile.create(recursive: true);
              await destDbFile.writeAsBytes(f.content as List<int>);
            } else {
              final imageFile = File('${imagesDir.path}/${f.name}');
              await imageFile.create(recursive: true);
              await imageFile.writeAsBytes(f.content as List<int>);
            }
          }
        }
      } else {
        // Restaurar archivo .db directo
        await file.copy(destDbFile.path);
      }

      // 🔸 Verificar que la DB se haya restaurado correctamente
      if (!await destDbFile.exists()) {
        throw 'No se pudo restaurar la base de datos.';
      }

      // 🔸 Reabrir conexión
      await dbHelper.reopenDatabase();

      _showMessage('✅ Restauración completada correctamente');
      setState(() => _statusMessage = 'Base de datos e imágenes restauradas con éxito.');
    } catch (e, st) {
      _showMessage('❌ Error al restaurar: $e', success: false);
      debugPrint('ERROR RESTORE: $e');
      debugPrint(st.toString());
    } finally {
      setState(() => _isLoading = false);
    }
  }


  // 🔹 Importar XML de ventas
  Future<void> _importSalesXML() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xml'],
    );

    if (result == null || result.files.single.path == null) return;

    setState(() {
      _isLoading = true;
      _statusMessage = 'Importando ventas desde XML...';
    });

    try {
      final filePath = result.files.single.path!;
      final xmlContent = await File(filePath).readAsString();
      await dbHelper.importSalesFromXML(xmlContent);

      setState(() => _statusMessage = 'Ventas importadas con éxito.');
      _showMessage('✅ Ventas importadas correctamente');
    } catch (e, st) {
      _showMessage('❌ Error al importar XML: $e', success: false);
      debugPrint(st.toString());
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // 🔹 Limpiar DB
  Future<void> _cleanDatabase() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Confirmar limpieza'),
        content: const Text(
          '⚠️ Se eliminarán todos los datos del sistema, excepto el usuario administrador.\n\n'
              'Antes de continuar se hará una copia de seguridad automática.\n\n¿Desea continuar?',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Aceptar')),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      _isLoading = true;
      _statusMessage = 'Realizando copia y limpiando base de datos...';
    });

    try {
      final backupPath = await dbHelper.backupDatabase(autoName: true);
      await dbHelper.clearAllExceptAdmin();

      setState(() => _statusMessage =
      'Base de datos limpiada correctamente.\nCopia guardada en:\n$backupPath');
      _showMessage('✅ Limpieza completada con éxito.');
    } catch (e, st) {
      _showMessage('❌ Error al limpiar base de datos: $e', success: false);
      debugPrint(st.toString());
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Backup y Restauración',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.blueAccent,
      ),
      body: Container(
        padding: const EdgeInsets.all(20),
        color: Colors.grey[100],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildActionCard(
              icon: Icons.backup_outlined,
              color: Colors.blueAccent,
              title: 'Crear respaldo',
              description:
              'Guarda la DB y las imágenes en un ZIP seleccionando carpeta.',
              onPressed: _backupDatabase,
            ),
            _buildActionCard(
              icon: Icons.restore_outlined,
              color: Colors.orangeAccent,
              title: 'Restaurar base de datos',
              description: 'Restaura desde un archivo .db o .zip.',
              onPressed: _restoreDatabase,
            ),
            _buildActionCard(
              icon: Icons.upload_file,
              color: Colors.teal,
              title: 'Importar ventas (XML)',
              description: 'Carga un archivo XML con ventas anteriores.',
              onPressed: _importSalesXML,
            ),
            _buildActionCard(
              icon: Icons.inventory_2_outlined,
              color: Colors.purpleAccent,
              title: 'Importar / Exportar productos',
              description: 'Respalda o restaura los productos de inventario.',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const InventoryBackupZipScreen(), // o InventoryBackupZipScreen()
                  ),
                );
              },
            ),
            _buildActionCard(
              icon: Icons.delete_forever,
              color: Colors.redAccent,
              title: 'Limpiar base de datos',
              description: 'Elimina todos los datos excepto administrador.',
              onPressed: _cleanDatabase,
            ),
            const SizedBox(height: 20),
            if (_isLoading) const Center(child: CircularProgressIndicator()),
            if (_statusMessage.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _statusMessage,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                      fontSize: 15, color: Colors.black87),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required Color color,
    required String title,
    required String description,
    required VoidCallback onPressed,
  }) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      margin: const EdgeInsets.symmetric(vertical: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: color.withOpacity(0.15),
                child: Icon(icon, color: color, size: 30),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: GoogleFonts.poppins(
                            fontSize: 17, fontWeight: FontWeight.w600)),
                    Text(description,
                        style: GoogleFonts.poppins(
                            fontSize: 14, color: Colors.grey[700])),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
