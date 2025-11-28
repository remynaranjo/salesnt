import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'inventory_screen.dart';
import '../helpers/database_helper.dart';
import 'category_screen.dart';
import 'add_product_screen.dart';
import 'sales_screen.dart';
import 'sales_report_screen.dart';
import 'sales_history_screen.dart';
import 'user_management_screen.dart';
import 'backup_restore_screen.dart';
import 'sales_export_screen.dart';
import 'login_screen.dart';
import 'business_info_screen.dart';
import 'returns_screen.dart';
import 'inventory_report_screen.dart';
import 'unit_screen.dart';
import 'report_screen_horizontal.dart';
import 'adjustment_type_screen.dart';
import 'warranty_screen.dart';
import 'daily_closure_screen.dart';
import 'cost_sheets_screen.dart';
import '../helpers/session_manager.dart';
import '../helpers/license_manager.dart';
import 'package:flutter/services.dart';
import 'help_screen.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'dart:io';
import 'package:uuid/uuid.dart';
class HomeScreen extends StatefulWidget {
  final Map<String, dynamic> user;

  const HomeScreen({super.key, required this.user});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final dbHelper = DatabaseHelper.instance;
  int _selectedIndex = 0;
  int _licenseDaysRemaining = 0;
  late List<Widget> _screens;
  late String role;
  String installId = '';



  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // 1. Inicializa Install ID
      await _initInstallId();

      // 2. Revisar registros de licencia y mantener solo uno
      final infoList = await DatabaseHelper.instance.getAllLicenses();

      if (infoList.length > 1) {
        // Mantener solo el primer registro, eliminar los demás
        for (int i = 1; i < infoList.length; i++) {
          await DatabaseHelper.instance.deleteLicense(infoList[i]['id']);
        }
      }

