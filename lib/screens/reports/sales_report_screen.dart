import 'package:flutter/material.dart';
import 'report_base.dart';

class SalesReportScreen extends StatelessWidget {
  const SalesReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ReportBase(
      titlePrefix: 'Ventas',
      color: Colors.green,
      exportBaseName: 'ventas',
      mode: ReportMode.sales,
    );
  }
}
