import 'package:flutter/material.dart';
import 'report_base.dart';

class ProfitReportScreen extends StatelessWidget {
  const ProfitReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ReportBase(
      titlePrefix: 'Ganancias',
      color: Colors.green,
      exportBaseName: 'ganancias_report',
      mode: ReportMode.profit,
    );
  }
}
