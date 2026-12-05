import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../models/insumo_model.dart';
import '../../services/auth_service.dart';
import '../../services/sync_service.dart';
import 'admin_ingreso_insumo_screen.dart';

class AdminInventarioCrudScreen extends StatefulWidget {
  final bool onlyLowStockInitial;

  const AdminInventarioCrudScreen({
    super.key,
    this.onlyLowStockInitial = false,
  });

  @override
  State<AdminInventarioCrudScreen> createState() => _AdminInventarioCrudScreenState();
}

class _AdminInventarioCrudScreenState extends State<AdminInventarioCrudScreen> {
  List<InsumoModel> _allInsumos = [];
  List<InsumoModel> _filtered = [];
  List<String> _bodegas = [];
  String _search = '';
  String _selectedBodegaFilter = 'Todas';
  late bool _onlyLowStock;
  bool _showArchived = false;

  @override
  void initState() {
    super.initState();
    _onlyLowStock = widget.onlyLowStockInitial;
    _loadData();
  }

  Future<void> _loadData() async {
    final list = await DatabaseHelper.instance.getAllInsumos(includeInactive: true);
    final bodRows = await DatabaseHelper.instance.getAllBodegas();
    final bodNames = ['Todas', ...bodRows.map((b) => b['nombre'].toString())];

    if (mounted) {
      setState(() {
        _allInsumos = list;
        _bodegas = bodNames.toSet().toList();
        _applyFilter();
      });
    }
  }

  void _applyFilter() {
    setState(() {
      _filtered = _allInsumos.where((item) {
        if (!_showArchived && !item.activo) return false;
        if (_showArchived && item.activo) return false;
        if (_onlyLowStock && !item.bajoStock) return false;
        if (_selectedBodegaFilter != 'Todas' && item.bodega != _selectedBodegaFilter) return false;
        if (_search.isNotEmpty) {
          final q = _search.toLowerCase();
          return item.nombre.toLowerCase().contains(q) ||
              item.codigo.toLowerCase().contains(q) ||
              item.categoria.toLowerCase().contains(q) ||
              (item.lote?.toLowerCase().contains(q) ?? false);
        }
        return true;
      }).toList();
    });
  }

