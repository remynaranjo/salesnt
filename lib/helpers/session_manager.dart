import 'package:shared_preferences/shared_preferences.dart';

class SessionManager {
  static bool _sessionActive = false; // Sesión activa mientras la app no se cierre

  /// Inicializa la sesión desde SharedPreferences
  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _sessionActive = prefs.getBool('isLoggedIn') ?? false;
  }

  /// Getter para saber si hay sesión activa
  static bool get hasSession => _sessionActive;

  /// Guardar sesión al iniciar login
  static Future<void> startSession({required int userId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isLoggedIn', true);
    await prefs.setInt('userId', userId);
    _sessionActive = true;
  }

  /// Cerrar sesión
  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    _sessionActive = false;
  }

  /// Obtener ID de usuario actual
  static Future<int?> getUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('userId');
  }
}
