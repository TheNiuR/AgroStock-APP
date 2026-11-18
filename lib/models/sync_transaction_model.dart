import 'package:uuid/uuid.dart';

class SyncTransactionModel {
  final String clientUuid; // Identificador único UUID v4 para idempotencia
  final String insumoId;
  final String insumoCodigo;
  final String insumoNombre;
  final String tipoMovimiento; // "EGRESO", "INGRESO" o "RETIRO"
  final double cantidad;
  final String unidadMedida;
  final String observacion;
  final String? diio; // Arete DIIO obligatorio para fármacos/ganado
  final String? documentoReferencia; // Guía de despacho para ingresos
  final String fechaLocal; // ISO-8601
  final String rutUsuario;
  String syncStatus; // "PENDIENTE", "SINCRONIZADO", "ERROR"
  String? serverId;
  String? errorMensaje;

  SyncTransactionModel({
    String? clientUuid,
    required this.insumoId,
    required this.insumoCodigo,
    required this.insumoNombre,
    required this.tipoMovimiento,
    required this.cantidad,
    required this.unidadMedida,
    this.observacion = '',
    this.diio,
    this.documentoReferencia,
    String? fechaLocal,
    required this.rutUsuario,
    this.syncStatus = 'PENDIENTE',
    this.serverId,
    this.errorMensaje,
  })  : clientUuid = clientUuid ?? const Uuid().v4(),
        fechaLocal = fechaLocal ?? DateTime.now().toIso8601String();

  Map<String, dynamic> toMap() {
    return {
      'client_uuid': clientUuid,
      'insumo_id': insumoId,
      'insumo_codigo': insumoCodigo,
      'insumo_nombre': insumoNombre,
      'tipo_movimiento': tipoMovimiento,
      'cantidad': cantidad,
      'unidad_medida': unidadMedida,
      'observacion': observacion,
      'diio': diio,
      'documento_referencia': documentoReferencia,
      'fecha_local': fechaLocal,
      'rut_usuario': rutUsuario,
      'sync_status': syncStatus,
      'server_id': serverId,
      'error_mensaje': errorMensaje,
    };
  }

  factory SyncTransactionModel.fromMap(Map<String, dynamic> map) {
    return SyncTransactionModel(
      clientUuid: map['client_uuid'],
      insumoId: map['insumo_id'],
      insumoCodigo: map['insumo_codigo'] ?? '',
      insumoNombre: map['insumo_nombre'] ?? '',
      tipoMovimiento: map['tipo_movimiento'] ?? 'RETIRO',
      cantidad: (map['cantidad'] ?? 0).toDouble(),
      unidadMedida: map['unidad_medida'] ?? 'kg',
      observacion: map['observacion'] ?? '',
      diio: map['diio'],
      documentoReferencia: map['documento_referencia'],
      fechaLocal: map['fecha_local'],
      rutUsuario: map['rut_usuario'] ?? '',
      syncStatus: map['sync_status'] ?? 'PENDIENTE',
      serverId: map['server_id'],
      errorMensaje: map['error_mensaje'],
    );
  }

  // Payload listo para enviar al endpoint batch de FastAPI
  Map<String, dynamic> toApiPayload() {
    return {
      'client_transaction_id': clientUuid,
      'insumo_id': insumoId,
      'tipo_movimiento': tipoMovimiento,
      'cantidad': cantidad,
      'observacion': observacion,
      'diio': diio,
      'documento_referencia': documentoReferencia,
      'fecha_movimiento': fechaLocal,
    };
  }
}
