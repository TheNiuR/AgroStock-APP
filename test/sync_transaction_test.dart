import 'package:flutter_test/flutter_test.dart';
import 'package:agrostock_app/models/insumo_model.dart';
import 'package:agrostock_app/models/sync_transaction_model.dart';

void main() {
  group('AgroStock Offline-First Models (UT-06)', () {
    test('SyncTransactionModel genera UUID v4 estable y payload API válido', () {
      final tx = SyncTransactionModel(
        insumoId: '9',
        insumoCodigo: 'INS-009',
        insumoNombre: 'Cefalexina Lactancia',
        tipoMovimiento: 'EGRESO',
        cantidad: 2.0,
        unidadMedida: 'dosis',
        diio: 'CL-123456789',
        rutUsuario: '173334445',
      );

      expect(tx.clientUuid.length, greaterThanOrEqualTo(32));
      expect(tx.syncStatus, 'PENDIENTE');

      final payload = tx.toApiPayload();
      expect(payload['client_transaction_id'], tx.clientUuid);
      expect(payload['insumo_id'], '9');
      expect(payload['tipo_movimiento'], 'EGRESO');
      expect(payload['diio'], 'CL-123456789');

      // Reconstrucción desde SQLite map mantiene el mismo UUID
      final restored = SyncTransactionModel.fromMap(tx.toMap());
      expect(restored.clientUuid, tx.clientUuid);
      expect(restored.syncStatus, 'PENDIENTE');
    });

    test('InsumoModel parsea flags de trazabilidad DIIO correctamente', () {
      final insumo = InsumoModel.fromMap({
        'id': '9',
        'codigo': 'INS-009',
        'nombre': 'Cefalexina',
        'categoria': 'Sanitario Animal',
        'descripcion': 'Antibiótico',
        'stock_actual': 40.0,
        'unidad_medida': 'dosis',
        'requires_diio': 1,
      });

      expect(insumo.requiresDiio, true);
      expect(insumo.stockActual, 40.0);
      expect(insumo.bodega, 'Bodega Central Moncopulli');

      final insumoConBodega = InsumoModel.fromMap({
        'id': '4',
        'codigo': 'INS-004',
        'nombre': 'Detergente Alcalino CIP',
        'categoria': 'Higiene y Sala',
        'stock_actual': 80.0,
        'unidad_medida': 'L',
        'bodega': 'Bodega de Higiene y Sala',
      });
      expect(insumoConBodega.bodega, 'Bodega de Higiene y Sala');
    });
  });
}
