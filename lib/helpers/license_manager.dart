// license_manager.dart
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class LicenseManager {
  static const String _prefsKeyInstallId = 'install_id';
  static const String _secretKey = 'RNDMCDANCANCREMY'; // <-- confirmado por ti

  // Genera o devuelve un Install ID persistido en SharedPreferences
  static Future<String> getInstallId() async {
    final prefs = await SharedPreferences.getInstance();
    String? installId = prefs.getString(_prefsKeyInstallId);
    if (installId == null) {
      installId = const Uuid().v4();
      await prefs.setString(_prefsKeyInstallId, installId);
    }
    print('Install ID actual: $installId');
    return installId;
  }

  // Normaliza Base64 URL-safe (para decoding)
  static String _normalizeBase64(String input) {
    var output = input.replaceAll('-', '+').replaceAll('_', '/');
    switch (output.length % 4) {
      case 2:
        output += '==';
        break;
      case 3:
        output += '=';
        break;
      case 0:
        break;
    }
    return output;
  }

  // Convierte bytes del hash a base64url sin padding
  static String _base64UrlNoPadding(List<int> bytes) {
    final b64 = base64Url.encode(bytes);
    return b64.replaceAll('=', '');
  }

  /// Verifica token:
  /// - permite token 'TEST' (prueba)
  /// - espera formato: payloadB64.signatureB64 (tu PHP genera payloadB64.sigB64)
  /// - valida firma HMAC SHA256 con _secretKey
  /// - valida deviceId (installId)
  /// - calcula expiración (startDate + days)
  static Future<Map<String, dynamic>> verifyLicense(
      String token, {
        required String currentInstallId,
      }) async {


    // Token de prueba
    if (token == 'TEST') {
      final now = DateTime.now();
      return {
        'valid': true,
        'reason': null,
        'expired': false,
        'days': 30,
        'startDate': now.toIso8601String(),
        'installId': currentInstallId,
      };
    }

    try {
      // Separar payload y firma
      final parts = token.split('.');
      if (parts.length < 2) {
        return {
          'valid': false,
          'reason': 'Formato de token inválido (no contiene firma).',
          'expired': false,
        };
      }

      final payloadB64 = parts[0];
      final sigB64 = parts[1];

      // Decodificar payload a JSON
      final payloadNormalized = _normalizeBase64(payloadB64);
      final payloadBytes = base64.decode(payloadNormalized);
      final payloadJson = utf8.decode(payloadBytes);
      final Map<String, dynamic> payload = jsonDecode(payloadJson);

      // Recalcular HMAC SHA256 sobre el JSON (igual que PHP)
      final key = utf8.encode(_secretKey);
      final msg = utf8.encode(payloadJson);
      final hmacSha = Hmac(sha256, key);
      final expectedHash = hmacSha.convert(msg).bytes;
      final expectedSig = _base64UrlNoPadding(expectedHash);

      // Comparar firmas
      if (expectedSig != sigB64) {
        return {
          'valid': false,
          'reason': 'Firma inválida (token alterado o secretKey incorrecto).',
          'expired': false,
        };
      }

      // Verificar deviceId usando el Install ID actual de la app
      final tokenDeviceId = payload['deviceId'] as String?;
      if (tokenDeviceId == null || tokenDeviceId != currentInstallId) {
        return {
          'valid': false,
          'reason': 'Licencia no válida para este dispositivo.',
          'expired': false,
        };
      }

      // Leer fechas/días
      final startDateRaw = payload['startDate'] as String?;
      final daysRaw = payload['days'];
      final days = (daysRaw is int) ? daysRaw : int.tryParse(daysRaw?.toString() ?? '') ?? 0;

      if (startDateRaw == null) {
        return {
          'valid': false,
          'reason': 'Start date faltante en token.',
          'expired': false,
        };
      }

      final startDate = DateTime.parse(startDateRaw);
      final expiryDate = startDate.add(Duration(days: days));
      final now = DateTime.now();
      final expired = now.isAfter(expiryDate);
      final daysRemaining = expired ? 0 : expiryDate.difference(now).inDays;
// 🔹 Agrega estos prints aquí
  /*    print('--- DEBUG VERIFY ---');
      print('StartDate: $startDate');
      print('ExpiryDate: $expiryDate');
      print('Now: $now');
      print('Days remaining: $daysRemaining');
      print('Install ID token: $tokenDeviceId');
      print('Install ID actual: $currentInstallId');
      print('Valid: ${daysRemaining > 0}');
      print('-------------------');
*/

      return {
        'valid': true,
        'reason': null,
        'expired': expired,
        'days': days,
        'daysRemaining': daysRemaining,
        'startDate': startDate.toIso8601String(),
        'installId': currentInstallId,
      };
    } catch (e, st) {
      print('Error al verificar licencia: $e\n$st');
      return {
        'valid': false,
        'reason': 'Token inválido o corrupto.',
        'expired': false,
      };
    }
  }

}
