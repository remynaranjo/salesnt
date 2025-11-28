import 'package:flutter/material.dart';
import '../helpers/database_helper.dart';

class UnitScreen extends StatefulWidget {
  const UnitScreen({super.key});

  @override
  State<UnitScreen> createState() => _UnitScreenState();
}

class _UnitScreenState extends State<UnitScreen> {
  final dbHelper = DatabaseHelper.instance;
  List<Map<String, dynamic>> _units = [];
  final TextEditingController _nameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadUnits();
  }

  Future<void> _loadUnits() async {
    final units = await dbHelper.getAllUnits();
    setState(() => _units = units);
  }

  Future<void> _addUnit() async {
    if (_nameController.text.isEmpty) return;
    await dbHelper.insertUnit(_nameController.text.trim());
    _nameController.clear();
    _loadUnits();
  }

  // 🔹 Método seguro para eliminar unidad
  Future<void> _confirmDeleteUnit(Map<String, dynamic> unit) async {
    // Confirmación del usuario
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar eliminación'),
        content: Text('¿Está seguro que desea eliminar la unidad "${unit['name']}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      // Verificar si la unidad está asociada a algún producto
      bool canDelete = await dbHelper.canDeleteUnit(unit['id']);
      if (!canDelete) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se puede eliminar esta unidad: está asociada a algún producto.',
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }

      await dbHelper.deleteUnit(unit['id']);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unidad eliminada correctamente')),
      );
      _loadUnits();
    }
  }

  Future<void> _editUnit(int id, String currentName) async {
    final editController = TextEditingController(text: currentName);

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Editar unidad'),
          content: TextField(
            controller: editController,
            decoration: const InputDecoration(
              labelText: 'Nombre',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () async {
                final newName = editController.text.trim();
                if (newName.isEmpty) return;

                await dbHelper.updateUnit(id, newName);
                Navigator.pop(context);
                _loadUnits();
              },
              child: const Text('Actualizar'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Unidades de medida'),
        backgroundColor: Colors.teal,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Nueva unidad',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _addUnit,
                  child: const Text('Agregar'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.builder(
                itemCount: _units.length,
                itemBuilder: (_, index) {
                  final u = _units[index];
                  return ListTile(
                    title: Text(u['name']),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit, color: Colors.blue),
                          onPressed: () => _editUnit(u['id'], u['name']),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () => _confirmDeleteUnit(u), // 🔹 Usar método seguro
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
