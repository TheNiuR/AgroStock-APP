import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../models/insumo_model.dart';
import '../../models/sync_transaction_model.dart';
import '../../services/auth_service.dart';
import '../../services/sync_service.dart';
import '../retiros/retiro_success_screen.dart';

class AdminIngresoInsumoScreen extends StatefulWidget {
  final InsumoModel? preselectedInsumo;

  const AdminIngresoInsumoScreen({super.key, this.preselectedInsumo});

  @override
  State<AdminIngresoInsumoScreen> createState() => _AdminIngresoInsumoScreenState();
}

class _AdminIngresoInsumoScreenState extends State<AdminIngresoInsumoScreen> {
  List<InsumoModel> _insumos = [];
  List<String> _bodegas = [];
  InsumoModel? _selectedInsumo;
  String _selectedBodega = 'Bodega Central Moncopulli';
  String _selectedProveedor = 'Insumos Agrícolas del Sur Ltda.';
  double _cantidad = 20.0;
  bool _isLoading = false;

  final List<String> _proveedores = const [
    'Insumos Agrícolas del Sur Ltda.',
    'Cooprinsem Osorno · Puyehue',
    'BioAgro Chile S.A.',
    'Veterinaria Moncopulli SpA',
  ];

  final TextEditingController _cantidadController = TextEditingController(text: '20');
  final TextEditingController _documentoController = TextEditingController(text: 'GD-2026-0842');
  final TextEditingController _loteController = TextEditingController();
  final TextEditingController _vencimientoController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _cantidadController.dispose();
    _documentoController.dispose();
    _loteController.dispose();
    _vencimientoController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    final list = await DatabaseHelper.instance.getAllInsumos();
    final bodRows = await DatabaseHelper.instance.getAllBodegas();
    final bodNames = bodRows.map((b) => b['nombre'].toString()).toList();
    if (bodNames.isEmpty) {
      bodNames.add('Bodega Central Moncopulli');
    }

