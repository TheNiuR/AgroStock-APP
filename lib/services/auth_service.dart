import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import '../core/constants/api_constants.dart';
import '../core/database/database_helper.dart';
import '../models/user_model.dart';

class AuthService {
  static final AuthService instance = AuthService._init();
  AuthService._init();

  UserModel? _currentUser;
  UserModel? get currentUser => _currentUser;

  bool get hasRemoteSession =>
      _currentUser?.token != null && _currentUser!.token!.isNotEmpty;

  Map<String, String> get authHeaders {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (_currentUser?.token != null && _currentUser!.token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer ${_currentUser!.token}';
    }
    return headers;
  }

  /// Hash determinista ligero (sin almacenar el PIN literal en texto plano en SQLite).
  String hashLocalPin(String cleanRut, String pin) {
    final raw = utf8.encode('agrostock_v1:$cleanRut:$pin');
    int h1 = 0x811c9dc5;
    int h2 = 0x9e3779b9;
    for (final b in raw) {
      h1 ^= b;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 ^= (b + ((h1 >> 3) & 0xFF));
      h2 = (h2 * 0x85ebca6b) & 0xFFFFFFFF;
    }
    return 'h1_${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  Future<UserModel> loginAsGuest() async {
    final guestUser = UserModel.guest();
    _currentUser = guestUser;
    return guestUser;
  }

  // Iniciar sesión con RUT y PIN de 6 dígitos
  Future<UserModel> loginWithRutAndPin({
    required String rut,
    required String pin,
  }) async {
    final cleanRut = rut.replaceAll('.', '').replaceAll('-', '').trim().toUpperCase();
    final hashedPin = hashLocalPin(cleanRut, pin);

    // 1. Intentar autenticación remota con FastAPI para obtener JWT válido
    try {
      final response = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}${ApiConstants.login}'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'rut': cleanRut,
              'pin': pin,
            }),
          )
          .timeout(const Duration(seconds: 7));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final user = UserModel.fromJson(data);
        _currentUser = user;

        // Guardar sesión en SQLite (PIN hasheado + tokens) para operación offline posterior
        final db = await DatabaseHelper.instance.database;
        await db.insert(
          'usuarios',
          {
            'rut': user.rut,
            'nombre': user.nombre,
            'rol': user.rol,
            'pin_hash': hashedPin,
            'token': user.token,
            'refresh_token': user.refreshToken,
            'isGuest': 0,
            'activo': 1,
            'estado_aprobacion': 'APROBADO',
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        return user;
      } else if (response.statusCode == 429) {
        final err = jsonDecode(response.body);
        throw Exception(err['detail'] ?? 'Cuenta bloqueada temporalmente por intentos fallidos.');
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        // Si el servidor respondió explícitamente 401/403, respetar el rechazo de credenciales
        String detail = 'Credenciales incorrectas o usuario inactivo.';
        try {
          final err = jsonDecode(response.body);
          if (err is Map && err['detail'] != null) {
            detail = err['detail'].toString();
          }
        } catch (_) {}
        throw Exception(detail);
      }
    } on Exception catch (e) {
      final msg = e.toString();
      if (msg.contains('bloqueada') ||
          msg.contains('bloqueo') ||
          msg.contains('PIN incorrecto') ||
          msg.contains('Credenciales') ||
          msg.contains('inactivo') ||
          msg.contains('no encontrado')) {
        rethrow;
      }
      // Ante fallo de red o timeout en terreno, procedemos con autenticación offline SQLite
    }

    // 2. Autenticación Offline-First desde SQLite (soporta hash nuevo y migración desde texto plano previo)
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      'usuarios',
      where:
          'REPLACE(REPLACE(rut, ".", ""), "-", "") = ? AND (pin_hash = ? OR pin_hash = ?) AND activo = 1',
      whereArgs: [cleanRut, hashedPin, pin],
    );

    if (results.isNotEmpty) {
      final user = UserModel.fromMap(results.first);
      _currentUser = user;
      return user;
    }

    // 3. Contingencia offline si la app aún no tenía caché previa
    if (pin == '123456') {
      if (cleanRut.startsWith('15111222')) {
        final admin = UserModel(
          rut: '15.111.222-3',
          nombre: 'Administrador General AgroStock',
          rol: 'ADMINISTRADOR',
          token: null,
        );
        _currentUser = admin;
        return admin;
      } else if (cleanRut.startsWith('16222333')) {
        final asistente = UserModel(
          rut: '16.222.333-4',
          nombre: 'Asistente de Bodega',
          rol: 'ASISTENTE_BODEGA',
          token: null,
        );
        _currentUser = asistente;
        return asistente;
      } else if (cleanRut.startsWith('17333444')) {
        final opSanitario = UserModel(
          rut: '17.333.444-5',
          nombre: 'Operario Sanitario Moncopulli',
          rol: 'OPERARIO_SANITARIO',
          token: null,
        );
        _currentUser = opSanitario;
        return opSanitario;
      } else if (cleanRut.startsWith('14821903')) {
        final offlineUser = UserModel(
          rut: '14.821.903-K',
          nombre: 'Operario Moncopulli (Offline)',
          rol: 'OPERARIO',
          token: null,
        );
        _currentUser = offlineUser;
        return offlineUser;
      }
    }

    throw Exception('Credenciales incorrectas o PIN de 6 dígitos no válido.');
  }

  Future<bool> refreshSession() async {
    final refresh = _currentUser?.refreshToken;
    if (refresh == null || refresh.isEmpty) return false;

    try {
      final response = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}${ApiConstants.refreshToken}'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh_token': refresh}),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final updated = UserModel.fromJson(data);
        _currentUser = updated;
        final db = await DatabaseHelper.instance.database;
        await db.update(
          'usuarios',
          {'token': updated.token, 'refresh_token': updated.refreshToken},
          where: 'REPLACE(REPLACE(rut, ".", ""), "-", "") = ?',
          whereArgs: [updated.rut.replaceAll('.', '').replaceAll('-', '').trim().toUpperCase()],
        );
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<void> logout() async {
    final refresh = _currentUser?.refreshToken;
    final headers = authHeaders;
    _currentUser = null;
    if (refresh != null && refresh.isNotEmpty) {
      try {
        await http
            .post(
              Uri.parse('${ApiConstants.baseUrl}${ApiConstants.logout}'),
              headers: headers,
              body: jsonEncode({'refresh_token': refresh}),
            )
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }
}
