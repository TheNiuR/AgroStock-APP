import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/state/agro_data_bus.dart';
import '../../services/sync_service.dart';
import '../alertas/control_alertas_screen.dart';
import '../historial/historial_screen.dart';
import '../insumos/insumos_screen.dart';
import 'home_screen.dart';

/// Navegación Principal en 4 Pestañas Ergonométricas (Guía Sección 3.A):
/// 0. Inicio (Dashboard Operativo)
/// 1. Inventario (Catálogo Visual Escaneable)
/// 2. Kardex (Movimientos Cronológicos)
/// 3. Control (Alertas de Stock, Vencimientos FEFO y Envíos Sync)
class MainNavigationScreen extends StatefulWidget {
  final int initialIndex;

  const MainNavigationScreen({super.key, this.initialIndex = 0});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  late int _currentIndex;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _isSyncing = false;
  bool _wasOffline = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 3);
    DatabaseHelper.instance.refreshReactiveCounters();
    _verificarConectividadInicial();
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final isConnected = results.any((r) => r != ConnectivityResult.none);
      if (!isConnected) {
        _wasOffline = true;
        return;
      }
      if (_wasOffline) {
        _wasOffline = false;
        _ejecutarSincronizacion(isRecovery: true);
      }
    });
  }

  Future<void> _verificarConectividadInicial() async {
    try {
      final results = await Connectivity().checkConnectivity();
      if (!mounted) return;
      final isConnected = results.any((r) => r != ConnectivityResult.none);
      if (isConnected) {
        await _ejecutarSincronizacion(isRecovery: false);
      } else {
        _wasOffline = true;
      }
    } catch (_) {}
  }

  Future<void> _ejecutarSincronizacion({bool isRecovery = false}) async {
    if (_isSyncing) return;
    _isSyncing = true;
    try {
      final res = await SyncService.instance.sincronizarColaPendiente();
      await SyncService.instance.sincronizarCatalogoDesdeApi();
      await DatabaseHelper.instance.refreshReactiveCounters(notifyVersion: true);
      if (mounted && res.totalProcesados > 0) {
        final prefix = isRecovery ? 'Conexión recuperada' : 'Sincronización';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$prefix: ${res.mensaje}'),
            backgroundColor: AppColors.emeraldDark,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error durante sincronización automática: $e');
    } finally {
      _isSyncing = false;
    }
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  void _onTabTapped(int index) {
    if (index != _currentIndex) {
      HapticFeedback.selectionClick();
    }
    setState(() => _currentIndex = index);
    DatabaseHelper.instance.refreshReactiveCounters();
  }

  void _openControlSegment(int segment) {
    AgroDataBus.instance.controlTabSegment.value = segment;
    _onTabTapped(3);
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        onTabChange: _onTabTapped,
        onOpenControlSegment: _openControlSegment,
      ),
      InsumosScreen(onOpenSyncTab: () => _openControlSegment(2)),
      HistorialScreen(onOpenSyncTab: () => _openControlSegment(2)),
      ControlAlertasScreen(
        onSynced: () => DatabaseHelper.instance.refreshReactiveCounters(notifyVersion: true),
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(
            top: BorderSide(color: AppColors.border, width: 1),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: ValueListenableBuilder<int>(
              valueListenable: AgroDataBus.instance.activeAlertsCount,
              builder: (context, alertsCount, _) {
                return ValueListenableBuilder<int>(
                  valueListenable: AgroDataBus.instance.pendingSyncCount,
                  builder: (context, pendingCount, __) {
                    final controlBadge = alertsCount + pendingCount;
                    return Row(
                      children: [
                        _buildNavItem(
                          index: 0,
                          icon: Icons.home_outlined,
                          activeIcon: Icons.home_rounded,
                          label: 'Inicio',
                        ),
                        _buildNavItem(
                          index: 1,
                          icon: Icons.inventory_2_outlined,
                          activeIcon: Icons.inventory_2_rounded,
                          label: 'Inventario',
                        ),
                        _buildNavItem(
                          index: 2,
                          icon: Icons.swap_vert_outlined,
                          activeIcon: Icons.swap_vert_rounded,
                          label: 'Kardex',
                        ),
                        _buildNavItem(
                          index: 3,
                          icon: Icons.notifications_none_rounded,
                          activeIcon: Icons.notifications_active_rounded,
                          label: 'Control',
                          badgeCount: controlBadge,
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    int badgeCount = 0,
  }) {
    final isSelected = _currentIndex == index;

    return Expanded(
      child: InkWell(
        onTap: () => _onTabTapped(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.successLight : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Icon(
                    isSelected ? activeIcon : icon,
                    color: isSelected ? AppColors.primary : AppColors.textSecondary,
                    size: 23,
                  ),
                ),
                if (badgeCount > 0)
                  Positioned(
                    top: -2,
                    right: 4,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: AppColors.errorBar,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        badgeCount > 99 ? '99+' : '$badgeCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