    if (mounted) {
      setState(() {
        _insumos = list;
        _bodegas = bodNames;
        if (widget.preselectedInsumo != null) {
          final match = _insumos.where((i) => i.id == widget.preselectedInsumo!.id);
          _selectedInsumo = match.isNotEmpty ? match.first : (_insumos.isNotEmpty ? _insumos.first : null);
        } else if (_insumos.isNotEmpty) {
          final sal = _insumos.where((i) => i.nombre.toLowerCase().contains('sal'));
          _selectedInsumo = sal.isNotEmpty ? sal.first : _insumos.first;
        }
        if (_selectedInsumo != null) {
          if (!_bodegas.contains(_selectedInsumo!.bodega)) {
            _bodegas.add(_selectedInsumo!.bodega);
          }
          _selectedBodega = _selectedInsumo!.bodega;
          _loteController.text = _selectedInsumo!.lote ?? '';
          _vencimientoController.text = _selectedInsumo!.fechaVencimiento ?? '';
        }
      });
    }
  }

  void _ajustarCantidad(double delta) {
    final nueva = (_cantidad + delta).clamp(1.0, 999999.0);
    HapticFeedback.selectionClick();
    setState(() {
      _cantidad = nueva;
      _cantidadController.text = formatStockNumber(nueva);
    });
  }

  Future<void> _pickFechaVencimiento() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 180)),
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 1825)),
    );
    if (picked != null && mounted) {
      final iso =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      setState(() => _vencimientoController.text = iso);
    }
  }

  Future<void> _abrirModalCrearNuevoProducto() async {
    final nombreCtrl = TextEditingController();
    final codigoCtrl = TextEditingController();
    final stockMinCtrl = TextEditingController(text: '30');
    final presCtrl = TextEditingController();
    String categoria = 'Nutrición Animal';
    String unidad = 'sacos';
    bool requiresDiio = false;

    final creado = await showModalBottomSheet<InsumoModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetRadius)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Crear nuevo producto',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nombreCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del producto *',
                        hintText: 'Ej. Sal mineral bovino 25 kg',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: presCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Presentación (opcional)',
                        hintText: 'Ej. Saco 25 kg, Bidón 20 L',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: codigoCtrl,
                            decoration: const InputDecoration(
                              labelText: 'SKU (opcional)',
                              hintText: 'Auto',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: stockMinCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Stock mínimo'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: categoria,
                            decoration: const InputDecoration(labelText: 'Categoría'),
                            items: const [
                              'Fertilizante',
                              'Herbicida',
                              'Higiene y Sala',
                              'Sanitario Animal',
                              'Nutrición Animal',
                              'Identificación y SAG',
                            ].map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13)))).toList(),
                            onChanged: (v) {
                              if (v != null) setModalState(() => categoria = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: unidad,
                            decoration: const InputDecoration(labelText: 'Unidad'),
                            items: const ['sacos', 'unidades', 'kg', 'L', 'dosis', 'frascos']
                                .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModalState(() => unidad = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: AppColors.primary,
                      title: const Text(
                        'Exige trazabilidad DIIO (SAG)',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      value: requiresDiio,
                      onChanged: (val) => setModalState(() => requiresDiio = val),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: () async {
                        if (nombreCtrl.text.trim().isEmpty) return;
                        final sMin = double.tryParse(stockMinCtrl.text) ?? 30;
                        final remote = await SyncService.instance.crearProductoRemoto(
                          codigoSku: codigoCtrl.text,
                          nombre: nombreCtrl.text,
                          categoria: categoria,
                          descripcion: '',
                          stockActual: 0,
                          stockMinimo: sMin,
                          unidadMedida: unidad,
                          requiresDiio: requiresDiio,
                          bodega: _selectedBodega,
                        );
                        final serverModel = remote.ok && remote.data is InsumoModel
                            ? remote.data as InsumoModel
                            : null;
                        final nuevo = await DatabaseHelper.instance.crearInsumoLocal(
                          codigo: serverModel?.codigo ?? codigoCtrl.text,
                          nombre: nombreCtrl.text,
                          categoria: categoria,
                          descripcion: '',
                          stockInicial: 0,
                          stockMinimo: sMin,
                          unidadMedida: unidad,
                          requiresDiio: requiresDiio,
                          bodega: _selectedBodega,
                          presentacion: presCtrl.text,
                          forcedId: serverModel?.id,
                          synced: serverModel != null,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(nuevo);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                serverModel != null
                                    ? 'Producto creado y sincronizado (${nuevo.codigo}).'
                                    : remote.message,
                              ),
                              backgroundColor: serverModel != null ? AppColors.emeraldDark : AppColors.warning,
                            ),
                          );
                        }
                      },
                      child: const Text('Crear y seleccionar'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (creado != null) {
      await _loadCatalog();
      setState(() {
        _selectedInsumo = _insumos.firstWhere((i) => i.id == creado.id, orElse: () => creado);
      });
    }
  }

  Future<void> _registrarIngreso() async {
    if (_selectedInsumo == null) return;
    if (_cantidad <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa una cantidad mayor a 0')),
      );
      return;
    }

    final doc = _documentoController.text.trim();
    if (doc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ingresa el N.º de Guía de despacho o Factura.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    final user = AuthService.instance.currentUser;
    final rut = user?.rut ?? '16.222.333-4';
    final userName = user?.rol == 'ADMINISTRADOR' ? 'Administrador' : (user?.nombre ?? 'Bodeguero');
    final stockFinal = _selectedInsumo!.stockActual + _cantidad;
    final loteFinal = _loteController.text.trim().isNotEmpty
        ? _loteController.text.trim().toUpperCase()
        : _selectedInsumo!.lote;

    await DatabaseHelper.instance.sumarStockLocal(
      _selectedInsumo!.id,
      _cantidad,
      nuevaBodega: _selectedBodega,
      nuevoLote: loteFinal,
      nuevaFechaVencimiento: _vencimientoController.text.trim(),
    );

    await DatabaseHelper.instance.registrarAuditoriaLocal(
      titulo: 'Ingresaste ${formatStockNumber(_cantidad)} ${_selectedInsumo!.unidadMedida} de ${_selectedInsumo!.nombre}',
      detalle: '$_selectedBodega · Guía $doc · $_selectedProveedor',
      usuario: userName,
      rol: user?.rol ?? 'ASISTENTE_BODEGA',
      entidad: 'movimiento',
      accion: 'INGRESO',
    );

    final transaccion = SyncTransactionModel(
      insumoId: _selectedInsumo!.id,
      insumoCodigo: _selectedInsumo!.codigo,
      insumoNombre: _selectedInsumo!.nombre,
      tipoMovimiento: 'INGRESO',
      cantidad: _cantidad,
      unidadMedida: _selectedInsumo!.unidadMedida,
      observacion: 'Proveedor · $_selectedProveedor',
      centroCosto: _selectedBodega.replaceAll('Bodega ', ''),
      lote: loteFinal,
      diio: null,
      documentoReferencia: doc,
      rutUsuario: rut,
      syncStatus: 'PENDIENTE',
      stockResultante: stockFinal,
    );

    await DatabaseHelper.instance.encolarTransaccion(transaccion);
    HapticFeedback.heavyImpact();

    if (!mounted) return;
    setState(() => _isLoading = false);

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => RetiroSuccessScreen(
          transaccion: transaccion,
          stockRestante: stockFinal,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    final rolLabel = (user?.rol ?? '').toUpperCase() == 'ADMINISTRADOR' ? 'Administrador' : 'Bodeguero';
    final stockHabia = _selectedInsumo?.stockActual ?? 0.0;
    final stockQuedaran = stockHabia + _cantidad;
    final unidad = _selectedInsumo?.unidadMedida ?? 'unidades';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            AgroHeader(
              title: 'Registrar entrada',
              subtitle: 'Recepción de proveedor · $rolLabel',
              onBack: () => Navigator.of(context).pop(),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Proveedor', style: AppTheme.sectionLabelStyle),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: _selectedProveedor,
                      isExpanded: true,
                      items: _proveedores
                          .map((p) => DropdownMenuItem(value: p, child: Text(p, overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedProveedor = v);
                      },
                    ),
                    const SizedBox(height: 12),

                    const Text('Documento de referencia (Guía / Factura)', style: AppTheme.sectionLabelStyle),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _documentoController,
                      decoration: const InputDecoration(hintText: 'GD-2026-0842'),
                    ),
                    const SizedBox(height: 12),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Producto', style: AppTheme.sectionLabelStyle),
                        InkWell(
                          onTap: _abrirModalCrearNuevoProducto,
                          child: const Text(
                            '+ Nuevo producto',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<InsumoModel>(
                      value: _selectedInsumo,
                      isExpanded: true,
                      items: _insumos
                          .map((i) => DropdownMenuItem(
                                value: i,
                                child: Text(i.nombre, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedInsumo = val;
                            if (_bodegas.contains(val.bodega)) _selectedBodega = val.bodega;
                            _loteController.text = val.lote ?? '';
                            _vencimientoController.text = val.fechaVencimiento ?? '';
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),

                    // Cantidad + Bodega
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Cantidad', style: AppTheme.sectionLabelStyle),
                              const SizedBox(height: 6),
                              Container(
                                height: 52,
                                decoration: BoxDecoration(
                                  color: AppColors.card,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.inputBorder, width: 1.2),
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _ajustarCantidad(-5),
                                      icon: const Icon(Icons.remove_rounded, size: 20, color: AppColors.primary),
                                    ),
                                    Expanded(
                                      child: TextField(
                                        controller: _cantidadController,
                                        textAlign: TextAlign.center,
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: [FontFeature.tabularFigures()],
                                        ),
                                        decoration: const InputDecoration(
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          contentPadding: EdgeInsets.zero,
                                        ),
                                        onChanged: (v) {
                                          final p = double.tryParse(v.replaceAll(',', '.'));
                                          if (p != null && p >= 0) setState(() => _cantidad = p);
                                        },
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _ajustarCantidad(5),
                                      icon: const Icon(Icons.add_rounded, size: 20, color: AppColors.primary),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Bodega destino', style: AppTheme.sectionLabelStyle),
                              const SizedBox(height: 6),
                              DropdownButtonFormField<String>(
                                value: _bodegas.contains(_selectedBodega)
                                    ? _selectedBodega
                                    : (_bodegas.isNotEmpty ? _bodegas.first : null),
                                isExpanded: true,
                                items: _bodegas
                                    .map((b) => DropdownMenuItem(
                                          value: b,
                                          child: Text(formatBodegaShort(b), overflow: TextOverflow.ellipsis),
                                        ))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setState(() => _selectedBodega = val);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Lote FEFO + Fecha Vencimiento
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _loteController,
                            decoration: const InputDecoration(
                              labelText: 'Lote (FEFO)',
                              hintText: 'Ej. LOT-2611A',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _vencimientoController,
                            readOnly: true,
                            onTap: _pickFechaVencimiento,
                            decoration: const InputDecoration(
                              labelText: 'Vencimiento',
                              hintText: 'YYYY-MM-DD',
                              suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Preview de stock resultante
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.oliveLight,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.successBorder),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Stock resultante',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.success),
                          ),
                          Text(
                            '${formatStockNumber(stockHabia)} → ${formatStockNumber(stockQuedaran)} $unidad',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),

                    ElevatedButton.icon(
                      onPressed: _isLoading ? null : _registrarIngreso,
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.emeraldDark),
                      icon: _isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Icon(Icons.south_rounded),
                      label: Text(_isLoading ? 'Guardando...' : 'Confirmar entrada'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
