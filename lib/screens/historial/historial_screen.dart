import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/state/agro_data_bus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../core/widgets/movement_timeline_card.dart';
import '../../models/sync_transaction_model.dart';
import '../retiros/quick_movement_sheet.dart';
import '../retiros/retiro_success_screen.dart';

/// Pantalla 3: Historial / Kardex Tipo Línea de Tiempo (Guía Sección 3.E).
/// - Agrupación cronológica inteligente: Hoy, Ayer, Esta semana, Anteriores
/// - Resumen superior de Entradas (↓) vs Salidas (↑)
/// - Tarjetas con dirección visual, centro de costo/DIIO, hora, responsable y stock resultante.
class HistorialScreen extends StatefulWidget {
  final VoidCallback? onOpenSyncTab;

  const HistorialScreen({super.key, this.onOpenSyncTab});

  @override
  State<HistorialScreen> createState() => _HistorialScreenState();
}

class _HistorialScreenState extends State<HistorialScreen> {
  List<SyncTransactionModel> _allMovements = [];
  String _selectedFilter = 'Todos';

  @override
  void initState() {
    super.initState();
    AgroDataBus.instance.version.addListener(_loadMovements);
    _loadMovements();
  }

  @override
  void dispose() {
    AgroDataBus.instance.version.removeListener(_loadMovements);
    super.dispose();
  }

  Future<void> _loadMovements() async {
    final list = await DatabaseHelper.instance.getHistorialMovimientos();
    if (mounted) {
      setState(() => _allMovements = list);
    }
  }

  List<SyncTransactionModel> get _filteredMovements {
    final now = DateTime.now();
    return _allMovements.where((tx) {
      DateTime? dt;
      try {
        dt = DateTime.parse(tx.fechaLocal).toLocal();
      } catch (_) {}

      switch (_selectedFilter) {
        case 'Hoy':
          if (dt == null) return true;
          return dt.year == now.year && dt.month == now.month && dt.day == now.day;
        case '7 días':
          if (dt == null) return true;
          return now.difference(dt).inDays <= 7;
        case 'Entradas':
          return tx.isIngreso;
        case 'Salidas':
          return tx.isSalida;
        case 'Pendientes':
          return tx.syncStatus != 'SINCRONIZADO';
        default:
          return true;
      }
    }).toList();
  }

  String _formatDateGroup(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final target = DateTime(dt.year, dt.month, dt.day);
      final diff = today.difference(target).inDays;

      final dd = dt.day.toString().padLeft(2, '0');
      final mm = dt.month.toString().padLeft(2, '0');
      if (diff == 0) return 'Hoy · $dd-$mm-${dt.year}';
      if (diff == 1) return 'Ayer · $dd-$mm-${dt.year}';
      if (diff <= 7) return 'Esta semana · $dd-$mm-${dt.year}';
      return '$dd-$mm-${dt.year}';
    } catch (_) {
      return 'Movimientos recientes';
    }
  }

  Future<void> _registrarMovimientoRapido() async {
    HapticFeedback.selectionClick();
    final tx = await showQuickMovementSheet(context, initialMode: QuickMovementMode.salida);
    if (tx != null && mounted) {
      showMovementSavedFeedback(context, tx);
    }
  }

  @override
  Widget build(BuildContext context) {
    const filters = ['Todos', 'Hoy', '7 días', 'Entradas', 'Salidas', 'Pendientes'];
    final items = _filteredMovements;

    final entradasCount = items.where((m) => m.isIngreso).length;
    final salidasCount = items.where((m) => m.isSalida).length;
    final traspasosCount = items.where((m) => m.isTraspaso).length;

    final grouped = <String, List<SyncTransactionModel>>{};
    for (final tx in items) {
      final header = _formatDateGroup(tx.fechaLocal);
      grouped.putIfAbsent(header, () => []).add(tx);
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 2,
        onPressed: _registrarMovimientoRapido,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Movimiento',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            AgroHeader(
              title: 'Kardex',
              subtitle: 'Historial cronológico de bodega',
              onSyncPillTap: widget.onOpenSyncTab,
            ),

            // Chips de filtro rápido
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: filters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final f = filters[index];
                    return AgroFilterChipPill(
                      label: f,
                      selected: _selectedFilter == f,
                      onTap: () => setState(() => _selectedFilter = f),
                    );
                  },
                ),
              ),
            ),

            // Barra resumen de dirección (Entradas ↓ vs Salidas ↑)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: _buildSummaryChip(
                      icon: Icons.south_rounded,
                      label: '$entradasCount entradas',
                      bg: AppColors.successLight,
                      fg: AppColors.success,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildSummaryChip(
                      icon: Icons.north_rounded,
                      label: '$salidasCount salidas',
                      bg: AppColors.outflowLight,
                      fg: AppColors.outflow,
                    ),
                  ),
                  if (traspasosCount > 0) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSummaryChip(
                        icon: Icons.swap_horiz_rounded,
                        label: '$traspasosCount trasp.',
                        bg: AppColors.infoLight,
                        fg: AppColors.info,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Línea de tiempo agrupada por fecha
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadMovements,
                color: AppColors.primary,
                child: items.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          AgroEmptyState(
                            icon: Icons.timeline_rounded,
                            title: 'Sin movimientos en «$_selectedFilter»',
                            subtitle: 'Cada entrada, salida o traspaso registrado queda guardado localmente en tu Kardex.',
                            actionLabel: 'Registrar movimiento',
                            onAction: _registrarMovimientoRapido,
                          ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                        children: [
                          for (final entry in grouped.entries) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 8),
                              child: Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    entry.key,
                                    style: AppTheme.sectionLabelStyle,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '(${entry.value.length})',
                                    style: AppTheme.metadataStyle,
                                  ),
                                ],
                              ),
                            ),
                            ...entry.value.map(
                              (tx) => MovementTimelineCard(
                                tx: tx,
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => RetiroSuccessScreen(
                                        transaccion: tx,
                                        stockRestante: tx.stockResultante,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryChip({
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: fg,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
