import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/state/agro_data_bus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../core/widgets/movement_timeline_card.dart';
import '../../models/insumo_model.dart';
import '../../models/sync_transaction_model.dart';
import '../../services/auth_service.dart';
import '../admin/admin_ingreso_insumo_screen.dart';
import '../alertas/control_alertas_screen.dart';
import '../animales/ficha_animal_screen.dart';
import '../retiros/transferencia_bodega_sheet.dart';

/// Pantalla 3: Dashboard Operativo AgroStock Field.
class HomeScreen extends StatefulWidget {
  final Function(int) onTabChange;
  final Function(int)? onOpenControlSegment;
  final void Function(String mode)? onOpenKardexMode;
  final VoidCallback? onOpenStockLowFilter;

  const HomeScreen({
    super.key,
    required this.onTabChange,
    this.onOpenControlSegment,
    this.onOpenKardexMode,
    this.onOpenStockLowFilter,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<InsumoModel> _allInsumos = [];
  List<String> _bodegas = ['Todas'];
  List<SyncTransactionModel> _allHistory = [];
  List<Map<String, dynamic>> _animalesResguardo = [];
  int _pendingCount = 0;

  @override
  void initState() {
    super.initState();
    AgroDataBus.instance.version.addListener(_loadData);
    AgroDataBus.instance.selectedBodega.addListener(_onBodegaChanged);
    _loadData();
  }

  @override
  void dispose() {
    AgroDataBus.instance.version.removeListener(_loadData);
    AgroDataBus.instance.selectedBodega.removeListener(_onBodegaChanged);
    super.dispose();
  }

  void _onBodegaChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadData() async {
    final insumos = await DatabaseHelper.instance.getAllInsumos();
    final bodRows = await DatabaseHelper.instance.getAllBodegas();
    final history = await DatabaseHelper.instance.getHistorialMovimientos();
    final pending = await DatabaseHelper.instance.countTransaccionesPendientes();
    final resguardos = await DatabaseHelper.instance.getAnimalesEnResguardoLeche();

    final bodList = ['Todas', ...bodRows.map((b) => b['nombre'].toString())];

    if (mounted) {
      setState(() {
        _allInsumos = insumos;
        _bodegas = bodList.toSet().toList();
        _allHistory = history;
        _pendingCount = pending;
        _animalesResguardo = resguardos;
      });
    }
  }

  String _formatRoleLabel(String? rol) {
    switch ((rol ?? '').toUpperCase()) {
      case 'ADMINISTRADOR':
        return 'Administrador';
      case 'ASISTENTE_BODEGA':
        return 'Bodeguero';
      case 'OPERARIO_SANITARIO':
        return 'Sanitario';
      default:
        return 'Operario';
    }
  }

  Future<void> _openBodegaSelector() async {
    HapticFeedback.selectionClick();
    final current = AgroDataBus.instance.selectedBodega.value;
    final bodegasCount = (_bodegas.length - 1).clamp(0, 999);

    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetRadius)),
      ),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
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
                const SizedBox(height: 12),
                const Text(
                  'Seleccionar bodega activa',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Filtra indicadores de stock e informes por ubicación.',
                  style: AppTheme.metadataStyle,
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _bodegas.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final b = _bodegas[idx];
                      final isSel = b == current;
                      final count = b == 'Todas'
                          ? _allInsumos.length
                          : _allInsumos.where((i) => i.bodega == b).length;
                      return InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(ctx).pop(b);
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: isSel ? AppColors.oliveLight : AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSel ? AppColors.primary : AppColors.border,
                              width: isSel ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                b == 'Todas' ? Icons.domain_rounded : Icons.warehouse_outlined,
                                color: isSel ? AppColors.primary : AppColors.textSecondary,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  b == 'Todas' ? 'Todas ($bodegasCount bodegas)' : b,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: isSel ? FontWeight.w700 : FontWeight.w600,
                                    color: isSel ? AppColors.primary : AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                '$count ítems',
                                style: AppTheme.monoStyle.copyWith(
                                  fontSize: 12.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selected != null) {
      AgroDataBus.instance.setSelectedBodega(selected);
    }
  }

