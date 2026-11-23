import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_colors.dart';
import '../../services/auth_service.dart';
import '../../services/sync_service.dart';
import '../admin/admin_home_screen.dart';
import '../admin/admin_reportes_screen.dart';
import '../insumos/insumos_screen.dart';
import '../perfil/perfil_screen.dart';
import '../sync/sync_queue_screen.dart';
import 'home_screen.dart';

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
    _currentIndex = widget.initialIndex;
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) async {
      final isConnected = results.any((r) => r != ConnectivityResult.none);
      if (!isConnected) {
        _wasOffline = true;
        return;
      }

      if (_isSyncing) return;

      if (_wasOffline) {
        _wasOffline = false;
        _isSyncing = true;
        try {
          final res = await SyncService.instance.sincronizarColaPendiente();
          await SyncService.instance.sincronizarCatalogoDesdeApi();
          if (mounted && res.totalProcesados > 0) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Conexión recuperada: ${res.mensaje}'),
                backgroundColor: AppColors.primary,
              ),
            );
          }
        } catch (e) {
          debugPrint('Error durante sincronización automática: $e');
        } finally {
          _isSyncing = false;
        }
      }
    });
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  void _onTabTapped(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = AuthService.instance.currentUser?.rol.toUpperCase() == 'ADMINISTRADOR';
    final screens = [
      isAdmin ? AdminHomeScreen(onTabChange: _onTabTapped) : HomeScreen(onTabChange: _onTabTapped),
      const InsumosScreen(),
      const SyncQueueScreen(),
      if (isAdmin) const AdminReportesScreen(),
      const PerfilScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(
            top: BorderSide(color: Color(0xFFE2E8F0), width: 1.2),
          ),
          boxShadow: [
            BoxShadow(
              color: Color(0x08000000),
              blurRadius: 8,
              offset: Offset(0, -2),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: SafeArea(
          top: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavItem(0, Icons.home_outlined, Icons.home, 'Inicio'),
              _buildNavItem(1, Icons.eco_outlined, Icons.eco, 'Insumos'),
              _buildNavItem(2, Icons.receipt_long_outlined, Icons.receipt_long, 'Movimientos'),
              if (isAdmin) _buildNavItem(3, Icons.admin_panel_settings_outlined, Icons.admin_panel_settings, 'Admin'),
              _buildNavItem(isAdmin ? 4 : 3, Icons.person_outline, Icons.person, 'Perfil'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData outlineIcon, IconData filledIcon, String label) {
    final isSelected = _currentIndex == index;

    return InkWell(
      onTap: () => _onTabTapped(index),
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE8F5E9) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSelected ? filledIcon : outlineIcon,
              color: isSelected ? AppColors.primary : AppColors.textSecondary,
              size: 24,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                color: isSelected ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
