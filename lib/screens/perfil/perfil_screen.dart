import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/state/agro_data_bus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../services/auth_service.dart';
import '../../services/sync_service.dart';
import '../admin/admin_reportes_screen.dart';
import '../auth/login_screen.dart';

class PerfilScreen extends StatefulWidget {
  const PerfilScreen({super.key});

  @override
  State<PerfilScreen> createState() => _PerfilScreenState();
}

class _PerfilScreenState extends State<PerfilScreen> {
  bool _isSyncing = false;
  bool _isOnline = true;
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  @override
  void initState() {
    super.initState();
    _checkInitialConn();
    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      if (mounted) {
        setState(() => _isOnline = results.any((r) => r != ConnectivityResult.none));
      }
    });
  }

  @override
  void dispose() {
    _connSub?.cancel();
    super.dispose();
  }

  Future<void> _checkInitialConn() async {
    try {
      final results = await Connectivity().checkConnectivity();
      if (mounted) {
        setState(() => _isOnline = results.any((r) => r != ConnectivityResult.none));
      }
    } catch (_) {}
  }

  Future<void> _manualSync() async {
    HapticFeedback.mediumImpact();
    setState(() => _isSyncing = true);

    final res = await SyncService.instance.sincronizarColaPendiente();
    await SyncService.instance.sincronizarCatalogoDesdeApi();

    if (mounted) {
      setState(() => _isSyncing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.mensaje),
          backgroundColor: res.success ? AppColors.emeraldDark : AppColors.textPrimary,
        ),
      );
    }
  }

  void _logout() {
    HapticFeedback.selectionClick();
    AuthService.instance.logout();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    final isGuest = user?.isGuest ?? true;
    final rutDisplay = isGuest ? 'MODO INVITADO (DEMO)' : (user?.rut ?? '14.821.903-K');
    final nombreDisplay = user?.nombre ?? 'Operario Invitado';
    final isAdmin = (user?.rol ?? '').toUpperCase() == 'ADMINISTRADOR';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            AgroHeader(
              title: 'Mi cuenta',
              subtitle: user?.rol ?? 'Operario de campo',
              onBack: Navigator.of(context).canPop() ? () => Navigator.of(context).pop() : null,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    // Tarjeta de perfil principal
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 76,
                            height: 76,
                            decoration: const BoxDecoration(
                              color: AppColors.successLight,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.person_rounded, size: 42, color: AppColors.primary),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            nombreDisplay,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          AgroStatusBadge(
                            label: user?.rol ?? 'OPERARIO',
                            tone: isAdmin ? AgroBadgeTone.warning : AgroBadgeTone.optimal,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'RUT: $rutDisplay',
                            style: AppTheme.metadataStyle,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Estado de conectividad real + cola pendiente
                    ValueListenableBuilder<int>(
                      valueListenable: AgroDataBus.instance.pendingSyncCount,
                      builder: (context, pending, _) {
                        return Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: _isOnline ? AppColors.successLight : AppColors.warningLight,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  _isOnline ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                                  color: _isOnline ? AppColors.success : AppColors.warning,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Estado de red y sincronización', style: AppTheme.metadataStyle),
                                    Text(
                                      _isOnline ? 'En línea' : 'Modo Offline',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: _isOnline ? AppColors.success : AppColors.warning,
                                      ),
                                    ),
                                    Text(
                                      pending == 0
                                          ? 'Todos los movimientos sincronizados'
                                          : '$pending movimiento${pending > 1 ? "s" : ""} pendiente${pending > 1 ? "s" : ""} en cola local',
                                      style: AppTheme.metadataStyle,
                                    ),
                                  ],
                                ),
                              ),
                              ElevatedButton(
                                onPressed: _isSyncing ? null : _manualSync,
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(0, 42),
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                ),
                                child: _isSyncing
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Text('Sincronizar', style: TextStyle(fontSize: 13)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),

                    if (isAdmin) ...[
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const AdminReportesScreen()),
                          );
                        },
                        icon: const Icon(Icons.admin_panel_settings_outlined, size: 20),
                        label: const Text('Panel de Administración y Auditoría'),
                      ),
                      const SizedBox(height: 12),
                    ],

                    OutlinedButton.icon(
                      onPressed: _logout,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.errorBorder, width: 1.5),
                      ),
                      icon: const Icon(Icons.logout_rounded, size: 20),
                      label: const Text('Cerrar sesión'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
