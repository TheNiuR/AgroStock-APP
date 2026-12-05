import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../core/widgets/movement_timeline_card.dart';
import '../../models/insumo_model.dart';
import '../../models/sync_transaction_model.dart';
import '../../services/auth_service.dart';
import '../admin/admin_inventario_crud_screen.dart';
import '../retiros/quick_movement_sheet.dart';
import '../retiros/transferencia_bodega_sheet.dart';

/// Ficha detallada de un insumo con semáforo de stock, lote/FEFO,
/// período de resguardo de leche, acciones rápidas de terreno e historial del producto.
class InsumoDetailScreen extends StatefulWidget {
  final InsumoModel insumo;

  const InsumoDetailScreen({super.key, required this.insumo});

  @override
  State<InsumoDetailScreen> createState() => _InsumoDetailScreenState();
}

class _InsumoDetailScreenState extends State<InsumoDetailScreen> {
  late InsumoModel _insumo;
  List<SyncTransactionModel> _movimientos = [];

  @override
  void initState() {
    super.initState();
    _insumo = widget.insumo;
    _reload();
  }

  Future<void> _reload() async {
    final fresh = await DatabaseHelper.instance.getInsumoById(_insumo.id);
    final movs = await DatabaseHelper.instance.getMovimientosPorInsumo(_insumo.id);
    if (mounted) {
      setState(() {
        if (fresh != null) _insumo = fresh;
        _movimientos = movs;
      });
    }
  }

  Future<void> _abrirMovimiento(QuickMovementMode mode) async {
    HapticFeedback.selectionClick();
    final tx = await showQuickMovementSheet(
      context,
      initialMode: mode,
      preselectedInsumo: _insumo,
    );
    if (tx != null && mounted) {
      showMovementSavedFeedback(context, tx);
      await _reload();
    }
  }

