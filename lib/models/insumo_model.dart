class InsumoModel {
  final String id;
  final String codigo;
  final String nombre;
  final String categoria;
  final String descripcion;
  final double stockActual;
  final double stockMinimo;
  final String unidadMedida;
  final bool requiresDiio; // Trazabilidad sanitaria de aretes DIIO
  final String bodega; // Bodega física de almacenamiento

  InsumoModel({
    required this.id,
    required this.codigo,
    required this.nombre,
    required this.categoria,
    required this.descripcion,
    required this.stockActual,
    this.stockMinimo = 0,
    required this.unidadMedida,
    this.requiresDiio = false,
    this.bodega = 'Bodega Central Moncopulli',
  });

  factory InsumoModel.fromMap(Map<String, dynamic> map) {
    return InsumoModel(
      id: map['id']?.toString() ?? '',
      codigo: map['codigo'] ?? '',
      nombre: map['nombre'] ?? '',
      categoria: map['categoria'] ?? '',
      descripcion: map['descripcion'] ?? '',
      stockActual: (map['stock_actual'] ?? map['stockActual'] ?? 0).toDouble(),
      stockMinimo: (map['stock_minimo'] ?? map['stockMinimo'] ?? 0).toDouble(),
      unidadMedida: map['unidad_medida'] ?? map['unidadMedida'] ?? 'kg',
      requiresDiio: (map['requires_diio'] ?? map['requiresDiio'] ?? 0) == 1,
      bodega: map['bodega'] ?? 'Bodega Central Moncopulli',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'codigo': codigo,
      'nombre': nombre,
      'categoria': categoria,
      'descripcion': descripcion,
      'stock_actual': stockActual,
      'stock_minimo': stockMinimo,
      'unidad_medida': unidadMedida,
      'requires_diio': requiresDiio ? 1 : 0,
      'bodega': bodega,
    };
  }
}
