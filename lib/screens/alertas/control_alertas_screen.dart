import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/state/agro_data_bus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../models/insumo_model.dart';
import '../../models/sync_transaction_model.dart';
import '../../services/auth_service.dart';
import '../../services/sync_service.dart';
import '../insumos/insumo_detail_screen.dart';
import '../retiros/quick_movement_sheet.dart';

/// Hub unificado de Alertas y Control Operativo (Pestaña 4 - Guía 3.A):
/// Segmento 0: Stock Bajo Mínimo (ordenado por criticidad)
/// Segmento 1: Vencimientos FEFO (vencidos, <30 días, vigentes)
/// Segmento 2: Envíos / Cola de Sincronización Offline-First
class ControlAlertasScreen extends StatefulWidget {
  final VoidCallback? onSynced;

  const ControlAlertasScreen({super.key, this.onSynced});

  @override
  State<ControlAlertasScreen> createState() => _ControlAlertasScreenState();
}

class _ControlAlertasScreenState extends State<ControlAlertasScreen> {
  int _activeSegment = 0; // 0: Stock Bajo, 1: Vencimientos, 2: Envíos
  List<InsumoModel> _lowStock = [];
  List<InsumoModel> _fefoInsumos = [];
  List<SyncTransactionModel> _syncEvents = [];
  bool _isSyncing = false;
  bool _isOnline = true;
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  @override
  void initState() {
    super.initState();
    _activeSegment = AgroDataBus.instance.controlTabSegment.value;
    AgroDataBus.instance.version.addListener(_loadAll);
    AgroDataBus.instance.controlTabSegment.addListener(_onExternalSegmentChange);
    _checkConnectivity();
    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      if (mounted) {
        setState(() => _isOnline = results.any((r) => r != ConnectivityResult.none));
      }
    });
    _loadAll();
  }

  @override
  void dispose() {
    AgroDataBus.instance.version.removeListener(_loadAll);
    AgroDataBus.instance.controlTabSegment.removeListener(_onExternalSegmentChange);
    _connSub?.cancel();
    super.dispose();
  }

  void _onExternalSegmentChange() {
    final target = AgroDataBus.instance.controlTabSegment.value;
    if (mounted && target != _activeSegment) {
      setState(() => _activeSegment = target);
    }
  }

  Future<void> _checkConnectivity() async {
    try {
      final res = await Connectivity().checkConnectivity();
      if (mounted) {
        setState(() => _isOnline = res.any((r) => r != ConnectivityResult.none));
      }
    } catch (_) {}
  }

  Future<void> _loadAll() async {
    final low = await DatabaseHelper.instance.getInsumosBajoStock();
    final fefo = await DatabaseHelper.instance.getInsumosOrdenadosFefo();
    final events = await DatabaseHelper.instance.getHistorialMovimientos();
    if (mounted) {
      setState(() {
        _lowStock = low;
        _fefoInsumos = fefo;
        _syncEvents = events;
      });
    }
  }

  Future<void> _sincronizarAhora() async {
    if (_isSyncing) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSyncing = true);

    final result = await SyncService.instance.sincronizarColaPendiente();
    await SyncService.instance.sincronizarCatalogoDesdeApi();
    await _loadAll();
    widget.onSynced?.call();

    if (mounted) {
      setState(() => _isSyncing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.mensaje),
          backgroundColor: result.success ? AppColors.emeraldDark : AppColors.textPrimary,
        ),
      );
    }
  }

  Future<void> _abrirReposicionRapida(InsumoModel item) async {
    final deficit = (item.stockMinimo - item.stockActual).clamp(5.0, 99999.0);
    final suggested = (deficit + 10).ceilToDouble();
    final tx = await showQuickMovementSheet(
      context,
      initialMode: QuickMovementMode.entrada,
      preselectedInsumo: item,
      suggestedCantidad: suggested,
    );
    if (tx != null && mounted) {
      showMovementSavedFeedback(context, tx);
    }
  }

  String _formatHora(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    final rol = (user?.rol ?? '').toUpperCase();
    final canReceive = rol == 'ADMINISTRADOR' || rol == 'ASISTENTE_BODEGA';

    final expiryAlertCount = _fefoInsumos.where((i) => i.tieneAlertaVencimiento).length;
    final pendingSyncCount = _syncEvents.where((e) => e.syncStatus != 'SINCRONIZADO').length;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            AgroHeader(
              title: 'Control y Alertas',
              subtitle: 'Stock mínimo, vencimientos FEFO y envíos',
              onSyncPillTap: () => setState(() {
                _activeSegment = 2;
                AgroDataBus.instance.controlTabSegment.value = 2;
              }),
            ),

            // Segmented Control 3 vistas
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    _buildSegmentTab(
                      index: 0,
                      label: 'Stock Bajo',
                      count: _lowStock.length,
                      badgeTone: _lowStock.isNotEmpty ? AgroBadgeTone.critical : AgroBadgeTone.optimal,
                    ),
                    _buildSegmentTab(
                      index: 1,
                      label: 'Vencimientos',
                      count: expiryAlertCount,
                      badgeTone: expiryAlertCount > 0 ? AgroBadgeTone.warning : AgroBadgeTone.optimal,
                    ),
                    _buildSegmentTab(
                      index: 2,
                      label: 'Envíos',
                      count: pendingSyncCount,
                      badgeTone: pendingSyncCount > 0 ? AgroBadgeTone.warning : AgroBadgeTone.optimal,
                    ),
                  ],
                ),
              ),
            ),

            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadAll,
                color: AppColors.primary,
                child: _activeSegment == 0
                    ? _buildLowStockList(canReceive)
                    : (_activeSegment == 1 ? _buildExpiryFefoList() : _buildSyncQueueList()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentTab({
    required int index,
    required String label,
    required int count,
    required AgroBadgeTone badgeTone,
  }) {
    final selected = _activeSegment == index;
    final badgeBg = selected
        ? Colors.white.withOpacity(0.22)
        : (badgeTone == AgroBadgeTone.critical
            ? AppColors.errorLight
            : (badgeTone == AgroBadgeTone.warning ? AppColors.warningLight : AppColors.successLight));
    final badgeFg = selected
        ? Colors.white
        : (badgeTone == AgroBadgeTone.critical
            ? AppColors.error
            : (badgeTone == AgroBadgeTone.warning ? AppColors.warning : AppColors.success));

    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _activeSegment = index);
          AgroDataBus.instance.controlTabSegment.value = index;
        },
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.olive,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: badgeFg,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===================== SEGMENTO 0: STOCK BAJO =====================
  Widget _buildLowStockList(bool canReceive) {
    if (_lowStock.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          AgroEmptyState(
            icon: Icons.verified_rounded,
            iconColor: AppColors.success,
            iconBg: AppColors.successLight,
            title: 'Inventario en niveles óptimos',
            subtitle: 'Ningún insumo se encuentra bajo su stock mínimo en este momento.',
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      itemCount: _lowStock.length + 1,
      itemBuilder: (context, index) {
        if (index == _lowStock.length) {
          return Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(Icons.offline_bolt_outlined, size: 18, color: AppColors.textSecondary),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Las alertas de mínimo se calculan localmente en SQLite y funcionan 100% sin señal.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
          );
        }

        final item = _lowStock[index];
        final isCritical = item.stockStatus == StockStatusLevel.critical;
        final deficit = (item.stockMinimo - item.stockActual).clamp(0.0, 999999.0);
        final denom = item.stockMinimo <= 0 ? 1.0 : item.stockMinimo;
        final ratio = (item.stockActual / denom).clamp(0.04, 1.0);
        final barColor = isCritical ? AppColors.errorBar : AppColors.warningAccent;

        return InkWell(
          onTap: () {
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => InsumoDetailScreen(insumo: item)))
                .then((_) => _loadAll());
          },
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          child: Container(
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AgroCategoryIcon(categoria: item.categoria, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.nombre,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${item.codigo} · ${formatBodegaShort(item.bodega)}',
                            style: AppTheme.metadataStyle,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AgroStatusBadge(
                      label: item.stockStatusLabel,
                      tone: isCritical ? AgroBadgeTone.critical : AgroBadgeTone.warning,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Disponible: ${formatStockNumber(item.stockActual)} / Mín: ${formatStockNumber(item.stockMinimo)} ${item.unidadMedida}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          if (deficit > 0)
                            Text(
                              'Déficit de ${formatStockNumber(deficit)} ${item.unidadMedida} para mínimo',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isCritical ? AppColors.error : AppColors.warning,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (canReceive) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 38,
                        child: ElevatedButton.icon(
                          onPressed: () => _abrirReposicionRapida(item),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.emeraldDark,
                            minimumSize: const Size(0, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 17),
                          label: const Text('Reponer'),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ===================== SEGMENTO 1: VENCIMIENTOS FEFO =====================
  Widget _buildExpiryFefoList() {
    if (_fefoInsumos.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          AgroEmptyState(
            icon: Icons.event_available_rounded,
            iconColor: AppColors.success,
            iconBg: AppColors.successLight,
            title: 'Sin insumos con fecha de vencimiento',
            subtitle: 'Asigna lote y vencimiento desde el catálogo para activar alertas automáticas FEFO.',
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      itemCount: _fefoInsumos.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.infoLight.withOpacity(0.6),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.infoBorder),
            ),
            child: const Row(
              children: [
                Icon(Icons.auto_awesome_outlined, size: 18, color: AppColors.info),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ordenado por regla FEFO (First Expired, First Out): prioriza el consumo de los lotes más próximos a vencer.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.info, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          );
        }

        final item = _fefoInsumos[index - 1];
        final tone = item.estaVencido
            ? AgroBadgeTone.critical
            : (item.proximoAVencer ? AgroBadgeTone.warning : AgroBadgeTone.optimal);
        final borderColor = item.estaVencido
            ? AppColors.errorBorder
            : (item.proximoAVencer ? AppColors.warningBorder : AppColors.border);

        return InkWell(
          onTap: () {
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => InsumoDetailScreen(insumo: item)))
                .then((_) => _loadAll());
          },
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: borderColor, width: item.tieneAlertaVencimiento ? 1.2 : 1),
            ),
            child: Row(
              children: [
                AgroCategoryIcon(categoria: item.categoria, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Lote ${item.lote ?? "S/N"} · Vence ${item.fechaVencimientoFormatted ?? "—"}',
                        style: AppTheme.metadataStyle,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${formatBodegaShort(item.bodega)} · Stock: ${formatStockNumber(item.stockActual)} ${item.unidadMedida}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AgroStatusBadge(
                  label: item.expiryBadgeLabel,
                  tone: tone,
                  compact: true,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ===================== SEGMENTO 2: COLA DE ENVÍOS SYNC =====================
  Widget _buildSyncQueueList() {
    final pendientesCount = _syncEvents.where((e) => e.syncStatus == 'PENDIENTE').length;
    final erroresCount = _syncEvents.where((e) => e.syncStatus == 'ERROR').length;
    final enviadosCount = _syncEvents.where((e) => e.syncStatus == 'SINCRONIZADO').length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      children: [
        // Tarjeta de estado de red real + acción de sincronización
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _isOnline ? 'Conexión disponible' : 'Trabajando sin señal',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  AgroStatusBadge(
                    label: _isOnline ? 'Lista para enviar' : 'Modo Offline',
                    tone: _isOnline ? AgroBadgeTone.optimal : AgroBadgeTone.warning,
                    icon: _isOnline ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _buildMiniSyncCounter('Pendientes', pendientesCount, AppColors.warning),
                  const SizedBox(width: 8),
                  _buildMiniSyncCounter('Con error', erroresCount, AppColors.error),
                  const SizedBox(width: 8),
                  _buildMiniSyncCounter('Enviados', enviadosCount, AppColors.success),
                ],
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _isSyncing ? null : _sincronizarAhora,
                icon: _isSyncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded, size: 20),
                label: Text(_isSyncing ? 'Sincronizando...' : 'Sincronizar ahora'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (_syncEvents.isEmpty)
          const AgroEmptyState(
            icon: Icons.cloud_done_outlined,
            iconColor: AppColors.success,
            iconBg: AppColors.successLight,
            title: 'Cola de envíos al día',
            subtitle: 'Todos los movimientos registrados en terreno se encolan aquí automáticamente con respaldo idempotente UUID.',
          )
        else
          ..._syncEvents.map((tx) {
            final isSent = tx.syncStatus == 'SINCRONIZADO';
            final isErr = tx.syncStatus == 'ERROR';
            final sign = tx.isIngreso ? '+' : (tx.isTraspaso ? '' : '-');
            final hora = _formatHora(tx.fechaLocal);

            final String sub;
            if (isSent) {
              sub = tx.isTraspaso
                  ? 'Traspaso interno registrado $hora · ID ${tx.shortUuid}'
                  : 'Confirmado por servidor $hora · ID ${tx.shortUuid}';
            } else if (isErr) {
              sub = '${tx.errorMensaje ?? "Tiempo de espera agotado"} · intento ${tx.intentos}/5';
            } else {
              sub = 'En cola segura SQLite · ID ${tx.shortUuid}';
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                border: Border.all(color: isErr ? AppColors.errorBorder : AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${tx.insumoNombre} · $sign${formatStockNumber(tx.cantidad)} ${tx.unidadMedida}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AgroStatusBadge(
                        label: isSent ? 'Enviado' : (isErr ? 'Error' : 'Pendiente'),
                        tone: isSent
                            ? AgroBadgeTone.optimal
                            : (isErr ? AgroBadgeTone.critical : AgroBadgeTone.warning),
                        compact: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(sub, style: AppTheme.metadataStyle),
                  if (isErr) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              await DatabaseHelper.instance.reintentarTransaccionError(tx.clientUuid);
                              await _sincronizarAhora();
                            },
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Reintentar', style: TextStyle(fontSize: 12.5)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              await DatabaseHelper.instance.descartarTransaccionError(tx.clientUuid);
                              await _loadAll();
                              widget.onSynced?.call();
                            },
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              foregroundColor: AppColors.error,
                              side: const BorderSide(color: AppColors.errorBorder),
                            ),
                            icon: const Icon(Icons.delete_outline_rounded, size: 16),
                            label: const Text('Descartar', style: TextStyle(fontSize: 12.5)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildMiniSyncCounter(String label, int count, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