  Future<void> _abrirTraspaso() async {
    HapticFeedback.selectionClick();
    final ok = await showTransferenciaBodegaSheet(context, preselectedInsumo: _insumo);
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ubicación de bodega actualizada.'),
          backgroundColor: AppColors.emeraldDark,
        ),
      );
      await _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final rol = (AuthService.instance.currentUser?.rol ?? '').toUpperCase();
    final isAdmin = rol == 'ADMINISTRADOR';
    final canReceive = isAdmin || rol == 'ASISTENTE_BODEGA';

    final stockTone = _insumo.stockStatus == StockStatusLevel.critical
        ? AgroBadgeTone.critical
        : (_insumo.stockStatus == StockStatusLevel.warning
            ? AgroBadgeTone.warning
            : AgroBadgeTone.optimal);

    final barColor = _insumo.stockStatus == StockStatusLevel.critical
        ? AppColors.errorBar
        : (_insumo.stockStatus == StockStatusLevel.warning
            ? AppColors.warningAccent
            : AppColors.emerald);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            AgroHeader(
              title: 'Ficha del insumo',
              subtitle: '${_insumo.codigo} · ${_insumo.categoria}',
              onBack: () => Navigator.of(context).pop(),
              trailingActions: [
                if (isAdmin)
                  IconButton(
                    tooltip: 'Editar en CRUD',
                    onPressed: () {
                      Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => const AdminInventarioCrudScreen()))
                          .then((_) => _reload());
                    },
                    icon: const Icon(Icons.edit_outlined, color: AppColors.primary),
                  ),
              ],
            ),

            Expanded(
              child: RefreshIndicator(
                onRefresh: _reload,
                color: AppColors.primary,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                  children: [
                    // Tarjeta Hero del Producto y Nivel de Stock
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AgroCategoryIcon(categoria: _insumo.categoria, size: 54),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _insumo.nombre,
                                      style: const TextStyle(
                                        fontSize: 19,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        AgroStatusBadge(
                                          label: _insumo.stockStatusLabel,
                                          tone: stockTone,
                                        ),
                                        if (_insumo.requiresDiio)
                                          const AgroStatusBadge(
                                            label: 'Exige DIIO SAG',
                                            tone: AgroBadgeTone.info,
                                            icon: Icons.pets_outlined,
                                          ),
                                        if (_insumo.tieneAlertaVencimiento)
                                          AgroStatusBadge(
                                            label: _insumo.expiryBadgeLabel,
                                            tone: _insumo.estaVencido
                                                ? AgroBadgeTone.critical
                                                : AgroBadgeTone.warning,
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Panel numérico de existencias
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.background,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Stock disponible',
                                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                        Text(
                                          '${formatStockNumber(_insumo.stockActual)} ${_insumo.unidadMedida}',
                                          style: AppTheme.kpiNumberStyle.copyWith(color: barColor),
                                        ),
                                      ],
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        const Text(
                                          'Stock mínimo',
                                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                        Text(
                                          '${formatStockNumber(_insumo.stockMinimo)} ${_insumo.unidadMedida}',
                                          style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                            fontFeatures: [FontFeature.tabularFigures()],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: _insumo.nivelStockRatio,
                                    minHeight: 8,
                                    backgroundColor: AppColors.border,
                                    valueColor: AlwaysStoppedAnimation<Color>(barColor),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_insumo.descripcion.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              _insumo.descripcion,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: AppColors.textSecondary,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Especificaciones técnicas, FEFO y Resguardo de Leche
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          _specRow(Icons.warehouse_outlined, 'Bodega asignada', _insumo.bodega),
                          if (_insumo.presentacion != null && _insumo.presentacion!.isNotEmpty) ...[
                            const Divider(height: 20),
                            _specRow(Icons.inventory_2_outlined, 'Presentación', _insumo.presentacion!),
                          ],
                          const Divider(height: 20),
                          _specRow(Icons.qr_code_outlined, 'Código SKU', _insumo.codigo),
                          const Divider(height: 20),
                          _specRow(Icons.tag_rounded, 'Lote activo (FEFO)', _insumo.lote ?? 'Sin lote asignado'),
                          const Divider(height: 20),
                          _specRow(
                            Icons.event_outlined,
                            'Vencimiento',
                            _insumo.fechaVencimientoFormatted != null
                                ? '${_insumo.fechaVencimientoFormatted} (${_insumo.expiryBadgeLabel})'
                                : 'No aplica',
                            highlightColor: _insumo.estaVencido
                                ? AppColors.error
                                : (_insumo.proximoAVencer ? AppColors.warning : null),
                          ),
                          if (_insumo.diasResguardoLeche > 0) ...[
                            const Divider(height: 20),
                            _specRow(
                              Icons.medical_information_outlined,
                              'Resguardo de leche',
                              '${_insumo.diasResguardoLeche} días tras aplicación',
                              highlightColor: AppColors.error,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Acciones rápidas en zona cómoda
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _abrirMovimiento(QuickMovementMode.salida),
                            icon: const Icon(Icons.north_rounded, size: 20),
                            label: const Text('Registrar salida'),
                          ),
                        ),
                        if (canReceive) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _abrirMovimiento(QuickMovementMode.entrada),
                              style: ElevatedButton.styleFrom(backgroundColor: AppColors.emeraldDark),
                              icon: const Icon(Icons.south_rounded, size: 20),
                              label: const Text('Ingresar stock'),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (canReceive) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _abrirTraspaso,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                        label: const Text('Traspasar a otra bodega'),
                      ),
                    ],

                    const SizedBox(height: 20),
                    const Text('Últimos movimientos de este insumo', style: AppTheme.sectionLabelStyle),
                    const SizedBox(height: 10),
                    if (_movimientos.isEmpty)
                      const AgroEmptyState(
                        icon: Icons.history_rounded,
                        title: 'Sin movimientos registrados',
                        subtitle: 'Cuando registres salidas, entradas o traspasos de este insumo aparecerán aquí.',
                      )
                    else
                      ..._movimientos.take(5).map((tx) => MovementTimelineCard(tx: tx)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _specRow(IconData icon, String label, String value, {Color? highlightColor}) {
    return Row(
      children: [
        Icon(icon, size: 20, color: highlightColor ?? AppColors.textSecondary),
        const SizedBox(width: 10),
        Text(label, style: const TextStyle(fontSize: 13.5, color: AppColors.textSecondary)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: highlightColor ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
