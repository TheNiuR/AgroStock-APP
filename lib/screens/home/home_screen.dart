import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../models/sync_transaction_model.dart';
import '../../services/auth_service.dart';
import '../admin/admin_ingreso_insumo_screen.dart';
import '../admin/admin_reportes_screen.dart';
import '../auth/widgets/agrostock_logo.dart';
import '../retiros/registrar_retiro_screen.dart';

class HomeScreen extends StatefulWidget {
  final Function(int) onTabChange;

  const HomeScreen({super.key, required this.onTabChange});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _pendingCount = 0;
  List<SyncTransactionModel> _recentActivity = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final count = await DatabaseHelper.instance.countTransaccionesPendientes();
    final history = await DatabaseHelper.instance.getHistorialMovimientos();
    if (mounted) {
      setState(() {
        _pendingCount = count;
        _recentActivity = history.take(3).toList();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    final userName = user?.nombre.split(' ').first ?? 'Usuario';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadData,
          color: AppColors.primary,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Logotipo Centrado
                const Center(child: AgroStockLogo(height: 70)),
                const SizedBox(height: 12),

                // Saludo y Subtítulo
                Text(
                  'Hola, $userName',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: AppColors.dark,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Gestión simple para un campo más productivo',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 20),

                // Banner de Conectividad y Sincronización
                InkWell(
                  onTap: () => widget.onTabChange(2), // Ir a Movimientos / Cola
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: _pendingCount > 0 ? AppColors.offlineLight : const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _pendingCount > 0 ? AppColors.offline.withValues(alpha: 0.4) : const Color(0xFFA5D6A7),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _pendingCount > 0 ? Icons.cloud_queue : Icons.wifi,
                          color: _pendingCount > 0 ? AppColors.offline : AppColors.success,
                          size: 26,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _pendingCount > 0 ? 'Modo Terreno Offline' : 'Conectado',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _pendingCount > 0 ? const Color(0xFF92400E) : AppColors.success,
                                ),
                              ),
                              Text(
                                _pendingCount > 0
                                    ? '$_pendingCount operaciones pendientes por sincronizar'
                                    : 'Sincronizado recientemente',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: _pendingCount > 0 ? AppColors.offline : AppColors.success,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _pendingCount > 0 ? Icons.sync : Icons.check,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right, color: AppColors.textMuted),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Tarjetas Principales según Rol
                final rol = (user?.rol ?? '').toUpperCase();
                final isAdmin = rol == 'ADMINISTRADOR';
                final isAsistente = rol == 'ASISTENTE_BODEGA';

                if (isAdmin || isAsistente) ...[
                  // Acción de Ingreso para Admin / Asistente
                  _buildActionCard(
                    icon: Icons.add_business_outlined,
                    title: 'Recepción de Insumos',
                    subtitle: 'Ingresar mercadería con guía o factura',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AdminIngresoInsumoScreen()),
                      ).then((_) => _loadData());
                    },
                  ),
                  const SizedBox(height: 12),
                ],

                _buildActionCard(
                  icon: Icons.inventory_2_outlined,
                  title: 'Insumos',
                  subtitle: 'Ver catálogo y consultar stock',
                  onTap: () => widget.onTabChange(1),
                ),
                const SizedBox(height: 12),
                _buildActionCard(
                  icon: Icons.shopping_cart_outlined,
                  title: 'Retiros',
                  subtitle: 'Registrar egreso para potrero o ganado',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const RegistrarRetiroScreen()),
                    ).then((_) => _loadData());
                  },
                ),

                if (isAdmin) ...[
                  const SizedBox(height: 12),
                  _buildActionCard(
                    icon: Icons.analytics_outlined,
                    title: 'Control y Auditoría',
                    subtitle: 'Reportes de stock mínimo y bitácora',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AdminReportesScreen()),
                      );
                    },
                  ),
                ],

                const SizedBox(height: 12),
                _buildActionCard(
                  icon: Icons.description_outlined,
                  title: 'Historial',
                  subtitle: 'Movimientos y operaciones locales',
                  onTap: () => widget.onTabChange(2),
                ),
                const SizedBox(height: 24),

                // Actividad Reciente
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Actividad reciente',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.dark,
                      ),
                    ),
                    TextButton(
                      onPressed: () => widget.onTabChange(2),
                      child: const Text(
                        'Ver todo >',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                if (_recentActivity.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Center(
                      child: Text(
                        'Aún no hay retiros registrados localmente.',
                        style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                      ),
                    ),
                  )
                else
                  ..._recentActivity.map((tx) => _buildRecentItem(tx)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x18000000),
              blurRadius: 6,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white, size: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentItem(SyncTransactionModel tx) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.eco, color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${tx.tipoMovimiento == 'RETIRO' ? 'Retiro' : 'Ingreso'}: ${tx.insumoNombre}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  '${tx.cantidad} ${tx.unidadMedida} ${tx.diio != null ? '• DIIO: ${tx.diio}' : ''}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: tx.syncStatus == 'SINCRONIZADO' ? AppColors.successLight : AppColors.offlineLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              tx.syncStatus == 'SINCRONIZADO' ? 'Sincronizado' : 'Pendiente',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: tx.syncStatus == 'SINCRONIZADO' ? AppColors.success : const Color(0xFF92400E),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
