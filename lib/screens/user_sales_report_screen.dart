import 'package:flutter/material.dart';
import '../helpers/database_helper.dart';

class UserSalesReportScreen extends StatefulWidget {
  const UserSalesReportScreen({super.key});

  @override
  State<UserSalesReportScreen> createState() => _UserSalesReportScreenState();
}

class _UserSalesReportScreenState extends State<UserSalesReportScreen> {
  final dbHelper = DatabaseHelper.instance;
  List<Map<String, dynamic>> _sales = [];
  List<Map<String, dynamic>> _users = [];
  int? _selectedUserId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    final data = await dbHelper.getAllUsers();
    setState(() {
      _users = data;
      _loading = false;
    });
  }

  Future<void> _loadSalesByUser() async {
    if (_selectedUserId == null) return;

    // ✅ Convertimos a int de forma segura
    final userId = _selectedUserId!;
    final data = await dbHelper.getSalesByUser(userId);

    setState(() {
      _sales = data;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Reporte de ventas por usuario')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            DropdownButtonFormField<int>(
              decoration: const InputDecoration(
                labelText: 'Selecciona un usuario',
                border: OutlineInputBorder(),
              ),
              value: _selectedUserId,
              items: _users.map((user) {
                return DropdownMenuItem<int>(
                  value: user['id'] as int,
                  child: Text(user['username']),
                );
              }).toList(),
              onChanged: (value) {
                setState(() {
                  _selectedUserId = value;
                });
                _loadSalesByUser();
              },
            ),
            const SizedBox(height: 20),
            Expanded(
              child: _sales.isEmpty
                  ? const Center(child: Text('No hay ventas registradas'))
                  : ListView.builder(
                itemCount: _sales.length,
                itemBuilder: (context, index) {
                  final sale = _sales[index];
                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: ListTile(
                      title: Text(
                          'Venta #${sale['id']} - \$${sale['total'].toStringAsFixed(2)}'),
                      subtitle: Text('Fecha:${dbHelper.formatDate(sale['date'])}'),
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
