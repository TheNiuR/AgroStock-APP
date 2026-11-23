import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/insumo_model.dart';
import '../../models/sync_transaction_model.dart';
import '../../models/user_model.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  DatabaseHelper._init();

  static const _insumosKey = 'agrostock_web_insumos';
  static const _usuariosKey = 'agrostock_web_usuarios';
  static const _queueKey = 'agrostock_web_sync_queue';
  SharedPreferences? _prefs;

  Future<SharedPreferences> get _storage async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<void> get database async {
    await _ensureSeed();
  }

  Future<void> _ensureSeed() async {
    final storage = await _storage;
    if (storage.containsKey(_insumosKey)) return;

    final items = [
      InsumoModel(id: '1', codigo: 'INS-001', nombre: 'Urea Granulada', categoria: 'Fertilizante', descripcion: 'Fertilizante nitrogenado', stockActual: 120, unidadMedida: 'kg'),
      InsumoModel(id: '2', codigo: 'INS-002', nombre: 'Glifosato', categoria: 'Herbicida', descripcion: 'Herbicida para control de malezas', stockActual: 45, unidadMedida: 'L'),
      InsumoModel(id: '3', codigo: 'INS-003', nombre: 'Fosfato Diamonico', categoria: 'Fertilizante', descripcion: 'Fuente de fosforo y nitrogeno', stockActual: 200, unidadMedida: 'kg'),
      InsumoModel(id: '4', codigo: 'INS-004', nombre: 'Atrazina', categoria: 'Herbicida', descripcion: 'Herbicida selectivo', stockActual: 28, unidadMedida: 'L'),
      InsumoModel(id: '5', codigo: 'INS-005', nombre: 'Bolos', categoria: 'Sanitario Animal', descripcion: 'Bolos de identificacion', stockActual: 40, unidadMedida: 'unidades'),
    ];

    await storage.setString(_insumosKey, jsonEncode(items.map((item) => item.toMap()).toList()));
    await storage.setString(_usuariosKey, jsonEncode([
      {
        'rut': '14.821.903-K',
        'nombre': 'Operario Agricola Moncopulli',
        'rol': 'OPERARIO',
        'pin_hash': '123456',
        'token': null,
        'refresh_token': null,
        'isGuest': 0,
      },
      {
        'rut': '12.345.678-9',
        'nombre': 'Administrador Moncopulli',
        'rol': 'ADMINISTRADOR',
        'pin_hash': '123456',
        'token': null,
        'refresh_token': null,
        'isGuest': 0,
      },
    ]));
    await storage.setString(_queueKey, jsonEncode([]));
  }

  Future<List<Map<String, dynamic>>> _readList(String key) async {
    await _ensureSeed();
    final storage = await _storage;
    final raw = storage.getString(key);
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List).map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  Future<void> _writeList(String key, List<Map<String, dynamic>> items) async {
    final storage = await _storage;
    await storage.setString(key, jsonEncode(items));
  }

  Future<List<InsumoModel>> getAllInsumos() async {
    final rows = await _readList(_insumosKey);
    final items = rows.map(InsumoModel.fromMap).toList();
    items.sort((a, b) => a.nombre.compareTo(b.nombre));
    return items;
  }

  Future<InsumoModel?> getInsumoById(String id) async {
    final items = await getAllInsumos();
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<bool> _changeStock(String id, double amount) async {
    final rows = await _readList(_insumosKey);
    final index = rows.indexWhere((row) => row['id'].toString() == id);
    if (index < 0) return false;
    final current = (rows[index]['stock_actual'] as num?)?.toDouble() ?? 0;
    final next = current + amount;
    if (next < 0) return false;
    rows[index]['stock_actual'] = next;
    await _writeList(_insumosKey, rows);
    return true;
  }

  Future<bool> descontarStockLocal(String insumoId, double cantidad) {
    return _changeStock(insumoId, -cantidad);
  }

  Future<bool> sumarStockLocal(String insumoId, double cantidad) {
    return _changeStock(insumoId, cantidad);
  }

  Future<void> upsertInsumo(InsumoModel insumo) async {
    final rows = await _readList(_insumosKey);
    final index = rows.indexWhere((row) => row['id'].toString() == insumo.id);
    if (index >= 0) {
      rows[index] = insumo.toMap();
    } else {
      rows.add(insumo.toMap());
    }
    await _writeList(_insumosKey, rows);
  }

  Future<void> encolarTransaccion(SyncTransactionModel tx) async {
    final rows = await _readList(_queueKey);
    rows.add(tx.toMap());
    await _writeList(_queueKey, rows);
  }

  Future<List<SyncTransactionModel>> getTransaccionesPendientes() async {
    final rows = await _readList(_queueKey);
    return rows
        .where((row) => row['sync_status'] == 'PENDIENTE')
        .map(SyncTransactionModel.fromMap)
        .toList();
  }

  Future<List<SyncTransactionModel>> getHistorialMovimientos() async {
    final rows = await _readList(_queueKey);
    final result = rows.map(SyncTransactionModel.fromMap).toList();
    result.sort((a, b) => b.fechaLocal.compareTo(a.fechaLocal));
    return result;
  }

  Future<int> countTransaccionesPendientes() async {
    return (await getTransaccionesPendientes()).length;
  }

  Future<List<SyncTransactionModel>> getRecentTransactions({int limit = 5}) async {
    final items = await getHistorialMovimientos();
    return items.take(limit).toList();
  }

  Future<int> countPendingTransactions() => countTransaccionesPendientes();

  Future<void> marcarTransaccionSincronizada(String clientUuid, String serverId) async {
    final rows = await _readList(_queueKey);
    final index = rows.indexWhere((row) => row['client_uuid'] == clientUuid);
    if (index < 0) return;
    rows[index]['sync_status'] = 'SINCRONIZADO';
    rows[index]['server_id'] = serverId;
    rows[index]['error_mensaje'] = null;
    await _writeList(_queueKey, rows);
  }

  Future<void> marcarTransaccionError(String clientUuid, String error) async {
    final rows = await _readList(_queueKey);
    final index = rows.indexWhere((row) => row['client_uuid'] == clientUuid);
    if (index < 0) return;
    rows[index]['sync_status'] = 'ERROR';
    rows[index]['error_mensaje'] = error;
    await _writeList(_queueKey, rows);
  }

  Future<void> saveUser(UserModel user, String pin) async {
    final rows = await _readList(_usuariosKey);
    final map = user.toMap()..['pin_hash'] = pin;
    final index = rows.indexWhere((row) => row['rut'] == user.rut);
    if (index >= 0) {
      rows[index] = map;
    } else {
      rows.add(map);
    }
    await _writeList(_usuariosKey, rows);
  }

  Future<UserModel?> findUser(String rut, String pin) async {
    final rows = await _readList(_usuariosKey);
    for (final row in rows) {
      if (row['rut'].toString().replaceAll('.', '').replaceAll('-', '').toUpperCase() == rut && row['pin_hash'] == pin) {
        return UserModel.fromMap(row);
      }
    }
    return null;
  }

  Future<void> updateUserTokens(UserModel user) async {
    final rows = await _readList(_usuariosKey);
    final index = rows.indexWhere((row) => row['rut'] == user.rut);
    if (index < 0) return;
    rows[index]['token'] = user.token;
    rows[index]['refresh_token'] = user.refreshToken;
    await _writeList(_usuariosKey, rows);
  }
}
