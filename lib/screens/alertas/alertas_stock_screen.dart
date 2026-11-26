import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../models/insumo_model.dart';
import '../../services/auth_service.dart';
import '../retiros/quick_movement_sheet.dart';

class AlertasStockScreen extends StatefulWidget {
  const AlertasStockScreen({super.key});

  @override
  State<AlertasStockScreen> createState() => _AlertasStockScreenState();
}

class _AlertasStockScreenState extends State<AlertasStockScreen> {
  List<InsumoModel> _lowStockItems = [];
  String _selectedCat = 'Todas';

  @override
  void initState() {
    super.initState();
    _loadAlertas();
  }

  Future<void> _loadAlertas() async {
    final items = await DatabaseHelper.instance.getInsumosBajoStock();
    if (mounted) {
      setState(() => _lowStockItems = items);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rol = (AuthService.instance.currentUser?.rol ?? '').toUpperCase();
    final canReceive = rol == 'ADMINISTRADOR' || rol == 'ASISTENTE_BODEGA';

    final categories = <String>{'Todas', ..._lowStockItems.map((e) => e.categoria)}.toList();
    final filtered = _selectedCat == 'Todas'
        ? _lowStockItems
        : _lowStockItems.where((i) => i.categoria == _selectedCat).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            AgroHeader(
              title: 'Alertas de stock',
              subtitle: 'Insumos bajo el stock mínimo',
              onBack: () => Navigator.of(context).pop(),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final cat = categories[idx];
                    return AgroFilterChipPill(
                      label: cat == 'Todas' ? 'Todas (${_lowStockItems.length})' : cat,
                      selected: _selectedCat == cat,
                      onTap: () => setState(() => _selectedCat = cat),
                    );
                  },
                ),
              ),
            ),

            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadAlertas,
                color: AppColors.primary,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  children: [
                    if (filtered.isEmpty)
                      const AgroEmptyState(
                        icon: Icons.verified_rounded,
                        iconColor: AppColors.success,
                        iconBg: AppColors.successLight,
                        title: 'Sin alertas en esta categoría',
                        subtitle: 'Todos los insumos de esta categoría se encuentran sobre su nivel mínimo.',
                      )
                    else
                      ...filtered.map((item) => _buildAlertCard(item, canReceive)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertCard(InsumoModel item, bool canReceive) {
    final isCritical = item.stockStatus == StockStatusLevel.critical;
    final denom = item.stockMinimo <= 0 ? 1.0 : item.stockMinimo;
    final ratio = (item.stockActual / denom).clamp(0.05, 1.0);
    final barColor = isCritical ? AppColors.errorBar : AppColors.warningAccent;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(
          color: isCritical ? AppColors.errorBorder : AppColors.warningBorder,
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AgroCategoryIcon(categoria: item.categoria, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.nombre, style: AppTheme.itemTitleStyle),
                    Text('${item.codigo} · ${formatBodegaShort(item.bodega)}', style: AppTheme.metadataStyle),
                  ],
                ),
              ),
              AgroStatusBadge(
                label: item.stockStatusLabel,
                tone: isCritical ? AgroBadgeTone.critical : AgroBadgeTone.warning,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: AppColors.surfaceSubtle,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Stock ${formatStockNumber(item.stockActual)} · mín. ${formatStockNumber(item.stockMinimo)} ${item.unidadMedida}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (canReceive) ...[
                const SizedBox(width: 8),
                SizedBox(
                  height: 38,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final tx = await showQuickMovementSheet(
                        context,
                        initialMode: QuickMovementMode.entrada,
                        preselectedInsumo: item,
                        suggestedCantidad: ((item.stockMinimo - item.stockActual) + 10).clamp(5, 9999).ceilToDouble(),
                      );
                      if (tx != null && mounted) {
                        showMovementSavedFeedback(context, tx);
                        await _loadAlertas();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.emeraldDark,
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('Reponer', style: TextStyle(fontSize: 12.5)),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
