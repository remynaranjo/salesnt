import 'package:flutter/material.dart';
import 'reports/sales_report_screen.dart';
import 'reports/returns_report_screen.dart';
import 'reports/profit_report_screen.dart';
import 'inventory_report_screen.dart'; // Import del reporte de inventario
import 'reports/product_analytics_report_screen.dart';
import 'reports/sales_by_user_report_screen.dart';
import 'reports/historical_sales_report_screen.dart';
import 'reports/low_stock_report_screen.dart';
import 'reports/inventory_adjustment_report_screen.dart';
import 'reports/cash_sales_report_screen.dart';
import 'reports/transfer_sales_report_screen.dart';
import 'reports/inventory_adjustments_report_screen.dart';
import 'reports/statics_by_day_screen.dart';
import 'reports/warranty_report_screen.dart';


class ReportsScreenHorizontal extends StatefulWidget {
  final Map<String, dynamic> user;
  const ReportsScreenHorizontal({super.key, required this.user});

  @override
  State<ReportsScreenHorizontal> createState() => _ReportsScreenHorizontalState();
}

class _ReportsScreenHorizontalState extends State<ReportsScreenHorizontal> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reportes'),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            const SizedBox(height: 16),
            const Text(
              'Seleccione un reporte',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 32),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    _buildReportButton(
                      context,
                      title: 'Ventas',
                      icon: Icons.bar_chart,
                      colors: [Colors.orange, Colors.deepOrangeAccent],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const SalesReportScreen()),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildReportButton(
                      context,
                      title: 'Devoluciones',
                      icon: Icons.assignment_return,
                      colors: [Colors.red, Colors.redAccent],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ReturnsReportScreen()),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildReportButton(
                      context,
                      title: 'Ganancias',
                      icon: Icons.attach_money,
                      colors: [Colors.green, Colors.lightGreen],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ProfitReportScreen()),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildReportButton(
                      context,
                      title: 'Ventas pago en efectivo',
                      icon: Icons.money,
                      colors: [Colors.blueGrey, Colors.blueGrey],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CashSalesReportScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildReportButton(
                      context,
                      title: 'Ventas pago por transferencia',
                      icon: Icons.credit_card,
                      colors: [Colors.lightBlue, Colors.lightBlueAccent],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TransferSalesReportScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildReportButton(
                      context,
                      title: 'Inventario',
                      icon: Icons.inventory_outlined,
                      colors: [Colors.purple, Colors.purpleAccent],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => InventoryExportScreen(user: widget.user),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildReportButton(
                      context,
                      title: 'Garantías',
                      icon: Icons.grade,
                      colors: [Colors.deepPurple, Colors.deepPurpleAccent],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => WarrantyReportScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // NUEVO BOTÓN: Inventario bajo
                    _buildReportButton(
                      context,
                      title: 'Inventario con bajo stock',
                      icon: Icons.inventory,
                      colors: [Colors.orange, Colors.orangeAccent],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => LowStockReportScreen(user: widget.user), // ❌ quitar const
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // NUEVO BOTÓN: Ajuste de inventario
                    _buildReportButton(
                      context,
                      title: 'Ajuste de inventario',
                      icon: Icons.playlist_add_check,
                      colors: [Colors.brown, Colors.brown],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const InventoryAdjustmentReportScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // NUEVO BOTÓN: Tipo de Ajuste de inventario
                    _buildReportButton(
                      context,
                      title: 'Tipo de ajuste de inventario',
                      icon: Icons.checklist,
                      colors: [Colors.brown, Colors.brown],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const InventoryAdjustmentsFilteredReportScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildReportButton(
                      context,
                      title: 'Estadísticas de ventas',
                      icon: Icons.query_stats,
                      colors: [Colors.blue, Colors.blueAccent],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProductAnalyticsReportScreen(user: widget.user),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildReportButton(
                      context,
                      title: 'Estadísticas de ventas por días',
                      icon: Icons.query_stats,
                      colors: [Colors.deepPurple, Colors.deepPurpleAccent],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => WeekdaySalesReportScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // NUEVO BOTÓN: Ventas por Usuario
                    _buildReportButton(
                      context,
                      title: 'Ventas por Usuario',
                      icon: Icons.groups,
                      colors: [Colors.teal, Colors.tealAccent],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SalesByUserReportScreen(user: widget.user), // ❌ quitar const
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // NUEVO BOTÓN: Historial de ventas
                    _buildReportButton(
                      context,
                      title: 'Análisis del historial de ventas',
                      icon: Icons.fact_check,
                      colors: [Colors.green, Colors.greenAccent],
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => HistoricalSalesReportScreen(user: widget.user), // ❌ quitar const
                        ),
                      ),
                    ),

                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportButton(BuildContext context,
      {required String title,
        required IconData icon,
        required List<Color> colors,
        required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        height: 80,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 6,
              offset: Offset(2, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            const SizedBox(width: 16),
            Icon(icon, size: 36, color: Colors.white),
            const SizedBox(width: 24),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 18,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
