import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/database_helper.dart';
import 'login_screen.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  String _statusText = "Iniciando SalesNT...";

  @override
  void initState() {
    super.initState();

    // Dibuja primero la UI, luego inicializa la DB
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeApp();
    });
  }

  Future<void> _initializeApp() async {
    setState(() {
      _statusText = "Creando base de datos...";
    });

    final db = DatabaseHelper.instance;

    // Inicializa la base de datos y ejecuta _createDB/_upgradeDB
    await db.database;

    // Crear usuario admin si no existe
    final users = await db.getAllUsers();
    if (users.isEmpty) {
      await db.insertUser('admin', 'LasTunas.1000', 'admin');
    }

    // Crear registro de negocio si no existe
    final biz = await db.getBusinessInfo();
    if (biz == null) {
      await db.insertBusinessInfo({
        'name': 'Mi Negocio',
        'address': '',
        'phone': '',
        'email': '',
        'bankAccount': '',
        'logoPath': null,
        'qrCodePath': null,
      });
    }

    setState(() {
      _statusText = "Inicializando...";
    });

    // Espera mínima para que el splash sea visible
    await Future.delayed(const Duration(seconds: 1));

    if (!mounted) return;

    // Verifica sesión guardada
    final prefs = await SharedPreferences.getInstance();
    final isLoggedIn = prefs.getBool('isLoggedIn') ?? false;
    Map<String, dynamic>? user;

    if (isLoggedIn) {
      final userId = prefs.getInt('userId');
      if (userId != null) {
        user = await db.getUserById(userId);
      }
      if (user == null) {
        await prefs.clear();
      }
    }

    // Redirige al Home o Login
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) =>
        (isLoggedIn && user != null) ? HomeScreen(user: user) : const LoginScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/images/logo.png',
              width: 160,
              height: 160,
            ),
            const SizedBox(height: 20),
            const CircularProgressIndicator(color: Colors.indigo),
            const SizedBox(height: 10),
            Text(
              _statusText,
              style: const TextStyle(fontSize: 16, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}
