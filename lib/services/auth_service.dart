import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants/api_constants.dart';
import '../core/database/database_helper.dart';
import '../models/user_model.dart';

class AuthService {
  static final AuthService instance = AuthService._init();
  AuthService._init();

  UserModel? _currentUser;
  UserModel? get currentUser => _currentUser;

  // Iniciar sesión como invitado (sin clave ni PIN)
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

    // Intentar primero autenticación remota con backend FastAPI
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
          .timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final user = UserModel.fromJson(data);
        _currentUser = user;

        // Guardar sesión en SQLite para permitir accesos posteriores sin conexión
        final db = await DatabaseHelper.instance.database;
        await db.insert('usuarios', {
          'rut': user.rut,
          'nombre': user.nombre,
          'rol': user.rol,
          'pin_hash': pin, // En producción se guarda el hash
          'token': user.token,
          'isGuest': 0,
        });

        return user;
      }
    } catch (_) {
      // Si falla la red (terreno sin internet), recurrimos al modo Offline-First con SQLite
    }

    // Autenticación Offline-First desde la base de datos local SQLite
    final db = await DatabaseHelper.instance.database;
    final results = await db.query(
      'usuarios',
      where: 'REPLACE(REPLACE(rut, ".", ""), "-", "") = ? AND pin_hash = ?',
      whereArgs: [cleanRut, pin],
    );

    if (results.isNotEmpty) {
      final user = UserModel.fromMap(results.first);
      _currentUser = user;
      return user;
    }

    // Usuario demo de contingencia si no hay internet ni datos previos
    if (cleanRut.startsWith('14821903') && pin == '123456') {
      final offlineUser = UserModel(
        rut: '14.821.903-K',
        nombre: 'Operario Moncopulli (Offline)',
        rol: 'Operario de Campo',
        token: null,
      );
      _currentUser = offlineUser;
      return offlineUser;
    }

    throw Exception('Credenciales incorrectas o PIN de 6 dígitos no válido.');
  }

  void logout() {
    _currentUser = null;
  }
}
