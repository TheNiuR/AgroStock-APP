import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import '../core/constants/api_constants.dart';
import '../core/database/database_helper.dart';
import '../models/insumo_model.dart';
import 'auth_service.dart';

class SyncResult {
  final bool success;
  final int totalProcesados;
  final String mensaje;

  SyncResult({
    required this.success,
    required this.totalProcesados,
    required this.mensaje,
  });
}

class SyncService {
  static final SyncService instance = SyncService._init();
  SyncService._init();

  // Ejecuta la sincronización en lote (Batch Sync) con FastAPI usando JWT
  Future<SyncResult> sincronizarColaPendiente() async {
    final pendientes = await DatabaseHelper.instance.getTransaccionesPendientes();

    if (pendientes.isEmpty) {
      return SyncResult(
        success: true,
        totalProcesados: 0,
        mensaje: 'No hay transacciones pendientes por sincronizar.',
      );
    }

    final payload = {
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'transacciones': pendientes.map((t) => t.toApiPayload()).toList(),
    };

    try {
      var response = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}${ApiConstants.syncBatch}'),
            headers: AuthService.instance.authHeaders,
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 8));

      // Si el access token expiró (401), intentar refrescarlo una vez
      if (response.statusCode == 401) {
        final refreshed = await AuthService.instance.refreshSession();
        if (refreshed) {
          response = await http
              .post(
                Uri.parse('${ApiConstants.baseUrl}${ApiConstants.syncBatch}'),
                headers: AuthService.instance.authHeaders,
                body: jsonEncode(payload),
              )
              .timeout(const Duration(seconds: 8));
        }
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        final confirmados = data['procesados'] as List<dynamic>? ?? [];
        final rechazados = data['rechazados'] as List<dynamic>? ?? [];

        for (var c in confirmados) {
          final clientUuid = c['client_transaction_id'];
          final serverId = c['server_transaction_id']?.toString() ?? 'SERVER-OK';
          await DatabaseHelper.instance.marcarTransaccionSincronizada(clientUuid, serverId);
        }

        for (var r in rechazados) {
          final clientUuid = r['client_transaction_id'];
          final detail = r['detail']?.toString() ?? 'Rechazado por el servidor';
          await DatabaseHelper.instance.marcarTransaccionError(clientUuid, detail);
        }

        return SyncResult(
          success: rechazados.isEmpty,
          totalProcesados: confirmados.length,
          mensaje: rechazados.isEmpty
              ? 'Se sincronizaron con éxito ${confirmados.length} operaciones.'
              : 'Sincronizadas: ${confirmados.length}. Rechazadas: ${rechazados.length}.',
        );
      } else if (response.statusCode == 401) {
        return SyncResult(
          success: false,
          totalProcesados: 0,
          mensaje: 'Sesión expirada. Vuelve a iniciar sesión para sincronizar.',
        );
      } else {
        return SyncResult(
          success: false,
          totalProcesados: 0,
          mensaje: 'Error del servidor: Código ${response.statusCode}',
        );
      }
    } catch (_) {
      return SyncResult(
        success: false,
        totalProcesados: 0,
        mensaje: 'Sin conexión con el servidor FastAPI. Las transacciones se mantienen seguras en SQLite.',
      );
    }
  }

  // Actualiza el catálogo local de SQLite desde FastAPI preservando metadatos FEFO locales
  Future<bool> sincronizarCatalogoDesdeApi() async {
    try {
      final response = await http
          .get(
            Uri.parse('${ApiConstants.baseUrl}${ApiConstants.insumos}'),
            headers: AuthService.instance.authHeaders,
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final List<dynamic> list = jsonDecode(response.body);
        final db = await DatabaseHelper.instance.database;
        for (var item in list) {
          final idStr = item['id'].toString();
          final existing = await DatabaseHelper.instance.getInsumoById(idStr);
          final insumo = InsumoModel(
            id: idStr,
            codigo: item['codigo'] ?? '',
            nombre: item['nombre'] ?? '',
            categoria: item['categoria'] ?? '',
            descripcion: item['descripcion'] ?? '',
            stockActual: (item['stock_actual'] ?? 0).toDouble(),
            stockMinimo: (item['stock_minimo'] ?? 30.0).toDouble(),
            unidadMedida: item['unidad_medida'] ?? 'kg',
            requiresDiio: item['requires_diio'] == true,
            bodega: item['bodega'] ?? 'Bodega Central Moncopulli',
            presentacion: item['presentacion']?.toString() ?? existing?.presentacion,
            lote: item['lote']?.toString() ?? existing?.lote,
            fechaVencimiento: item['fecha_vencimiento']?.toString() ?? existing?.fechaVencimiento,
            diasResguardoLeche: item['dias_resguardo_leche'] is int
                ? item['dias_resguardo_leche'] as int
                : (existing?.diasResguardoLeche ?? 0),
          );
          await db.insert(
            'insumos',
            insumo.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await DatabaseHelper.instance.refreshReactiveCounters(notifyVersion: true);
        return true;
      }
    } catch (_) {}
    return false;
  }
}
