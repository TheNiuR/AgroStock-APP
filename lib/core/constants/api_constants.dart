class ApiConstants {
  // URL base hacia FastAPI (desplegada en Railway o local en desarrollo)
  // Para emulador Android usar 10.0.2.2, o URL en la nube de producción
  static const String baseUrl = 'http://10.0.2.2:8000';

  // Endpoints de Autenticación
  static const String login = '/api/v1/auth/login';
  static const String verifyPin = '/api/v1/auth/verify-pin';
  static const String refreshToken = '/api/v1/auth/refresh';
  static const String logout = '/api/v1/auth/logout';

  // Endpoints de Insumos e Inventario
  static const String insumos = '/api/v1/insumos';
  static const String insumoDetail = '/api/v1/insumos/';

  // Sincronización Offline-First Idempotente (Lotes)
  static const String syncBatch = '/api/v1/sync/batch';
  static const String syncStatus = '/api/v1/sync/status';

  // Movimientos y Trazabilidad DIIO
  static const String movimientos = '/api/v1/movimientos';
  static const String animales = '/api/v1/animales/';
}
