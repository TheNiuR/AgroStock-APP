import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/state/agro_data_bus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../core/widgets/movement_timeline_card.dart';
import '../../core/widgets/quick_sku_scanner_sheet.dart';
import '../../models/insumo_model.dart';
import '../../models/sync_transaction_model.dart';
import '../../services/auth_service.dart';
import '../admin/admin_reportes_screen.dart';
import '../animales/ficha_animal_screen.dart';
import '../auth/widgets/agrostock_logo.dart';
import '../insumos/insumo_detail_screen.dart';
import '../perfil/perfil_screen.dart';
import '../retiros/quick_movement_sheet.dart';
import '../retiros/transferencia_bodega_sheet.dart';

/// Pantalla 1: Dashboard Operativo para Bodega de Lechería (Guía Sección 3.B).
/// - Encabezado contextual con selector de bodega activa y estado de sincronización
/// - Grilla 2x2 de KPIs compactos (Stock Bajo, Próximos a Vencer, Movs Hoy, Ítems Activos)
/// - Banner sanitario Herdwatch para animales en período de resguardo de leche
/// - Bloque de Acciones Rápidas (Salida, Entrada, Traspaso, Escanear SKU/DIIO)
/// - Actividad Reciente con línea de tiempo unificada
class HomeScreen extends StatefulWidget {
  final Function(int) onTabChange;
  final Function(int)? onOpenControlSegment;

