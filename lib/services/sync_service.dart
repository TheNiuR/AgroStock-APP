import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants/api_constants.dart';
import '../core/database/database_helper.dart';
import '../models/sync_transaction_model.dart';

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

  // Ejecuta la sincronización en lote (Batch Sync) con FastAPI
  Future<SyncResult> sincronizarColaPendiente() async {
    final pendientes = await DatabaseHelper.instance.getTransaccionesPendientes();

    if (pendientes.isEmpty) {
      return SyncResult(
        success: true,
        totalProcesados: 0,
        mensaje: 'No hay transacciones pendientes por sincronizar.',
      );
    }

    // Construcción del lote con identificadores únicos de cliente (UUID) para idempotencia
    final payload = {
      'timestamp': DateTime.now().toIso8601String(),
      'transacciones': pendientes.map((t) => t.toApiPayload()).toList(),
    };

    try {
      final response = await http
          .post(
            Uri.parse('${ApiConstants.baseUrl}${ApiConstants.syncBatch}'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        final confirmados = data['procesados'] as List<dynamic>? ?? [];

        for (var c in confirmados) {
          final clientUuid = c['client_transaction_id'];
          final serverId = c['server_transaction_id']?.toString() ?? 'SERVER-OK';
          await DatabaseHelper.instance.marcarTransaccionSincronizada(clientUuid, serverId);
        }

        return SyncResult(
          success: true,
          totalProcesados: confirmados.length,
          mensaje: 'Se sincronizaron con éxito ${confirmados.length} operaciones.',
        );
      } else {
        return SyncResult(
          success: false,
          totalProcesados: 0,
          mensaje: 'Error del servidor: Código ${response.statusCode}',
        );
      }
    } catch (e) {
      // Simulación offline si no hay backend activo en el entorno
      // Permite probar la cola de sincronización con respuesta exitosa simulada si se desea
      return SyncResult(
        success: false,
        totalProcesados: 0,
        mensaje: 'Sin conexión con el servidor FastAPI. Las transacciones se mantienen seguras en SQLite.',
      );
    }
  }
}
