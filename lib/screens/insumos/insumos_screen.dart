import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/state/agro_data_bus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../core/widgets/quick_sku_scanner_sheet.dart';
import '../../models/insumo_model.dart';
import '../../services/auth_service.dart';
import '../../services/sync_service.dart';
import '../admin/admin_inventario_crud_screen.dart';
import '../retiros/quick_movement_sheet.dart';
import 'insumo_detail_screen.dart';

/// Pantalla 2: Catálogo Visual de Inventario (Guía Sección 3.C).
/// - Barra superior fija con buscador instantáneo + escáner QR/SKU
/// - Chips horizontales por categoría + toggle rápido de alertas y bodega activa
/// - Tarjetas modulares escaneables con ícono 44x44, presentación, lote FEFO,
///   cantidad en negrita, badge semáforo 3 niveles, barra de progreso y salida rápida en 1 toque.
class InsumosScreen extends StatefulWidget {
  final VoidCallback? onOpenSyncTab;

  const InsumosScreen({super.key, this.onOpenSyncTab});

  @override
  State<InsumosScreen> createState() => _InsumosScreenState();
}

class _InsumosScreenState extends State<InsumosScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<InsumoModel> _allInsumos = [];
  List<InsumoModel> _filteredInsumos = [];
  String _searchQuery = '';
  String _selectedCategory = 'Todos';
  bool _onlyAlerts = false;
  bool _isSyncingRemote = false;

  @override
  void initState() {
    super.initState();
    AgroDataBus.instance.version.addListener(_loadLocalInsumos);
    AgroDataBus.instance.selectedBodega.addListener(_applyFilters);
    _loadInsumos(syncRemote: true);
  }

  @override
  void dispose() {
    AgroDataBus.instance.version.removeListener(_loadLocalInsumos);
    AgroDataBus.instance.selectedBodega.removeListener(_applyFilters);
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLocalInsumos() async {
    final list = await DatabaseHelper.instance.getAllInsumos();
    if (mounted) {
      setState(() {
        _allInsumos = list;
      });
      _applyFilters();
    }
  }

  /// Patrón Cache-Then-Network: pinta SQLite inmediatamente (<30ms) y refresca desde FastAPI en segundo plano.
  Future<void> _loadInsumos({bool syncRemote = false}) async {
    await _loadLocalInsumos();
    if (syncRemote) {
      if (mounted) setState(() => _isSyncingRemote = true);
      await SyncService.instance.sincronizarCatalogoDesdeApi();
      await _loadLocalInsumos();
      if (mounted) setState(() => _isSyncingRemote = false);
    }
  }

  void _applyFilters() {
    final activeBodega = AgroDataBus.instance.selectedBodega.value;
    if (!mounted) return;
    setState(() {
      _filteredInsumos = _allInsumos.where((item) {
        if (activeBodega != 'Todas' && item.bodega != activeBodega) return false;
        if (_selectedCategory != 'Todos' && item.categoria != _selectedCategory) return false;
        if (_onlyAlerts && !item.bajoStock && !item.tieneAlertaVencimiento) return false;
        if (_searchQuery.trim().isNotEmpty) {
          final q = _searchQuery.trim().toLowerCase();
          return item.nombre.toLowerCase().contains(q) ||
              item.codigo.toLowerCase().contains(q) ||
              item.categoria.toLowerCase().contains(q) ||
              (item.lote?.toLowerCase().contains(q) ?? false);
        }
        return true;
      }).toList();
    });
  }

  Future<void> _abrirEscaner() async {
    HapticFeedback.selectionClick();
    final found = await showQuickSkuScannerSheet(context);
    if (found != null && mounted) {
      final tx = await showQuickMovementSheet(
        context,
        initialMode: QuickMovementMode.salida,
        preselectedInsumo: found,
      );
      if (tx != null && mounted) {
        showMovementSavedFeedback(context, tx);
      }
    }
  }

  Future<void> _abrirSalidaRapida(InsumoModel item) async {
    HapticFeedback.selectionClick();
    final tx = await showQuickMovementSheet(
      context,
      initialMode: QuickMovementMode.salida,
      preselectedInsumo: item,
    );
    if (tx != null && mounted) {
      showMovementSavedFeedback(context, tx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = (AuthService.instance.currentUser?.rol ?? '').toUpperCase() == 'ADMINISTRADOR';
    final activeBodega = AgroDataBus.instance.selectedBodega.value;

    const categories = [
      'Todos',
      'Sanitario Animal',
      'Nutrición Animal',
      'Higiene y Sala',
      'Fertilizante',
      'Herbicida',
      'Identificación y SAG',
    ];

    String categoryLabel(String cat) {
      switch (cat) {
        case 'Sanitario Animal':
          return 'Medicamentos Vet.';
        case 'Nutrición Animal':
          return 'Alimentos / Sales';
        case 'Higiene y Sala':
          return 'Higiene Ordeña';
        case 'Identificación y SAG':
          return 'SAG / Repuestos';
        default:
          return cat;
      }
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            AgroHeader(
              title: 'Inventario',
              subtitle: activeBodega == 'Todas'
                  ? '${_filteredInsumos.length} insumos · Todas las bodegas'
                  : '${_filteredInsumos.length} insumos · ${formatBodegaShort(activeBodega)}',
              onSyncPillTap: widget.onOpenSyncTab,
              trailingActions: [
                if (isAdmin)
                  IconButton(
                    tooltip: 'Gestionar Catálogo CRUD',
                    onPressed: () {
                      Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => const AdminInventarioCrudScreen()))
                          .then((_) => _loadLocalInsumos());
                    },
                    icon: const Icon(Icons.edit_note_rounded, color: AppColors.primary, size: 25),
                  ),
              ],
            ),
            if (_isSyncingRemote)
              const LinearProgressIndicator(
                minHeight: 2.5,
                color: AppColors.emerald,
                backgroundColor: AppColors.successLight,
              ),

            // Barra superior fija: Buscador instantáneo + Botón escáner QR/barras
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (val) {
                        _searchQuery = val;
                        _applyFilters();
                      },
                      decoration: InputDecoration(
                        hintText: 'Buscar insumo, SKU o lote...',
                        prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 19),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  _searchQuery = '';
                                  _applyFilters();
                                },
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 50,
                    height: 50,
                    child: Material(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: _abrirEscaner,
                        borderRadius: BorderRadius.circular(12),
                        child: const Tooltip(
                          message: 'Escanear código QR / barras',
                          child: Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 24),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Chips de filtro horizontal por categoría
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: categories.length + 1,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  if (idx == 0) {
                    return AgroFilterChipPill(
                      label: 'Solo alertas',
                      icon: Icons.warning_amber_rounded,
                      selected: _onlyAlerts,
                      selectedColor: AppColors.errorBar,
                      onTap: () {
                        setState(() => _onlyAlerts = !_onlyAlerts);
                        _applyFilters();
                      },
                    );
                  }
                  final cat = categories[idx - 1];
                  return AgroFilterChipPill(
                    label: categoryLabel(cat),
                    selected: _selectedCategory == cat,
                    onTap: () {
                      setState(() => _selectedCategory = cat);
                      _applyFilters();
                    },
                  );
                },
              ),
            ),

            if (activeBodega != 'Todas')
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    AgroStatusBadge(
                      label: 'Filtro: $activeBodega',
                      tone: AgroBadgeTone.info,
                      icon: Icons.warehouse_outlined,
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () => AgroDataBus.instance.setSelectedBodega('Todas'),
                      child: const Text(
                        'Ver todas',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),

            // Lista de tarjetas modulares escaneables
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _loadInsumos(syncRemote: true),
                color: AppColors.primary,
                child: _filteredInsumos.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          AgroEmptyState(
                            icon: Icons.inventory_2_outlined,
                            title: 'Sin insumos para este filtro',
                            subtitle: 'Prueba limpiando el buscador, la categoría o el filtro de bodega activa.',
                            actionLabel: 'Mostrar todo el catálogo',
                            onAction: () {
                              _searchCtrl.clear();
                              _searchQuery = '';
                              _selectedCategory = 'Todos';
                              _onlyAlerts = false;
                              AgroDataBus.instance.setSelectedBodega('Todas');
                              _applyFilters();
                            },
                          ),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
                        itemCount: _filteredInsumos.length,
                        itemBuilder: (context, index) => _buildModularInsumoCard(_filteredInsumos[index]),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModularInsumoCard(InsumoModel item) {
    final stockTone = item.stockStatus == StockStatusLevel.critical
        ? AgroBadgeTone.critical
        : (item.stockStatus == StockStatusLevel.warning ? AgroBadgeTone.warning : AgroBadgeTone.optimal);

    final Color barColor;
    switch (item.stockStatus) {
      case StockStatusLevel.critical:
        barColor = AppColors.errorBar;
        break;
      case StockStatusLevel.warning:
        barColor = AppColors.warningAccent;
        break;
      case StockStatusLevel.optimal:
        barColor = AppColors.emerald;
        break;
    }

    final metaParts = <String>[
      if (item.presentacion != null && item.presentacion!.isNotEmpty) item.presentacion!,
      item.codigo,
      formatBodegaShort(item.bodega),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(
          color: item.stockStatus == StockStatusLevel.critical || item.estaVencido
              ? AppColors.errorBorder
              : AppColors.border,
          width: item.stockStatus == StockStatusLevel.critical || item.estaVencido ? 1.2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => InsumoDetailScreen(insumo: item)))
              .then((_) => _loadLocalInsumos());
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Estructura de 3 columnas según Guía 3.C: Izquierda Ícono | Centro Detalle | Derecha Stock + Badge
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AgroCategoryIcon(categoria: item.categoria, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.nombre,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.itemTitleStyle,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          metaParts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.metadataStyle,
                        ),
                        if (item.lote != null || item.fechaVencimientoFormatted != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            '${item.lote != null ? "Lote ${item.lote}" : ""}${item.lote != null && item.fechaVencimientoFormatted != null ? " · " : ""}${item.fechaVencimientoFormatted != null ? "Vence ${item.fechaVencimientoFormatted}" : ""}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: item.tieneAlertaVencimiento ? FontWeight.w700 : FontWeight.w500,
                              color: item.estaVencido
                                  ? AppColors.error
                                  : (item.proximoAVencer ? AppColors.warning : AppColors.textMuted),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: formatStockNumber(item.stockActual),
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: item.stockStatus == StockStatusLevel.optimal
                                    ? AppColors.textPrimary
                                    : barColor,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                            TextSpan(
                              text: ' ${item.unidadMedida}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      AgroStatusBadge(
                        label: item.stockStatusLabel,
                        tone: stockTone,
                        compact: true,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Barra sutil de nivel de stock respecto al mínimo
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: item.nivelStockRatio,
                  minHeight: 6,
                  backgroundColor: AppColors.surfaceSubtle,
                  valueColor: AlwaysStoppedAnimation<Color>(barColor),
                ),
              ),
              const SizedBox(height: 8),

              // Pie modular: badges relevantes (DIIO / FEFO / Resguardo) + botón rápido "- Salida"
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Mín. ${formatStockNumber(item.stockMinimo)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (item.requiresDiio)
                          const AgroStatusBadge(
                            label: 'DIIO',
                            tone: AgroBadgeTone.info,
                            icon: Icons.pets_outlined,
                            compact: true,
                          ),
                        if (item.tieneAlertaVencimiento)
                          AgroStatusBadge(
                            label: item.expiryBadgeLabel,
                            tone: item.estaVencido ? AgroBadgeTone.critical : AgroBadgeTone.warning,
                            compact: true,
                          ),
                        if (item.diasResguardoLeche > 0)
                          AgroStatusBadge(
                            label: 'Resg. ${item.diasResguardoLeche}d',
                            tone: AgroBadgeTone.neutral,
                            compact: true,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _abrirSalidaRapida(item),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.oliveLight,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.successBorder),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.north_rounded, size: 14, color: AppColors.primary),
                          SizedBox(width: 4),
                          Text(
                            'Retirar',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