  const HomeScreen({
    super.key,
    required this.onTabChange,
    this.onOpenControlSegment,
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

  void _openControl(int segment) {
    if (widget.onOpenControlSegment != null) {
      widget.onOpenControlSegment!(segment);
    } else {
      AgroDataBus.instance.controlTabSegment.value = segment;
      widget.onTabChange(3);
    }
  }

  Future<void> _openBodegaSelector() async {
    HapticFeedback.selectionClick();
    final current = AgroDataBus.instance.selectedBodega.value;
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
                  'Filtra los indicadores del dashboard e inventario por ubicación del predio Moncopulli.',
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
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
                                  b == 'Todas' ? 'Todas las bodegas (Moncopulli)' : b,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: isSel ? FontWeight.w700 : FontWeight.w600,
                                    color: isSel ? AppColors.primary : AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                '$count ítems',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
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

  Future<void> _openQuickExit() async {
    HapticFeedback.selectionClick();
    final tx = await showQuickMovementSheet(context, initialMode: QuickMovementMode.salida);
    if (tx != null && mounted) {
      showMovementSavedFeedback(context, tx);
    }
  }

  Future<void> _openQuickEntry(bool canReceive) async {
    HapticFeedback.selectionClick();
    if (!canReceive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Solo roles Bodeguero y Administrador pueden registrar entradas.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }
    final tx = await showQuickMovementSheet(context, initialMode: QuickMovementMode.entrada);
    if (tx != null && mounted) {
      showMovementSavedFeedback(context, tx);
    }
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

  Future<void> _openScanMenu() async {
    HapticFeedback.selectionClick();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetRadius)),
      ),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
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
                const SizedBox(height: 14),
                const Text(
                  'Escanear en terreno',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 12),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: AppColors.border),
                  ),
                  tileColor: AppColors.background,
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.successLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.qr_code_scanner_rounded, color: AppColors.primary),
                  ),
                  title: const Text('Código de insumo (QR / SKU)', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Consulta ficha o registra salida/entrada inmediata'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    final insumo = await showQuickSkuScannerSheet(context);
                    if (insumo != null && mounted) {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => InsumoDetailScreen(insumo: insumo)),
                      );
                    }
                  },
                ),
                const SizedBox(height: 10),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: AppColors.border),
                  ),
                  tileColor: AppColors.background,
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.infoLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.pets_outlined, color: AppColors.info),
                  ),
                  title: const Text('Arete SAG / DIIO (Ficha animal)', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Historial de tratamientos y resguardo de leche'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const FichaAnimalScreen()),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    final rol = (user?.rol ?? 'OPERARIO').toUpperCase();
    final isAdmin = rol == 'ADMINISTRADOR';
    final canReceive = isAdmin || rol == 'ASISTENTE_BODEGA';
    final roleLabel = _formatRoleLabel(rol);
    final firstName = (user?.nombre ?? roleLabel).split(' ').first;

    final activeBodega = AgroDataBus.instance.selectedBodega.value;
    final scopedInsumos = activeBodega == 'Todas'
        ? _allInsumos
        : _allInsumos.where((i) => i.bodega == activeBodega).toList();

    final lowStockCount = scopedInsumos.where((i) => i.bajoStock).length;
    final criticalStockCount = scopedInsumos.where((i) => i.stockStatus == StockStatusLevel.critical).length;
    final expiringCount = scopedInsumos.where((i) => i.tieneAlertaVencimiento).length;
    final expiredCount = scopedInsumos.where((i) => i.estaVencido).length;

    final now = DateTime.now();
    final todayMovs = _allHistory.where((tx) {
      try {
        final dt = DateTime.parse(tx.fechaLocal).toLocal();
        return dt.year == now.year && dt.month == now.month && dt.day == now.day;
      } catch (_) {
        return false;
      }
    }).toList();
    final todayIn = todayMovs.where((m) => m.isIngreso).length;
    final todayOut = todayMovs.where((m) => m.isSalida).length;
    final recentActivity = _allHistory.take(4).toList();

    final bodegaShortLabel = activeBodega == 'Todas'
        ? 'Todas las bodegas · Moncopulli'
        : activeBodega;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // Encabezado Contextual en Verde Bosque (#1B5E20) con selector de bodega activa
          Container(
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const AgroStockLogo(height: 30, showText: false),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Hola, $firstName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                '$roleLabel · Agrícola Moncopulli',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.headerSub,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        AgroNetworkPill(
                          onDarkSurface: true,
                          onTap: () => _openControl(2),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () {
                            Navigator.of(context)
                                .push(MaterialPageRoute(builder: (_) => const PerfilScreen()))
                                .then((_) => _loadData());
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: AppColors.headerBtn,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.person_outline_rounded, color: Colors.white, size: 21),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Selector desplegable contextual de Bodega Activa (Guía 3.B.1)
                    InkWell(
                      onTap: _openBodegaSelector,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white.withOpacity(0.22)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warehouse_outlined, color: AppColors.headerSub, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                bodegaShortLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Cuerpo scrollable del Dashboard
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadData,
              color: AppColors.primary,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  // Banner de Seguridad Lechera (Herdwatch): Animales en resguardo de leche
                  if (_animalesResguardo.isNotEmpty) ...[
                    _buildMilkWithdrawalBanner(),
                    const SizedBox(height: 12),
                  ],

                  // 1. Grilla de KPIs 2x2 Compactos (Guía 3.B.2)
                  Row(
                    children: [
                      Expanded(
                        child: _buildKpiCard(
                          title: 'Stock bajo mínimo',
                          value: '$lowStockCount',
                          valueColor: criticalStockCount > 0
                              ? AppColors.errorBar
                              : (lowStockCount > 0 ? AppColors.warning : AppColors.success),
                          badgeLabel: criticalStockCount > 0
                              ? '$criticalStockCount crítico${criticalStockCount > 1 ? "s" : ""}'
                              : (lowStockCount > 0 ? 'Revisar' : 'Óptimo'),
                          badgeTone: criticalStockCount > 0
                              ? AgroBadgeTone.critical
                              : (lowStockCount > 0 ? AgroBadgeTone.warning : AgroBadgeTone.optimal),
                          icon: Icons.trending_down_rounded,
                          onTap: () => _openControl(0),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildKpiCard(
                          title: 'Próximos a vencer',
                          value: '$expiringCount',
                          valueColor: expiredCount > 0
                              ? AppColors.errorBar
                              : (expiringCount > 0 ? AppColors.warning : AppColors.success),
                          badgeLabel: expiredCount > 0
                              ? '$expiredCount vencido${expiredCount > 1 ? "s" : ""}'
                              : (expiringCount > 0 ? '< 30 días' : 'Vigente'),
                          badgeTone: expiredCount > 0
                              ? AgroBadgeTone.critical
                              : (expiringCount > 0 ? AgroBadgeTone.warning : AgroBadgeTone.optimal),
                          icon: Icons.event_busy_outlined,
                          onTap: () => _openControl(1),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildKpiCard(
                          title: 'Movimientos hoy',
                          value: '${todayMovs.length}',
                          valueColor: AppColors.textPrimary,
                          subtitleRow: '↓ $todayIn ent. · ↑ $todayOut sal.',
                          icon: Icons.swap_vert_rounded,
                          onTap: () => widget.onTabChange(2),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildKpiCard(
                          title: 'Ítems activos',
                          value: '${scopedInsumos.length}',
                          valueColor: AppColors.primary,
                          badgeLabel: _pendingCount > 0 ? '$_pendingCount por enviar' : 'En catálogo',
                          badgeTone: _pendingCount > 0 ? AgroBadgeTone.warning : AgroBadgeTone.neutral,
                          icon: Icons.inventory_2_outlined,
                          onTap: () => _pendingCount > 0 ? _openControl(2) : widget.onTabChange(1),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 2. Bloque de Acciones Rápidas (Guía 3.B.3)
                  const Text('Acciones rápidas', style: AppTheme.sectionLabelStyle),
                  const SizedBox(height: 10),

                  // Botones destacados: - Registrar Salida | + Registrar Entrada
                  Row(
                    children: [
                      Expanded(
                        child: _buildPrimaryActionCard(
                          title: 'Registrar Salida',
                          subtitle: 'Consumo en terreno',
                          icon: Icons.north_rounded,
                          bgColor: AppColors.primary,
                          iconBg: Colors.white.withOpacity(0.18),
                          onTap: _openQuickExit,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildPrimaryActionCard(
                          title: 'Registrar Entrada',
                          subtitle: canReceive ? 'Compra / Recepción' : 'Bodeguero / Admin',
                          icon: Icons.south_rounded,
                          bgColor: canReceive ? AppColors.emeraldDark : AppColors.textSecondary,
                          iconBg: Colors.white.withOpacity(0.18),
                          onTap: () => _openQuickEntry(canReceive),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Accesos secundarios: Traspaso entre Bodegas | Escanear Código / DIIO
                  Row(
                    children: [
                      Expanded(
                        child: _buildSecondaryActionButton(
                          icon: Icons.swap_horiz_rounded,
                          label: 'Traspaso bodegas',
                          onTap: _openTransferSheet,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildSecondaryActionButton(
                          icon: Icons.qr_code_scanner_rounded,
                          label: 'Escanear / DIIO',
                          onTap: _openScanMenu,
                        ),
                      ),
                    ],
                  ),

                  if (isAdmin) ...[
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => const AdminReportesScreen()))
                            .then((_) => _loadData());
                      },
                      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                          border: Border.all(color: AppColors.primary.withOpacity(0.45), width: 1.2),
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
                              child: const Icon(Icons.admin_panel_settings_outlined, color: AppColors.primary),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Administración e Inventario CRUD',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    'Usuarios, aprobaciones, bodegas, catálogo y auditoría',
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

                  const SizedBox(height: 20),

                  // 3. Actividad Reciente (Guía 3.B.4)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Actividad reciente', style: AppTheme.sectionLabelStyle),
                      InkWell(
                        onTap: () => widget.onTabChange(2),
                        borderRadius: BorderRadius.circular(8),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Row(
                            children: [
                              Text(
                                'Ver todo',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.primary),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (recentActivity.isEmpty)
                    AgroEmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'Sin movimientos registrados hoy',
                      subtitle: 'Registra una salida o entrada en menos de 15 segundos con el panel rápido.',
                      actionLabel: 'Registrar salida',
                      onAction: _openQuickExit,
                    )
                  else
                    ...recentActivity.map((tx) => MovementTimelineCard(tx: tx)),
                ],
              ),
            ),
          ),
        ],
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
    String? badgeLabel,
    AgroBadgeTone? badgeTone,
    String? subtitleRow,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, size: 19, color: AppColors.textSecondary),
                if (badgeLabel != null && badgeTone != null)
                  AgroStatusBadge(label: badgeLabel, tone: badgeTone, compact: true),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: AppTheme.kpiNumberStyle.copyWith(color: valueColor),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            if (subtitleRow != null) ...[
              const SizedBox(height: 3),
              Text(
                subtitleRow,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.olive,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPrimaryActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color bgColor,
    required Color iconBg,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Container(
          constraints: const BoxConstraints(minHeight: 88),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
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
                  color: Colors.white.withOpacity(0.86),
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
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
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
