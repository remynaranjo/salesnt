import 'package:flutter/material.dart';
import '../helpers/database_helper.dart';

class AdjustmentTypeScreen extends StatefulWidget {
  const AdjustmentTypeScreen({super.key});

  @override
  State<AdjustmentTypeScreen> createState() => _AdjustmentTypeScreenState();
}

class _AdjustmentTypeScreenState extends State<AdjustmentTypeScreen> {
  final dbHelper = DatabaseHelper.instance;
  List<Map<String, dynamic>> adjustmentTypes = [];
  final TextEditingController nameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadAdjustmentTypes();
  }

  Future<void> _loadAdjustmentTypes() async {
    final data = await dbHelper.getAdjustmentTypes();
    setState(() {
      adjustmentTypes = data;
    });
  }

  Future<void> _addAdjustmentType() async {
    final name = nameController.text.trim();
    if (name.isEmpty) return;

    await dbHelper.insertAdjustmentType(name);
    nameController.clear();
    _loadAdjustmentTypes();
  }

  Future<void> _updateAdjustmentType(int id, String name) async {
    await dbHelper.updateAdjustmentType(id, name);
    _loadAdjustmentTypes();
  }

  Future<void> _deleteAdjustmentType(int id) async {
    await dbHelper.deleteAdjustmentType(id);
    _loadAdjustmentTypes();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Tipos de Ajuste de Inventario',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.teal,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 4,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Nuevo tipo de ajuste',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _addAdjustmentType,
                  child: const Text('Agregar'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: adjustmentTypes.length,
              itemBuilder: (context, index) {
                final adj = adjustmentTypes[index];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  elevation: 3,
                  child: ListTile(
                    title: Text(adj['name']),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit, color: Colors.blue),
                          onPressed: () async {
                            final controller =
                            TextEditingController(text: adj['name']);
                            final result = await showDialog<String>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Editar tipo de ajuste'),
                                content: TextField(
                                  controller: controller,
                                  decoration: const InputDecoration(
                                    labelText: 'Nombre',
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Cancelar'),
                                  ),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.teal,
                                    ),
                                    onPressed: () =>
                                        Navigator.pop(context, controller.text),
                                    child: const Text('Guardar'),
                                  ),
                                ],
                              ),
                            );

                            if (result != null && result.trim().isNotEmpty) {
                              await _updateAdjustmentType(adj['id'], result.trim());
                            }
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () => _deleteAdjustmentType(adj['id']),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