  Future<void> _abrirFormularioProducto({InsumoModel? productoActual}) async {
    final isEdit = productoActual != null;
    final nombreCtrl = TextEditingController(text: productoActual?.nombre ?? '');
    final codigoCtrl = TextEditingController(text: productoActual?.codigo ?? '');
    final presCtrl = TextEditingController(text: productoActual?.presentacion ?? '');
    final loteCtrl = TextEditingController(text: productoActual?.lote ?? '');
    final vencCtrl = TextEditingController(text: productoActual?.fechaVencimiento ?? '');
    final resguardoCtrl = TextEditingController(
      text: productoActual != null && productoActual.diasResguardoLeche > 0
          ? productoActual.diasResguardoLeche.toString()
          : '0',
    );
    final descCtrl = TextEditingController(text: productoActual?.descripcion ?? '');
    final stockActualCtrl = TextEditingController(
      text: productoActual != null ? formatStockNumber(productoActual.stockActual) : '0',
    );
    final stockMinCtrl = TextEditingController(
      text: productoActual != null ? formatStockNumber(productoActual.stockMinimo) : '30',
    );

    const categorias = [
      'Fertilizante',
      'Herbicida',
      'Higiene y Sala',
      'Sanitario Animal',
      'Nutrición Animal',
      'Identificación y SAG',
    ];
    String categoria = productoActual != null && categorias.contains(productoActual.categoria)
        ? productoActual.categoria
        : 'Fertilizante';

    const unidades = ['kg', 'L', 'unidades', 'dosis', 'sacos', 'frascos'];
    String unidad = productoActual != null && unidades.contains(productoActual.unidadMedida)
        ? productoActual.unidadMedida
        : 'kg';

    final bodegasDisponibles = _bodegas.where((b) => b != 'Todas').toList();
    if (bodegasDisponibles.isEmpty) bodegasDisponibles.add('Bodega Central Moncopulli');
    String bodega = productoActual != null && bodegasDisponibles.contains(productoActual.bodega)
        ? productoActual.bodega
        : bodegasDisponibles.first;

    bool requiresDiio = productoActual?.requiresDiio ?? false;

    await showModalBottomSheet(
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
                left: 16,
                right: 16,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.inputBorder,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          isEdit ? 'Editar producto' : 'Crear nuevo producto',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nombreCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del producto *',
                        hintText: 'Ej. Bolos Ruminales de Calcio',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: codigoCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Código SKU',
                              hintText: 'Auto si vacío',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: unidad,
                            decoration: const InputDecoration(labelText: 'Unidad'),
                            items: unidades.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                            onChanged: (v) {
                              if (v != null) setModalState(() => unidad = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: presCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Presentación',
                        hintText: 'Ej. Saco 25 kg, Bidón 20 L, Frasco 500 ml',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: categoria,
                      decoration: const InputDecoration(labelText: 'Categoría'),
                      items: categorias.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                      onChanged: (v) {
                        if (v != null) setModalState(() => categoria = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: bodega,
                      decoration: const InputDecoration(labelText: 'Bodega asignada'),
                      items: bodegasDisponibles.map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
                      onChanged: (v) {
                        if (v != null) setModalState(() => bodega = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: stockActualCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(labelText: isEdit ? 'Stock actual' : 'Stock inicial'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: stockMinCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Stock mínimo'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: loteCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Lote (FEFO)',
                              hintText: 'Ej. LOT-2611A',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: vencCtrl,
                            readOnly: true,
                            onTap: () async {
                              final now = DateTime.now();
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: now.add(const Duration(days: 120)),
                                firstDate: now.subtract(const Duration(days: 365)),
                                lastDate: now.add(const Duration(days: 1825)),
                              );
                              if (picked != null) {
                                final iso =
                                    '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                                setModalState(() => vencCtrl.text = iso);
                              }
                            },
                            decoration: const InputDecoration(
                              labelText: 'Vencimiento',
                              hintText: 'YYYY-MM-DD',
                              suffixIcon: Icon(Icons.calendar_today_outlined, size: 17),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: resguardoCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Días resguardo de leche (0 si no aplica)',
                        hintText: 'Ej. 4 para antibiótico lactancia',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Ficha técnica / Descripción'),
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: AppColors.primary,
                      title: const Text(
                        'Requiere DIIO Obligatorio (Trazabilidad SAG)',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'Bloquea retiros a operarios sin rol sanitario o sin arete DIIO',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: requiresDiio,
                      onChanged: (v) => setModalState(() => requiresDiio = v),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () async {
                        if (nombreCtrl.text.trim().isEmpty) return;
                        final sActual = double.tryParse(stockActualCtrl.text) ?? 0.0;
                        final sMin = double.tryParse(stockMinCtrl.text) ?? 30.0;
                        final diasResg = int.tryParse(resguardoCtrl.text) ?? 0;

                        if (isEdit) {
                          final actualizado = productoActual.copyWith(
                            codigo: codigoCtrl.text.trim().isEmpty || codigoCtrl.text.trim().toUpperCase() == 'AUTO'
                                ? productoActual.codigo
                                : codigoCtrl.text.trim().toUpperCase(),
                            nombre: nombreCtrl.text.trim(),
                            categoria: categoria,
                            descripcion: descCtrl.text.trim(),
                            stockActual: sActual,
                            stockMinimo: sMin,
                            unidadMedida: unidad,
                            requiresDiio: requiresDiio,
                            bodega: bodega,
                            presentacion: presCtrl.text.trim().isEmpty ? null : presCtrl.text.trim(),
                            lote: loteCtrl.text.trim().isEmpty ? null : loteCtrl.text.trim().toUpperCase(),
                            fechaVencimiento: vencCtrl.text.trim().isEmpty ? null : vencCtrl.text.trim(),
                            diasResguardoLeche: diasResg,
                          );
                          await DatabaseHelper.instance.actualizarInsumoLocal(
                            actualizado,
                            motivoAuditoria: 'Actualizaste ${actualizado.nombre}',
                          );
                          final remote = await SyncService.instance.actualizarProductoRemoto(actualizado);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(remote.ok ? 'Producto actualizado y sincronizado.' : remote.message),
                                backgroundColor: remote.ok ? AppColors.emeraldDark : AppColors.warning,
                              ),
                            );
                          }
                        } else {
                          final remote = await SyncService.instance.crearProductoRemoto(
                            codigoSku: codigoCtrl.text,
                            nombre: nombreCtrl.text,
                            categoria: categoria,
                            descripcion: descCtrl.text,
                            stockActual: sActual,
                            stockMinimo: sMin,
                            unidadMedida: unidad,
                            requiresDiio: requiresDiio,
                            bodega: bodega,
                          );
                          final serverModel = remote.ok && remote.data is InsumoModel
                              ? remote.data as InsumoModel
                              : null;

                          // Si el servidor devolvió 409/422 (ej. SKU duplicado), informar sin crear duplicado huérfano
                          if (!remote.ok && remote.statusCode != null && remote.statusCode! >= 400 && remote.statusCode! < 500) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(remote.message), backgroundColor: AppColors.errorBar),
                              );
                            }
                            return;
                          }

                          final creado = await DatabaseHelper.instance.crearInsumoLocal(
                            codigo: serverModel?.codigo ?? codigoCtrl.text,
                            nombre: nombreCtrl.text,
                            categoria: categoria,
                            descripcion: descCtrl.text,
                            stockInicial: sActual,
                            stockMinimo: sMin,
                            unidadMedida: unidad,
                            requiresDiio: requiresDiio,
                            bodega: bodega,
                            presentacion: presCtrl.text,
                            lote: loteCtrl.text,
                            fechaVencimiento: vencCtrl.text,
                            diasResguardoLeche: diasResg,
                            forcedId: serverModel?.id,
                            synced: serverModel != null,
                          );
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  serverModel != null
                                      ? 'Producto creado y sincronizado (${creado.codigo}).'
                                      : remote.message,
                                ),
                                backgroundColor: serverModel != null ? AppColors.emeraldDark : AppColors.warning,
                              ),
                            );
                          }
                        }

