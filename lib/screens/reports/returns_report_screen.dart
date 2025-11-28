import 'package:flutter/material.dart';
import 'report_base.dart';

class ReturnsReportScreen extends StatelessWidget {
  const ReturnsReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ReportBase(
      titlePrefix: 'Devoluciones',
      color: Colors.redAccent,
      exportBaseName: 'devoluciones_report',
      mode: ReportMode.returns,
    );
  }
}
