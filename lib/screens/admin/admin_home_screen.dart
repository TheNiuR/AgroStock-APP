import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../models/insumo_model.dart';
import '../../models/sync_transaction_model.dart';
import '../../services/auth_service.dart';
import '../admin/admin_reportes_screen.dart';
import '../retiros/registrar_retiro_screen.dart';

class AdminHomeScreen extends StatefulWidget {
  final ValueChanged<int> onTabChange;

  const AdminHomeScreen({super.key, required this.onTabChange});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  List<InsumoModel> _insumos = const [];
  List<SyncTransactionModel> _recent = const [];
  int _pending = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final db = DatabaseHelper.instance;
    final insumos = await db.getAllInsumos();
    final recent = await db.getRecentTransactions(limit: 5);
    final pending = await db.countPendingTransactions();

    if (!mounted) return;
    setState(() {
      _insumos = insumos;
      _recent = recent;
      _pending = pending;
    });
  }

  Future<void> _openIngreso() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const RegistrarRetiroScreen(initialOperation: 'INGRESO'),
      ),
    );
    _loadData();
  }

  Future<void> _openAdminPanel() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AdminReportesScreen()),
    );
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    final firstName = (user?.nombre ?? 'Administrador').split(' ').first;
    final lowStock = _insumos.where((item) => item.stockActual <= item.stockMinimo).length;
    final totalStock = _insumos.fold<double>(
      0,
      (total, item) => total + item.stockActual,
    );

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _loadData,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hola, $firstName',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: AppColors.dark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Que necesitas hacer hoy?',
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  _roundIcon(Icons.person_outline, () => widget.onTabChange(4)),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'STOCK TOTAL',
                            style: TextStyle(
                              color: Color(0xFFD8EDDA),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Inventario',
                            style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Todas las bodegas',
                            style: TextStyle(color: Color(0xFFD8EDDA), fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      totalStock.toStringAsFixed(0),
                      style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _statusCard(),
              const SizedBox(height: 22),
              const Text(
                'Estado',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _metric('${_insumos.length}', 'Productos', Icons.inventory_2_outlined)),
                  const SizedBox(width: 10),
                  Expanded(child: _metric('3', 'Bodegas', Icons.warehouse_outlined)),
                ],
              ),
              Row(
                children: [
                  Expanded(child: _metric('$lowStock', 'Alertas', Icons.warning_amber_rounded, warning: lowStock > 0)),
                  const SizedBox(width: 10),
                  Expanded(child: _metric('${_recent.length}', 'Movimientos', Icons.swap_horiz_rounded)),
                ],
              ),
              const SizedBox(height: 22),
              const Text(
                'Que quieres hacer?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 62,
                child: ElevatedButton.icon(
                  onPressed: _openIngreso,
                  icon: const Icon(Icons.add_circle_outline, size: 28),
                  label: const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('AGREGAR STOCK', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                  ),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _action('Ver stock', 'Buscar un producto', Icons.inventory_2_outlined, () => widget.onTabChange(1)),
              _action('Bodegas', 'Cambiar de ubicacion', Icons.warehouse_outlined, _openAdminPanel),
              _action('Equipo', 'Usuarios y permisos', Icons.people_outline, _openAdminPanel),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusCard() {
    final synced = _pending == 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: synced ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: synced ? const Color(0xFFA5D6A7) : const Color(0xFFFFCC80)),
      ),
      child: Row(
        children: [
          Icon(
            synced ? Icons.cloud_done_outlined : Icons.cloud_upload_outlined,
            color: synced ? Colors.green.shade700 : Colors.orange.shade800,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              synced ? 'Todo sincronizado' : '$_pending pendientes por enviar',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.textSecondary),
        ],
      ),
    );
  }

  Widget _metric(String value, String label, IconData icon, {bool warning = false}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(icon, color: warning ? Colors.orange.shade800 : AppColors.primary, size: 25),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _action(String title, String subtitle, IconData icon, VoidCallback onTap) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF4E9),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                    const SizedBox(height: 3),
                    Text(subtitle, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _roundIcon(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Ink(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: const Color(0xFFEAF4E9),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(icon, color: AppColors.primary),
      ),
    );
  }
}