                        HapticFeedback.mediumImpact();
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        await _loadData();
                      },
                      child: Text(isEdit ? 'Guardar cambios' : 'Crear producto'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _abrirDialogoAjusteDirecto(InsumoModel item) async {
    double nuevoStock = item.stockActual;
    final ctrl = TextEditingController(text: formatStockNumber(item.stockActual));
    String motivo = 'Conteo físico de inventario';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetRadius)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final diff = nuevoStock - item.stockActual;
            final diffStr = diff >= 0 ? '+${formatStockNumber(diff)}' : formatStockNumber(diff);

            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Ajustar conteo físico: ${item.nombre}',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      SizedBox(
                        width: 54,
                        height: 54,
                        child: OutlinedButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            final n = (nuevoStock - 5).clamp(0.0, 999999.0);
                            setModalState(() {
                              nuevoStock = n;
                              ctrl.text = formatStockNumber(n);
                            });
                          },
                          style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                          child: const Icon(Icons.remove_rounded),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: ctrl,
                          textAlign: TextAlign.center,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                          decoration: InputDecoration(suffixText: ' ${item.unidadMedida}'),
                          onChanged: (v) {
                            final p = double.tryParse(v.replaceAll(',', '.'));
                            if (p != null && p >= 0) setModalState(() => nuevoStock = p);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 54,
                        height: 54,
                        child: OutlinedButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            final n = (nuevoStock + 5).clamp(0.0, 999999.0);
                            setModalState(() {
                              nuevoStock = n;
                              ctrl.text = formatStockNumber(n);
                            });
                          },
                          style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                          child: const Icon(Icons.add_rounded),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.oliveLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.successBorder),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'Había: ${formatStockNumber(item.stockActual)}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Dif: $diffStr',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Quedarán: ${formatStockNumber(nuevoStock)}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: motivo,
                    decoration: const InputDecoration(labelText: 'Motivo de auditoría'),
                    items: const [
                      'Conteo físico de inventario',
                      'Merma o envase dañado',
                      'Corrección de guía de ingreso',
                      'Ajuste administrativo Moncopulli',
                    ].map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => motivo = v);
                    },
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () async {
                      final user = AuthService.instance.currentUser;
                      await DatabaseHelper.instance.ajustarStockDirectoLocal(
                        insumoId: item.id,
                        nuevoStock: nuevoStock,
                        motivo: motivo,
                        usuarioNombre: user?.nombre ?? 'Administrador',
                        rutUsuario: user?.rut ?? '15.111.222-3',
                        encolarSync: true,
                      );
                      HapticFeedback.heavyImpact();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      await SyncService.instance.sincronizarColaPendiente();
                      await _loadData();
                    },
                    child: const Text('Confirmar ajuste'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final lowStockTotal = _allInsumos.where((i) => i.activo && i.bajoStock).length;

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _abrirFormularioProducto(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo producto', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            AgroHeader(
              title: _onlyLowStock ? 'Alertas de stock' : 'Inventario CRUD',
              subtitle: 'Gestión de catálogo, lotes FEFO y existencias',
              onBack: () => Navigator.of(context).pop(),
              trailingActions: [
                IconButton(
                  tooltip: 'Registrar entrada',
                  icon: const Icon(Icons.south_rounded, color: AppColors.primary),
                  onPressed: () {
                    Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const AdminIngresoInsumoScreen()))
                        .then((_) => _loadData());
                  },
                ),
              ],
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                onChanged: (v) {
                  _search = v;
                  _applyFilter();
                },
                decoration: const InputDecoration(
                  hintText: 'Buscar por nombre, SKU, lote o categoría...',
                  prefixIcon: Icon(Icons.search_rounded, color: AppColors.textSecondary),
                ),
              ),
            ),

            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  AgroFilterChipPill(
                    label: 'Bajo mínimo ($lowStockTotal)',
                    selected: _onlyLowStock,
                    selectedColor: AppColors.warningAccent,
                    onTap: () {
                      _onlyLowStock = !_onlyLowStock;
                      _applyFilter();
                    },
                  ),
                  const SizedBox(width: 8),
                  AgroFilterChipPill(
                    label: 'Archivados',
                    selected: _showArchived,
                    selectedColor: AppColors.errorBar,
                    onTap: () {
                      _showArchived = !_showArchived;
                      _applyFilter();
                    },
                  ),
                  const SizedBox(width: 8),
                  Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.inputBorder),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _bodegas.contains(_selectedBodegaFilter) ? _selectedBodegaFilter : 'Todas',
                        items: _bodegas
                            .map((b) => DropdownMenuItem(
                                  value: b,
                                  child: Text(
                                    b == 'Todas' ? 'Todas las bodegas' : b.replaceAll('Bodega ', ''),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            _selectedBodegaFilter = v;
                            _applyFilter();
                          }
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),

            Expanded(
              child: _filtered.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(16),
                      children: const [
                        AgroEmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: 'Sin productos para este filtro',
                          subtitle: 'Ajusta el buscador o crea un nuevo producto con el botón inferior.',
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                      itemCount: _filtered.length,
                      itemBuilder: (context, index) => _buildCrudCard(_filtered[index]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCrudCard(InsumoModel item) {
    final isLow = item.bajoStock;
    final stockTone = item.stockStatus == StockStatusLevel.critical
        ? AgroBadgeTone.critical
        : (isLow ? AgroBadgeTone.warning : AgroBadgeTone.optimal);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(
          color: item.stockStatus == StockStatusLevel.critical
              ? AppColors.errorBorder
              : (isLow ? AppColors.warningBorder : AppColors.border),
          width: isLow ? 1.2 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AgroCategoryIcon(categoria: item.categoria, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.nombre, style: AppTheme.itemTitleStyle),
                    const SizedBox(height: 2),
                    Text(
                      '${item.codigo} · ${formatBodegaShort(item.bodega)}${item.lote != null ? " · Lote ${item.lote}" : ""}',
                      style: AppTheme.metadataStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${formatStockNumber(item.stockActual)} ${item.unidadMedida}',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: isLow ? AppColors.errorBar : AppColors.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 3),
                  AgroStatusBadge(label: item.stockStatusLabel, tone: stockTone, compact: true),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                backgroundColor: AppColors.successLight,
                side: const BorderSide(color: AppColors.successBorder),
                avatar: const Icon(Icons.add_circle_outline, size: 16, color: AppColors.success),
                label: const Text('Ingresar', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.success)),
                onPressed: () {
                  Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => AdminIngresoInsumoScreen(preselectedInsumo: item)))
                      .then((_) => _loadData());
                },
              ),
              ActionChip(
                backgroundColor: AppColors.surfaceSubtle,
                side: const BorderSide(color: AppColors.border),
                avatar: const Icon(Icons.tune_rounded, size: 16, color: AppColors.olive),
                label: const Text('Ajustar', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.olive)),
                onPressed: () => _abrirDialogoAjusteDirecto(item),
              ),
              ActionChip(
                backgroundColor: AppColors.surfaceSubtle,
                side: const BorderSide(color: AppColors.border),
                avatar: const Icon(Icons.edit_outlined, size: 16, color: AppColors.olive),
                label: const Text('Editar', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.olive)),
                onPressed: () => _abrirFormularioProducto(productoActual: item),
              ),
              if (item.activo)
                ActionChip(
                  backgroundColor: AppColors.errorLight,
                  side: const BorderSide(color: AppColors.errorBorder),
                  avatar: const Icon(Icons.archive_outlined, size: 16, color: AppColors.error),
                  label: const Text('Archivar', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.error)),
                  onPressed: () async {
                    await DatabaseHelper.instance.eliminarInsumoLocal(item.id);
                    await SyncService.instance.actualizarProductoRemoto(item.copyWith(activo: false));
                    await _loadData();
                  },
                )
              else
                ActionChip(
                  backgroundColor: AppColors.successLight,
                  side: const BorderSide(color: AppColors.successBorder),
                  avatar: const Icon(Icons.restore_rounded, size: 16, color: AppColors.success),
                  label: const Text('Restaurar', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.success)),
                  onPressed: () async {
                    await DatabaseHelper.instance.restaurarInsumoLocal(item.id);
                    await SyncService.instance.actualizarProductoRemoto(item.copyWith(activo: true));
                    await _loadData();
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
