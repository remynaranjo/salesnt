import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'helpers/database_helper.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'helpers/session_manager.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inicializa SessionManager
  await SessionManager.init();
  final loggedIn = SessionManager.hasSession;

  Map<String, dynamic>? user;

  if (loggedIn) {
    final userId = await SessionManager.getUserId();
    if (userId != null) {
      // Recupera datos del usuario de la base de datos
      user = await DatabaseHelper.instance.getUserById(userId);
    }
  }

  runApp(MyApp(user: user));
}

class MyApp extends StatelessWidget {
  final Map<String, dynamic>? user;
  const MyApp({super.key, this.user});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SalesNT',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.indigo,
        fontFamily: 'Roboto',
      ),
      home: (user != null) ? HomeScreen(user: user!) : const LoginScreen(),
    );
  }
}

class SalesNTApp extends StatelessWidget {
  const SalesNTApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SalesNT',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.indigo,
        fontFamily: 'Roboto',
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('es', 'ES'),
        Locale('en', 'US'),
      ],
      home: const SplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(_initializeApp);
  }

  Future<void> _initializeApp() async {
    // breve delay para mostrar splash
    await Future.delayed(const Duration(milliseconds: 300));

    if (!mounted) return;

    final loggedIn = SessionManager.hasSession;
    Map<String, dynamic>? user;

    if (loggedIn) {
      final userId = await SessionManager.getUserId();
      if (userId != null) {
        user = await DatabaseHelper.instance.getUserById(userId);
      }
    }


    if (user != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => HomeScreen(user: user!)), // <- agregamos !
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    }

  }


  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image(image: AssetImage('assets/images/logo.png'), width: 160, height: 160),
            SizedBox(height: 20),
            CircularProgressIndicator(color: Colors.indigo),
            SizedBox(height: 10),
            Text('Iniciando SalesNT...', style: TextStyle(fontSize: 16, color: Colors.black54)),
          ],
        ),
      ),
    );
  }
}

/// Mantén tu función de inicialización de DB aquí (como la tenías antes)
Future<void> _initializeDatabase() async {
  final db = DatabaseHelper.instance;
  await db.database;
  final users = await db.getAllUsers();
  if (users.isEmpty) {
    await db.insertUser('admin', 'LasTunas.1000', 'admin');
  }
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
}