      // 3. Verificar licencia
      await _checkLicenseOnStart();
    });

    // Cargar días de licencia en UI
    _loadLicenseDays();

    // Inicializar rol
    role = widget.user['role'] ?? 'vendedor';

    // Pantallas principales
    _screens = [
      _buildDashboard(),
      SalesScreen(userId: widget.user['id']),
      ReportsScreenHorizontal(user: widget.user),
      BackupRestoreScreen(),
    ];
  }


  Future<void> _initializeApp() async {
    try {
      print('>> _initializeApp START');

      // 1. Inicializa Install ID
      await _initInstallId();

      // 2. Revisar registros de licencia
      final infoList = await DatabaseHelper.instance.getAllLicenses();

      if (infoList.isEmpty) {
        await DatabaseHelper.instance.insertOrUpdateLicense(
          token: 'TU_TOKEN_GENERADO',
          installId: installId!,
          startDate: DateTime.now(),
          days: 30,
        );
      } else if (infoList.length > 1) {
        for (int i = 1; i < infoList.length; i++) {
          await DatabaseHelper.instance.deleteLicense(infoList[i]['id']);
        }
      }

      // 3. Verificar licencia
      await _checkLicenseOnStart();

      print('>> _initializeApp END');
    } catch (e, st) {
      print('Error en _initializeApp: $e\n$st');
    }
  }



  Future<void> _initInstallId() async {
    try {
      print('>> _initInstallId START');
      String? id = await DatabaseHelper.instance.getInstallId();
      print('>> getInstallId returned: $id');

      if (id == null) {
        print('>> Generando nuevo Install ID');
        id = const Uuid().v4();
        await DatabaseHelper.instance.saveInstallId(id);
      }

      setState(() {
        installId = id!;
      });

      print('>> Install ID final: $installId');
    } catch (e, st) {
      print('Error en _initInstallId: $e\n$st');
    }
  }


  Future<void> _checkLicenseOnStart() async {
    if (installId == null) {
      print('Install ID no está inicializado');
      return;
    }

    final info = await DatabaseHelper.instance.getLicenseInfo();

    if (info.isEmpty) {
      _showLicenseDialog(reason: 'No hay licencia registrada.');
      return;
    }

    final token = info['token'] as String?;
    if (token == null || token.isEmpty) {
      _showLicenseDialog(reason: 'Licencia inválida o no disponible.');
      return;
    }

    final result = await LicenseManager.verifyLicense(
      token,
      currentInstallId: installId!,
    );

    // --- Debug seguro ---
    final startDateStr = result['startDate'] as String?;
    final daysRemaining = result['daysRemaining'] ?? 0;
    final expired = result['expired'] == true;
    final valid = result['valid'] == true;

    DateTime? expiryDate;
    if (startDateStr != null && result['days'] != null) {
      final startDate = DateTime.tryParse(startDateStr);
      if (startDate != null) {
        expiryDate = startDate.add(Duration(days: result['days']));
      }
    }
/*
    print('--- DEBUG LICENCIA ---');
    print('StartDate: $startDateStr');
    print('ExpiryDate: $expiryDate');
    print('Days remaining: $daysRemaining');
    print('Valid: $valid');
    print('Expired: $expired');
    print('Install ID actual: $installId');
    print('Install ID token: ${result['installId']}');
    print('----------------------');
*/
    if (!valid || expired || daysRemaining <= 0) {
      _showLicenseDialog(
        reason: expired ? 'Tu licencia ha expirado.' : 'Licencia inválida o no disponible.',
      );
      return;
    }

    setState(() {
      _licenseDaysRemaining = daysRemaining;
    });
  }




  void _showLicenseDialog({String? reason}) async {
    final licenseController = TextEditingController();
    final dialogInstallId = installId ?? 'No disponible';

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Licencia requerida'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (reason != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Text(reason, style: const TextStyle(color: Colors.red)),
              ),
            TextField(
              controller: licenseController,
              decoration: const InputDecoration(
                labelText: 'Ingrese su licencia',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SelectableText('Install ID: $dialogInstallId')
                ),
                IconButton(
                  icon: const Icon(Icons.copy),
                  tooltip: 'Copiar Install ID',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: installId));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Install ID copiado al portapapeles')),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () async {
              final token = licenseController.text.trim();
              if (token.isEmpty) return;


              final verify = await LicenseManager.verifyLicense(
                token,
                currentInstallId: installId!,
              );
              if (verify['valid'] == true) {
                // asegurarse que startDate sea DateTime
                final startIso = verify['startDate'] as String?;
                final DateTime startDate = startIso != null
                    ? DateTime.parse(startIso)
                    : DateTime.now();

                // days (si viene)
                final days = verify['days'] is int ? verify['days'] as int : int.tryParse(verify['days']?.toString() ?? '') ?? 0;

                // Guardar en DB (nota: saveLicenseToken ahora acepta startDate y opcionalmente days)
                await DatabaseHelper.instance.saveLicenseToken(
                  token,
                  startDate: startDate,
                  days: days > 0 ? days : null,
                  installId: installId!,  // <-- esto es obligatorio ahora
                );

                final totalDays = days;
                final elapsed = DateTime.now().difference(startDate).inDays;
                final daysRemaining = totalDays - elapsed;

                setState(() {
                  _licenseDaysRemaining = daysRemaining > 0 ? daysRemaining : 0;
                });

                Navigator.pop(context);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Licencia inválida: ${verify['reason']}')),
                );
              }
            },

            child: const Text('Validar'),
          ),
        ],
      ),
    );
  }





  void showLicenseExpiredDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Licencia Expirada'),
          content: const Text(
            'Tu licencia ha caducado. Por favor ingresa una nueva licencia para continuar usando SalesNT.',
            style: TextStyle(color: Colors.red),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _showLicenseDialog(); // vuelve a pedir licencia
              },
              child: const Text('Ingresar Licencia'),
            ),
          ],
        );
      },
    );
  }
  Future<void> _logout() async {
    // Borra sesión
    await SessionManager.clearSession();

    // Navega al LoginScreen
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }
  // Al inicializar la pantalla:
  Future<void> checkLicense() async {
    final token = await DatabaseHelper.instance.getLicenseToken();

    if (token == null || token.isEmpty) {
      _showLicenseDialog();
      return;
    }



    final result = await LicenseManager.verifyLicense(
      token,
      currentInstallId: installId!,
    );
    if (result['valid']) {
      print('Licencia válida, días restantes: ${result['daysRemaining']}');
    } else {
      print('Licencia inválida: ${result['reason']}');
    }

    if (result['expired'] == true) {
      showLicenseExpiredDialog();
      return;
    }

    setState(() {
      _licenseDaysRemaining = result['daysRemaining'] as int;
    });
  }


  /// Cierra sesión y redirige al login
  Future<void> logout(BuildContext context) async {
    // borra sesión en memoria y SharedPreferences
    await SessionManager.clearSession();

    // navegar al login
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  Future<void> _confirmLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Deseas cerrar tu sesión actual?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _logout();
    }
  }

  /// 🏠 Panel principal
  Widget _buildDashboard() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('🛒 Productos'),
          if (role == 'admin')
            _buildGrid([
              _buildMenuCard(
                title: 'Datos del Negocio',
                icon: Icons.business,
                color: Colors.brown,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => BusinessInfoScreen(
                      currentUserRole: widget.user['role'],
                      currentUserName: widget.user['username'],
                    ),
                  ),
                ),
              ),
              _buildMenuCard(
                title: 'Categorías',
                icon: Icons.category,
                color: Colors.deepPurple,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CategoryScreen()),
                ),
              ),
              _buildMenuCard(
                title: 'Unidades de medida',
                icon: Icons.straighten,
                color: Colors.orange,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const UnitScreen()),
                ),
              ),
              _buildMenuCard(
                title: 'Tipo de ajuste de inventario',
                icon: Icons.description,
                color: Colors.redAccent,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdjustmentTypeScreen()),
                ),
              ),
              _buildMenuCard(
                title: 'Agregar Producto',
                icon: Icons.add_box,
                color: Colors.green,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddProductScreen()),
                ),
              ),
              _buildMenuCard(
                title: 'Inventario',
                icon: Icons.inventory_2,
                color: Colors.teal,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => InventoryScreen(user: widget.user)),
                ),
              ),
              _buildMenuCard(
                title: 'Reporte de Inventario',
                icon: Icons.inventory_outlined,
                color: Colors.purpleAccent,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => InventoryExportScreen(user: widget.user)),
                ),
              ),
            ])
          else
            _buildGrid([
              _buildMenuCard(
                title: 'Inventario (solo lectura)',
                icon: Icons.inventory,
                color: Colors.teal,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => InventoryScreen(user: widget.user)),
                ),
              ),
            ]),
          const SizedBox(height: 24),
          _buildSectionTitle('💰 Ventas y Reportes'),
          _buildGrid([
            _buildMenuCard(
              title: 'Ventas',
              icon: Icons.point_of_sale,
              color: Colors.indigo,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SalesScreen(userId: widget.user['id'])),
              ),
            ),
            _buildMenuCard(
              title: 'Garantía',
              icon: Icons.star_rate,
              color: Colors.deepPurpleAccent,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => AddWarrantyScreen()),
              ),
            ),
            _buildMenuCard(
              title: 'Cierre del día',
              icon: Icons.fact_check,
              color: Colors.blueGrey,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => DailyClosureScreen()),
              ),
            ),
            _buildMenuCard(
              title: 'Historial de Ventas',
              icon: Icons.history,
              color: Colors.blue,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SalesHistoryScreen()),
              ),
            ),
            _buildMenuCard(
              title: 'Devoluciones',
              icon: Icons.assignment_return,
              color: Colors.redAccent,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ReturnsScreen(user: widget.user)),
              ),
            ),

            _buildMenuCard(
              title: 'Ficha de Costo',
              icon: Icons.receipt_long,
              color: Colors.teal,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => CostSheetsScreen()),
              ),
            ),
            _buildMenuCard(
              title: 'Reporte de Ventas',
              icon: Icons.bar_chart,
              color: Colors.orange,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SalesReportScreen()),
              ),
            ),
            _buildMenuCard(
              title: 'Exportar Ventas',
              icon: Icons.file_upload,
              color: Colors.purple,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SalesExportScreen()),
              ),
            ),
          ]),
          const SizedBox(height: 24),
          if (role == 'admin') ...[
            _buildSectionTitle('🧑‍💼 Administración'),
            _buildGrid([
              _buildMenuCard(
                title: 'Usuarios',
                icon: Icons.group,
                color: Colors.pink,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const UserManagementScreen()),
                ),
              ),
              _buildMenuCard(
                title: 'Reportes',
                icon: Icons.analytics,
                color: Colors.indigo,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ReportsScreenHorizontal(user: widget.user)),
                ),
              ),
              _buildMenuCard(
                title: 'Ingresar / Renovar Licencia',
                icon: Icons.vpn_key,
                color: Colors.green,
                onTap: () {
                  _showLicenseDialog();
                },
              ),
              _buildMenuCard(
                title: 'Backup y Restauración',
                icon: Icons.backup,
                color: Colors.grey,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BackupRestoreScreen()),
                ),
              ),
            ]),
          ],
          const SizedBox(height: 24),
          Center(
            child: ElevatedButton.icon(
              onPressed: _confirmLogout,
              icon: const Icon(Icons.logout),
              label: const Text('Cerrar Sesión'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.black87,
        ),
      ),
    );
  }

  Widget _buildGrid(List<Widget> cards) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      children: cards,
    );
  }

  Widget _buildMenuCard({
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Card(
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              colors: [color.withOpacity(0.85), color.withOpacity(0.55)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 48, color: Colors.white),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  // 🔹 DRAWER IZQUIERDO
  Widget _buildDrawer() {
    final username = widget.user['username'];
    final role = widget.user['role'];

    return Drawer(
      child: Column(
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(color: Colors.white),
            child: Center(
              child: Image.asset(
                'assets/icon/app_icon.png',
                fit: BoxFit.contain,
              ),
            ),
          ),
          if (_licenseDaysRemaining > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch, // hace que los hijos llenen el ancho
                children: [
                  Text(
                    'Días de licencia restantes: $_licenseDaysRemaining',
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.redAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurpleAccent, // fondo blanco
                      foregroundColor: Colors.white, // texto negro
                      padding: const EdgeInsets.symmetric(vertical: 10), // más alto
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () {
                      _showLicenseDialog(); // abrir ventana de ingresar licencia
                    },
                    child: const Text(
                      'Renovar Licencia',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                if (role == 'admin') ExpansionTile(
                  leading: const Icon(Icons.inventory_2, color: Colors.teal),
                  title: const Text('Productos'),
                  childrenPadding: const EdgeInsets.only(left: 32.0),
                  children: [

                    _buildDrawerTile('Datos del Negocio', Icons.business, Colors.brown, () {
                      Navigator.push(context, MaterialPageRoute(
                        builder: (_) => BusinessInfoScreen(
                          currentUserRole: widget.user['role'],
                          currentUserName: widget.user['username'],
                        ),
                      ));
                    }),
                    _buildDrawerTile('Categorías', Icons.category, Colors.deepPurple, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const CategoryScreen()));
                    }),
                    _buildDrawerTile('Unidades de medida', Icons.straighten, Colors.orange, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const UnitScreen()));
                    }),
                    _buildDrawerTile('Tipo de ajuste de inventario', Icons.description, Colors.redAccent, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const AdjustmentTypeScreen()));
                    }),
                    _buildDrawerTile('Agregar Producto', Icons.add_box, Colors.green, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const AddProductScreen()));
                    }),
                    _buildDrawerTile('Inventario', Icons.inventory_2, Colors.teal, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => InventoryScreen(user: widget.user)));
                    }),
                    _buildDrawerTile('Reporte de Inventario', Icons.inventory_outlined, Colors.purpleAccent, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => InventoryExportScreen(user: widget.user)));
                    }),
                  ],
                )
                else _buildDrawerTile('Inventario (solo lectura)', Icons.inventory, Colors.teal, () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => InventoryScreen(user: widget.user)));
                }),

                ExpansionTile(
                  leading: const Icon(Icons.point_of_sale, color: Colors.indigo),
                  title: const Text('Ventas y Reportes'),
                  childrenPadding: const EdgeInsets.only(left: 32.0),
                  children: [
                    _buildDrawerTile('Ventas', Icons.point_of_sale, Colors.indigo, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => SalesScreen(userId: widget.user['id'])));
                    }),
                    _buildDrawerTile('Garantía', Icons.star_rate, Colors.deepPurpleAccent, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => AddWarrantyScreen()));
                    }),
                    _buildDrawerTile('Cierre del Día', Icons.fact_check, Colors.blueGrey, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => DailyClosureScreen()));
                    }),
                    _buildDrawerTile('Historial de Ventas', Icons.history, Colors.blue, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => SalesHistoryScreen()));
                    }),
                    _buildDrawerTile('Devoluciones', Icons.assignment_return, Colors.redAccent, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => ReturnsScreen(user: widget.user)));
                    }),
                    _buildDrawerTile('Reporte de Ventas', Icons.bar_chart, Colors.orange, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => SalesReportScreen()));
                    }),
                    _buildDrawerTile('Exportar Ventas', Icons.file_upload, Colors.purple, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const SalesExportScreen()));
                    }),
                  ],
                ),

                if (role == 'admin') ExpansionTile(
                  leading: const Icon(Icons.admin_panel_settings, color: Colors.pink),
                  title: const Text('Administración'),
                  childrenPadding: const EdgeInsets.only(left: 32.0),
                  children: [
                    _buildDrawerTile('Usuarios', Icons.group, Colors.pink, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const UserManagementScreen()));
                    }),
                    _buildDrawerTile('Reportes', Icons.analytics, Colors.indigo, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => ReportsScreenHorizontal(user: widget.user)));
                    }),
                    _buildDrawerTile('Backup y Restauración', Icons.backup, Colors.grey, () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const BackupRestoreScreen()));
                    }),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Text(
                'Usuario: $username',
                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawerTile(String title, IconData icon, Color color, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title),
      onTap: () {
        Navigator.pop(context); // Cierra el drawer
        onTap();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final username = widget.user['username'];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Bienvenido, $username'),
            if (_licenseDaysRemaining > 0)
              Text(
                'Días de licencia restantes: $_licenseDaysRemaining',
                style: const TextStyle(fontSize: 14, color: Colors.redAccent),
              ),
          ],
        ),
        centerTitle: true,
        actions: [
          // ---- BOTÓN DE AYUDA ----
          IconButton(
            icon: const Icon(Icons.help_outline),
            tooltip: 'Ayuda / Información',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => HelpScreen()),
              );
            },
          ),

          // ---- BOTÓN DE LOGOUT ----
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _confirmLogout,
          ),
        ],
      ),
      drawer: _buildDrawer(),
      body: _screens[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        selectedItemColor: Colors.indigo,
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Inicio'),
          BottomNavigationBarItem(icon: Icon(Icons.point_of_sale), label: 'Ventas'),
          BottomNavigationBarItem(icon: Icon(Icons.bar_chart), label: 'Reportes'),
          BottomNavigationBarItem(icon: Icon(Icons.backup), label: 'Respaldo'),
        ],
      ),
    );
  }

  Future<void> _loadLicenseDays() async {
    final db = DatabaseHelper.instance;
    final days = await db.getLicenseDaysRemaining(); // función del DatabaseHelper

    setState(() {
      _licenseDaysRemaining = days;
    });
  }
}
