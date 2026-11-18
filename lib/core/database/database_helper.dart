import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../../models/insumo_model.dart';
import '../../models/sync_transaction_model.dart';
import '../../models/user_model.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('agrostock_offline.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 2,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE usuarios ADD COLUMN refresh_token TEXT');
      await db.execute('ALTER TABLE sync_queue ADD COLUMN documento_referencia TEXT');
    }
  }

  Future<void> _createDB(Database db, int version) async {
    // 1. Tabla de Usuarios Locales (Caché de sesión)
    await db.execute('''
      CREATE TABLE usuarios (
        rut TEXT PRIMARY KEY,
        nombre TEXT NOT NULL,
        rol TEXT NOT NULL,
        pin_hash TEXT,
        token TEXT,
        refresh_token TEXT,
        isGuest INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // 2. Tabla de Insumos (Catálogo local para consulta sin señal)
    await db.execute('''
      CREATE TABLE insumos (
        id TEXT PRIMARY KEY,
        codigo TEXT NOT NULL,
        nombre TEXT NOT NULL,
        categoria TEXT NOT NULL,
        descripcion TEXT,
        stock_actual REAL NOT NULL CHECK(stock_actual >= 0),
        unidad_medida TEXT NOT NULL,
        requires_diio INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // 3. Tabla de Cola de Sincronización (Offline-First e Idempotencia con UUID)
    await db.execute('''
      CREATE TABLE sync_queue (
        client_uuid TEXT PRIMARY KEY,
        insumo_id TEXT NOT NULL,
        insumo_codigo TEXT NOT NULL,
        insumo_nombre TEXT NOT NULL,
        tipo_movimiento TEXT NOT NULL,
        cantidad REAL NOT NULL,
        unidad_medida TEXT NOT NULL,
        observacion TEXT,
        diio TEXT,
        documento_referencia TEXT,
        fecha_local TEXT NOT NULL,
        rut_usuario TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'PENDIENTE',
        server_id TEXT,
        error_mensaje TEXT
      )
    ''');

    // Sembrar catálogo inicial de insumos de Agrícola Moncopulli
    await _seedInitialData(db);
  }

  Future<void> _seedInitialData(Database db) async {
    final insumos = [
      InsumoModel(
        id: '1',
        codigo: 'INS-001',
        nombre: 'Urea Granulada',
        categoria: 'Fertilizante',
        descripcion: 'Fertilizante nitrogenado de alta pureza (46% N), ideal para el crecimiento de praderas y cultivos.',
        stockActual: 120.0,
        unidadMedida: 'kg',
        requiresDiio: false,
      ),
      InsumoModel(
        id: '2',
        codigo: 'INS-002',
        nombre: 'Glifosato',
        categoria: 'Herbicida',
        descripcion: 'Herbicida sistémico no selectivo para control total de malezas previas a siembra.',
        stockActual: 45.0,
        unidadMedida: 'L',
        requiresDiio: false,
      ),
      InsumoModel(
        id: '3',
        codigo: 'INS-003',
        nombre: 'Fosfato Diamónico',
        categoria: 'Fertilizante',
        descripcion: 'Fuente concentrada de fósforo y nitrógeno para fertilización de siembra.',
        stockActual: 200.0,
        unidadMedida: 'kg',
        requiresDiio: false,
      ),
      InsumoModel(
        id: '4',
        codigo: 'INS-004',
        nombre: 'Atrazina',
        categoria: 'Herbicida',
        descripcion: 'Herbicida selectivo para control de malezas en cultivo de maíz forrajero.',
        stockActual: 28.0,
        unidadMedida: 'L',
        requiresDiio: false,
      ),
      InsumoModel(
        id: '5',
        codigo: 'INS-005',
        nombre: 'Sulfato de Amonio',
        categoria: 'Fertilizante',
        descripcion: 'Fertilizante con aporte de nitrógeno amoniacal y azufre disponible.',
        stockActual: 150.0,
        unidadMedida: 'kg',
        requiresDiio: false,
      ),
      InsumoModel(
        id: '6',
        codigo: 'INS-006',
        nombre: '2,4-D',
        categoria: 'Herbicida',
        descripcion: 'Herbicida hormonal selectivo para malezas de hoja ancha en pasturas.',
        stockActual: 60.0,
        unidadMedida: 'L',
        requiresDiio: false,
      ),
      InsumoModel(
        id: '7',
        codigo: 'INS-007',
        nombre: 'Cloruro de Potasio',
        categoria: 'Fertilizante',
        descripcion: 'Aporte de potasio soluble para vigor de pastoreo en lechería.',
        stockActual: 300.0,
        unidadMedida: 'kg',
        requiresDiio: false,
      ),
      InsumoModel(
        id: '8',
        codigo: 'INS-008',
        nombre: 'Mancozeb',
        categoria: 'Fungicida',
        descripcion: 'Fungicida protector de amplio espectro para prevención de hongos foliares.',
        stockActual: 75.0,
        unidadMedida: 'kg',
        requiresDiio: false,
      ),
      InsumoModel(
        id: '9',
        codigo: 'INS-009',
        nombre: 'Cefalexina Lactancia (Mastitis)',
        categoria: 'Sanitario Animal',
        descripcion: 'Antibiótico intramamario para control de mastitis clínica. Requiere DIIO obligatorio.',
        stockActual: 40.0,
        unidadMedida: 'dosis',
        requiresDiio: true,
      ),
    ];

    for (var insumo in insumos) {
      await db.insert('insumos', insumo.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    }

    // Usuario demo precargado
    await db.insert('usuarios', {
      'rut': '14.821.903-K',
      'nombre': 'Operario Agrícola Moncopulli',
      'rol': 'Operario de Campo',
      'pin_hash': '123456', // En producción se almacena con hash Argon2id/Bcrypt
      'token': null,
      'isGuest': 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // --- Operaciones de Insumos ---
  Future<List<InsumoModel>> getAllInsumos() async {
    final db = await instance.database;
    final result = await db.query('insumos', orderBy: 'nombre ASC');
    return result.map((e) => InsumoModel.fromMap(e)).toList();
  }

  Future<InsumoModel?> getInsumoById(String id) async {
    final db = await instance.database;
    final result = await db.query('insumos', where: 'id = ?', whereArgs: [id]);
    if (result.isNotEmpty) {
      return InsumoModel.fromMap(result.first);
    }
    return null;
  }

  // Descuento local inmediato con validación estricta de no negatividad
  Future<bool> descontarStockLocal(String insumoId, double cantidad) async {
    final db = await instance.database;
    return await db.transaction((txn) async {
      final insumoData = await txn.query('insumos', where: 'id = ?', whereArgs: [insumoId]);
      if (insumoData.isEmpty) return false;

      final stockActual = (insumoData.first['stock_actual'] as num).toDouble();
      if (stockActual < cantidad) {
        // Regla crítica de negocio: Bloqueo de stock negativo
        return false;
      }

      final nuevoStock = stockActual - cantidad;
      await txn.update(
        'insumos',
        {'stock_actual': nuevoStock},
        where: 'id = ?',
        whereArgs: [insumoId],
      );
      return true;
    });
  }

  // Suma local inmediata para ingresos autorizados
  Future<bool> sumarStockLocal(String insumoId, double cantidad) async {
    final db = await instance.database;
    return await db.transaction((txn) async {
      final insumoData = await txn.query('insumos', where: 'id = ?', whereArgs: [insumoId]);
      if (insumoData.isEmpty) return false;
      final stockActual = (insumoData.first['stock_actual'] as num).toDouble();
      await txn.update(
        'insumos',
        {'stock_actual': stockActual + cantidad},
        where: 'id = ?',
        whereArgs: [insumoId],
      );
      return true;
    });
  }

  // --- Operaciones de Cola de Sincronización (Offline Queue) ---
  Future<void> encolarTransaccion(SyncTransactionModel tx) async {
    final db = await instance.database;
    await db.insert('sync_queue', tx.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<SyncTransactionModel>> getTransaccionesPendientes() async {
    final db = await instance.database;
    final result = await db.query(
      'sync_queue',
      where: 'sync_status = ?',
      whereArgs: ['PENDIENTE'],
      orderBy: 'fecha_local ASC',
    );
    return result.map((e) => SyncTransactionModel.fromMap(e)).toList();
  }

  Future<List<SyncTransactionModel>> getHistorialMovimientos() async {
    final db = await instance.database;
    final result = await db.query('sync_queue', orderBy: 'fecha_local DESC');
    return result.map((e) => SyncTransactionModel.fromMap(e)).toList();
  }

  Future<int> countTransaccionesPendientes() async {
    final db = await instance.database;
    final result = await db.rawQuery(
      "SELECT COUNT(*) as count FROM sync_queue WHERE sync_status = 'PENDIENTE'",
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> marcarTransaccionSincronizada(String clientUuid, String serverId) async {
    final db = await instance.database;
    await db.update(
      'sync_queue',
      {
        'sync_status': 'SINCRONIZADO',
        'server_id': serverId,
        'error_mensaje': null,
      },
      where: 'client_uuid = ?',
      whereArgs: [clientUuid],
    );
  }

  Future<void> marcarTransaccionError(String clientUuid, String error) async {
    final db = await instance.database;
    await db.update(
      'sync_queue',
      {
        'sync_status': 'ERROR',
        'error_mensaje': error,
      },
      where: 'client_uuid = ?',
      whereArgs: [clientUuid],
    );
  }
}
