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

  Map<String, String> get authHeaders {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (_currentUser?.token != null && _currentUser!.token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer ${_currentUser!.token}';
    }
    return headers;
  }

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
        await DatabaseHelper.instance.saveUser(user, pin);

        return user;
      } else if (response.statusCode == 401 || response.statusCode == 429) {
        final err = jsonDecode(response.body);
        throw Exception(err['detail'] ?? 'Credenciales incorrectas.');
      }
    } on Exception catch (e) {
      if (e.toString().contains('Credenciales') || e.toString().contains('bloqueada') || e.toString().contains('PIN')) {
        rethrow;
      }
      // Si falla la red (terreno sin internet), recurrimos al modo Offline-First con SQLite
    }

    // Autenticación Offline-First desde la base de datos local SQLite
    final localUser = await DatabaseHelper.instance.findUser(cleanRut, pin);
    if (localUser != null) {
      final user = localUser;
      _currentUser = user;
      return user;
    }

    // Usuario demo de contingencia si no hay internet ni datos previos
    if (cleanRut.startsWith('14821903') && pin == '123456') {
      final offlineUser = UserModel(
        rut: '14.821.903-K',
        nombre: 'Operario Moncopulli (Offline)',
        rol: 'OPERARIO',
        token: null,
      );
      _currentUser = offlineUser;
      return offlineUser;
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
          .timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final updated = UserModel.fromJson(data);
        _currentUser = updated;
        await DatabaseHelper.instance.updateUserTokens(updated);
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