  void _openColaOffline() {
    HapticFeedback.selectionClick();
    AgroDataBus.instance.controlTabSegment.value = 2;
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => ControlAlertasScreen(
              onSynced: () => DatabaseHelper.instance.refreshReactiveCounters(notifyVersion: true),
            ),
          ),
        )
        .then((_) => _loadData());
  }

  Future<void> _openTransferSheet() async {
    HapticFeedback.selectionClick();
    final ok = await showTransferenciaBodegaSheet(context);
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Traspaso entre bodegas registrado correctamente.'),
          backgroundColor: AppColors.emeraldDark,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    final rol = (user?.rol ?? 'OPERARIO').toUpperCase();
    final isAdmin = rol == 'ADMINISTRADOR';
    final canReceive = isAdmin || rol == 'ASISTENTE_BODEGA';
    final roleLabel = _formatRoleLabel(rol);
    final nombreUsuario = (user?.nombre ?? roleLabel).split('·').first.trim();

    final activeBodega = AgroDataBus.instance.selectedBodega.value;
    final bodegasCount = (_bodegas.length - 1).clamp(0, 999);
    final scopedInsumos = activeBodega == 'Todas'
        ? _allInsumos
        : _allInsumos.where((i) => i.bodega == activeBodega).toList();

    final lowStockCount = scopedInsumos.where((i) => i.bajoStock).length;
    final criticalStockCount = scopedInsumos.where((i) => i.stockStatus == StockStatusLevel.critical).length;

    final now = DateTime.now();
    final todayMovs = _allHistory.where((tx) {
      try {
        final dt = DateTime.parse(tx.fechaLocal).toLocal();
        return dt.year == now.year && dt.month == now.month && dt.day == now.day;
      } catch (_) {
        return false;
      }
    }).toList();
    final recentActivity = _allHistory.take(4).toList();

    final bodegaSelectorLabel = activeBodega == 'Todas'
        ? 'Todas ($bodegasCount bodegas)'
        : formatBodegaShort(activeBodega);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        onRefresh: _loadData,
        color: AppColors.primary,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            // Saludo por rol + Selector de bodega activa
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                border: Border.all(color: AppColors.border, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Hola, $nombreUsuario',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.screenTitleStyle,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$roleLabel · Agrícola Moncopulli',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.metadataStyle,
                            ),
                          ],
                        ),
                      ),
                      AgroStatusBadge(
                        label: roleLabel,
                        tone: isAdmin ? AgroBadgeTone.optimal : AgroBadgeTone.info,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _openBodegaSelector,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: AppTheme.minTouchHeight),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warehouse_outlined, color: AppColors.primary, size: 19),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              bodegaSelectorLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textSecondary),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Banner condicional de vacas en resguardo
            if (_animalesResguardo.isNotEmpty) ...[
              _buildMilkWithdrawalBanner(),
              const SizedBox(height: 12),
            ],

            // 3 KPI cards clicables
            Row(
              children: [
                Expanded(
                  child: _buildKpiCard(
                    title: 'Bajo mínimo',
                    value: '$lowStockCount',
                    valueColor: criticalStockCount > 0
                        ? AppColors.errorBar
                        : (lowStockCount > 0 ? AppColors.warning : AppColors.success),
                    icon: Icons.trending_down_rounded,
                    onTap: () {
                      if (widget.onOpenStockLowFilter != null) {
                        widget.onOpenStockLowFilter!();
                      } else {
                        widget.onTabChange(2);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildKpiCard(
                    title: 'Movimientos hoy',
                    value: '${todayMovs.length}',
                    valueColor: AppColors.primary,
                    icon: Icons.swap_vert_rounded,
                    onTap: () => widget.onTabChange(3),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildKpiCard(
                    title: 'Cola Offline',
                    value: '$_pendingCount',
                    valueColor: _pendingCount > 0 ? AppColors.warning : AppColors.emerald,
                    icon: Icons.cloud_upload_outlined,
                    onTap: _openColaOffline,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Acciones rápidas respetando RBAC
            const Text('Acciones rápidas', style: AppTheme.sectionLabelStyle),
            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: _buildPrimaryActionCard(
                    title: 'Registrar Salida',
                    subtitle: 'Consumo en terreno',
                    icon: Icons.north_rounded,
                    bgColor: AppColors.outflow,
                    onTap: () {
                      if (widget.onOpenKardexMode != null) {
                        widget.onOpenKardexMode!('SALIDA');
                      } else {
                        widget.onTabChange(1);
                      }
                    },
                  ),
                ),
                if (canReceive) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildPrimaryActionCard(
                      title: 'Registrar Ingreso',
                      subtitle: 'Entrada a bodega',
                      icon: Icons.south_rounded,
                      bgColor: AppColors.emerald,
                      onTap: () {
                        if (widget.onOpenKardexMode != null) {
                          widget.onOpenKardexMode!('INGRESO');
                        } else {
                          widget.onTabChange(1);
                        }
                      },
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: _buildSecondaryActionButton(
                    icon: Icons.pets_outlined,
                    label: 'DIIO / Resguardo',
                    onTap: () {
                      Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => const FichaAnimalScreen()))
                          .then((_) => _loadData());
                    },
                  ),
                ),
                if (canReceive) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildSecondaryActionButton(
                      icon: Icons.swap_horiz_rounded,
                      label: 'Traspaso bodega',
                      onTap: _openTransferSheet,
                    ),
                  ),
                ],
              ],
            ),

            if (canReceive) ...[
              const SizedBox(height: 10),
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const AdminIngresoInsumoScreen()))
                      .then((_) => _loadData());
                },
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 56),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.45), width: 1.2),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.successLight,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(Icons.receipt_long_outlined, color: AppColors.primary),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ingresar Compra con Guía / Factura',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              'Recepción multipunto valorizada en CLP y lotes FEFO',
                              style: AppTheme.metadataStyle,
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.primary),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),

            // Últimos movimientos con enlace Ver todos -> Informes
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Últimos movimientos', style: AppTheme.sectionLabelStyle),
                TextButton(
                  onPressed: () => widget.onTabChange(3),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Ver todos'),
                      SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            if (recentActivity.isEmpty)
              AgroEmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'Sin movimientos registrados',
                subtitle: 'Registra una salida o ingreso rápido en la pestaña Kardex.',
                actionLabel: 'Registrar Salida',
                onAction: () {
                  if (widget.onOpenKardexMode != null) {
                    widget.onOpenKardexMode!('SALIDA');
                  } else {
                    widget.onTabChange(1);
                  }
                },
              )
            else
              ...recentActivity.map((tx) => MovementTimelineCard(tx: tx)),
          ],
        ),
      ),
    );
  }

  Widget _buildMilkWithdrawalBanner() {
    final first = _animalesResguardo.first;
    final count = _animalesResguardo.length;
    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => FichaAnimalScreen(initialDiio: first['diio'].toString()),
          ),
        );
      },
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.errorLight,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(color: AppColors.errorBorder, width: 1.2),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.errorBar,
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(Icons.medical_services_outlined, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    count == 1
                        ? '1 vaca en período de resguardo de leche'
                        : '$count vacas en período de resguardo de leche',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.error,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'DIIO ${first['diio']} · ${first['insumo_nombre']} (${first['dias_restantes']}d restantes)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: AppColors.error),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.error),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required Color valueColor,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: AppColors.border, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 19, color: valueColor),
              const SizedBox(height: 8),
              Text(
                value,
                style: AppTheme.kpiNumberStyle.copyWith(color: valueColor, fontSize: 24),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPrimaryActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Container(
          constraints: const BoxConstraints(minHeight: 84),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.white.withValues(alpha: 0.88),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Container(
          constraints: const BoxConstraints(minHeight: AppTheme.minTouchHeight),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: AppColors.border, width: 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: AppColors.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
