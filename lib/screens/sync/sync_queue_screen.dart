import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../models/sync_transaction_model.dart';
import '../../services/sync_service.dart';

class SyncQueueScreen extends StatefulWidget {
  const SyncQueueScreen({super.key});

  @override
  State<SyncQueueScreen> createState() => _SyncQueueScreenState();
}

class _SyncQueueScreenState extends State<SyncQueueScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<SyncTransactionModel> _pendientes = [];
  List<SyncTransactionModel> _historial = [];
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final pendientes = await DatabaseHelper.instance.getTransaccionesPendientes();
    final historial = await DatabaseHelper.instance.getHistorialMovimientos();
    if (mounted) {
      setState(() {
        _pendientes = pendientes;
        _historial = historial;
      });
    }
  }

  Future<void> _sincronizar() async {
    setState(() {
      _isSyncing = true;
    });

    final result = await SyncService.instance.sincronizarColaPendiente();
    await _loadData();

    if (mounted) {
      setState(() {
        _isSyncing = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.mensaje),
          backgroundColor: result.success ? AppColors.primary : AppColors.dark,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: const Text(
          'Movimientos y Cola',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: AppColors.dark,
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          tabs: [
            Tab(text: 'Cola de sincronización (${_pendientes.length})'),
            const Tab(text: 'Historial completo'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildQueueView(),
          _buildHistoryView(),
        ],
      ),
    );
  }

  // Vista 1: Cola de sincronización (Imagen 2)
  Widget _buildQueueView() {
    return RefreshIndicator(
      onRefresh: _loadData,
      color: AppColors.primary,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Tus operaciones se guardan de forma segura y se sincronizarán cuando tengas conexión.',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),

            // Tarjeta Resumen con Contador Gigante
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFA5D6A7)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: const Color(0xFFC8E6C9),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.cloud_sync_outlined, size: 36, color: AppColors.primary),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_pendientes.length}',
                          style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                            color: AppColors.dark,
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'OPERACIONES PENDIENTES POR SINCRONIZAR',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textSecondary,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Lista de Retiros Pendientes
            const Text(
              'Retiros pendientes',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.dark,
              ),
            ),
            const SizedBox(height: 10),

            if (_pendientes.isEmpty)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.check_circle_outline, color: AppColors.primary, size: 40),
                    SizedBox(height: 10),
                    Text(
                      'Todas las operaciones están sincronizadas con el servidor.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              )
            else
              ..._pendientes.map((tx) => _buildQueueItem(tx)),

            const SizedBox(height: 24),

            // Botón "Sincronizar ahora"
            SizedBox(
              height: 54,
              child: ElevatedButton.icon(
                onPressed: _isSyncing ? null : _sincronizar,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _isSyncing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.sync, size: 22),
                label: Text(
                  _isSyncing ? 'Sincronizando con FastAPI...' : 'Sincronizar ahora',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQueueItem(SyncTransactionModel tx) {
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
              color: const Color(0xFFF1F5E8),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.eco, color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx.insumoNombre,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  '${tx.cantidad} ${tx.unidadMedida} ${tx.diio != null ? '• DIIO: ${tx.diio}' : ''}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.textMuted),
        ],
      ),
    );
  }

  // Vista 2: Historial completo de retiros (Imagen 6)
  Widget _buildHistoryView() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      itemCount: _historial.length,
      itemBuilder: (context, index) {
        final tx = _historial[index];
        final isCompletado = tx.syncStatus == 'SINCRONIZADO';
        final isError = tx.syncStatus == 'ERROR';

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isError ? AppColors.error : AppColors.border,
              width: isError ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tx.insumoNombre,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    '${tx.cantidad} ${tx.unidadMedida}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                tx.observacion.isNotEmpty ? tx.observacion : 'Sin observaciones',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              if (isError && tx.errorMensaje != null && tx.errorMensaje!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Rechazo servidor: ${tx.errorMensaje}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.error,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tx.fechaLocal.split('T').first,
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isCompletado
                          ? AppColors.successLight
                          : isError
                              ? const Color(0xFFFEE2E2)
                              : AppColors.offlineLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      isCompletado
                          ? 'Completado'
                          : isError
                              ? 'Rechazado'
                              : 'Pendiente',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: isCompletado
                            ? AppColors.success
                            : isError
                                ? AppColors.error
                                : const Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
