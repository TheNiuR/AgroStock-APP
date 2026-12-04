import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/api_constants.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../models/insumo_model.dart';
import '../../services/auth_service.dart';
import '../../services/sync_service.dart';
import 'admin_ingreso_insumo_screen.dart';
import 'admin_inventario_crud_screen.dart';

class AdminReportesScreen extends StatefulWidget {
  final String initialTab;

  const AdminReportesScreen({super.key, this.initialTab = 'Usuarios'});

  @override
  State<AdminReportesScreen> createState() => _AdminReportesScreenState();
}

class _AdminReportesScreenState extends State<AdminReportesScreen> {
  late String _activeTab;
  bool _loading = true;
  List<Map<String, dynamic>> _pendientesAprobacion = [];
  List<Map<String, dynamic>> _usuarios = [];
  List<InsumoModel> _insumos = [];
  List<Map<String, dynamic>> _bodegas = [];
  List<Map<String, dynamic>> _auditoria = [];

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    _loadAdminData();
  }

  Future<void> _loadAdminData() async {
    setState(() => _loading = true);

    final pendientes = await DatabaseHelper.instance.getUsuariosPendientesAprobacion();
    final usuarios = await DatabaseHelper.instance.getAllUsuariosLocales();
    final insumos = await DatabaseHelper.instance.getAllInsumos();
    final bodegas = await DatabaseHelper.instance.getAllBodegas();
    final auditoria = await DatabaseHelper.instance.getAuditoriaReciente(limit: 30);

    if (mounted) {
      setState(() {
        _pendientesAprobacion = pendientes;
        _usuarios = usuarios;
        _insumos = insumos;
        _bodegas = bodegas;
        _auditoria = auditoria;
        _loading = false;
      });
    }
  }

  String _formatHoraRelativa(String? isoDate) {
    if (isoDate == null || isoDate.isEmpty) return 'Hoy';
    try {
      final dt = DateTime.parse(isoDate).toLocal();
      final now = DateTime.now();
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
        return 'Hoy $hh:$mm';
      }
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')} $hh:$mm';
    } catch (_) {
      return 'Reciente';
    }
  }

  ({String label, AgroBadgeTone tone}) _rolBadge(String rol) {
    switch (rol.toUpperCase()) {
      case 'OPERARIO_SANITARIO':
        return (label: 'Sanitario', tone: AgroBadgeTone.info);
      case 'ASISTENTE_BODEGA':
        return (label: 'Bodeguero', tone: AgroBadgeTone.optimal);
      case 'ADMINISTRADOR':
        return (label: 'Administrador', tone: AgroBadgeTone.warning);
      default:
        return (label: 'Operario', tone: AgroBadgeTone.neutral);
    }
  }

  Future<void> _restablecerPinDialog(Map<String, dynamic> u) async {
    final pinCtrl = TextEditingController(text: '123456');
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetRadius)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Restablecer PIN · ${u['nombre']}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              Text('RUT: ${u['rut']} · Rol: ${u['rol']}', style: AppTheme.metadataStyle),
              const SizedBox(height: 14),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: 'Nuevo PIN de 6 dígitos'),
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: () async {
                  if (pinCtrl.text.trim().length != 6) return;
                  await DatabaseHelper.instance.guardarUsuarioLocal(
                    rut: u['rut'].toString(),
                    nombre: u['nombre'].toString(),
                    rol: u['rol'].toString(),
                    pin: pinCtrl.text.trim(),
                    activo: (u['activo'] ?? 1) == 1,
                  );
                  HapticFeedback.mediumImpact();
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  await _loadAdminData();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('PIN restablecido para ${u['nombre']}.'),
                        backgroundColor: AppColors.emeraldDark,
                      ),
                    );
                  }
                },
                child: const Text('Guardar nuevo PIN'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _abrirModalCrearUsuario() async {
    final rutCtrl = TextEditingController();
    final nombreCtrl = TextEditingController();
    final pinCtrl = TextEditingController(text: '123456');
    String rol = 'OPERARIO';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetRadius)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Nuevo usuario autorizado',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: rutCtrl,
                      decoration: const InputDecoration(labelText: 'RUT (Ej: 18.444.555-6)'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nombreCtrl,
                      decoration: const InputDecoration(labelText: 'Nombre completo'),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: rol,
                      decoration: const InputDecoration(labelText: 'Rol'),
                      items: const [
                        DropdownMenuItem(value: 'OPERARIO', child: Text('Operario')),
                        DropdownMenuItem(value: 'OPERARIO_SANITARIO', child: Text('Sanitario (DIIO)')),
                        DropdownMenuItem(value: 'ASISTENTE_BODEGA', child: Text('Bodeguero')),
                        DropdownMenuItem(value: 'ADMINISTRADOR', child: Text('Administrador')),
                      ],
                      onChanged: (v) {
                        if (v != null) setModalState(() => rol = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: pinCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(labelText: 'PIN de 6 dígitos'),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: () async {
                        if (rutCtrl.text.trim().isEmpty || nombreCtrl.text.trim().isEmpty) return;
                        final pinVal = pinCtrl.text.length == 6 ? pinCtrl.text : '123456';
                        final remote = await SyncService.instance.crearUsuarioRemoto(
                          rut: rutCtrl.text,
                          nombre: nombreCtrl.text,
                          rol: rol,
                          pin: pinVal,
                        );
                        await DatabaseHelper.instance.guardarUsuarioLocal(
                          rut: rutCtrl.text,
                          nombre: nombreCtrl.text,
                          rol: rol,
                          pin: pinVal,
                          activo: true,
                        );
                        HapticFeedback.mediumImpact();
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        await _loadAdminData();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(remote.ok ? 'Usuario creado y sincronizado.' : remote.message),
                              backgroundColor: remote.ok ? AppColors.emeraldDark : AppColors.warning,
                            ),
                          );
                        }
                      },
                      child: const Text('Crear usuario'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _abrirModalFormularioBodega({Map<String, dynamic>? bodegaActual}) async {
    final isEdit = bodegaActual != null;
    final nombreCtrl = TextEditingController(text: bodegaActual?['nombre']?.toString() ?? '');
    final sectorCtrl = TextEditingController(text: bodegaActual?['sector']?.toString() ?? '');
    final respCtrl = TextEditingController(
      text: bodegaActual?['responsable']?.toString() ?? 'Administrador General',
    );

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetRadius)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isEdit ? 'Editar bodega' : 'Nueva bodega',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nombreCtrl,
                decoration: const InputDecoration(labelText: 'Nombre de la bodega *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: sectorCtrl,
                decoration: const InputDecoration(labelText: 'Sector / Ubicación en el predio *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: respCtrl,
                decoration: const InputDecoration(labelText: 'Responsable asignado'),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: () async {
                  if (nombreCtrl.text.trim().isEmpty) return;
                  if (isEdit) {
                    await DatabaseHelper.instance.actualizarBodegaLocal(
                      id: bodegaActual['id'] as int,
                      nombreAntiguo: bodegaActual['nombre'].toString(),
                      nombreNuevo: nombreCtrl.text,
                      sector: sectorCtrl.text.isEmpty ? 'Sector Principal' : sectorCtrl.text,
                      responsable: respCtrl.text,
                    );
                  } else {
                    await DatabaseHelper.instance.crearBodegaLocal(
                      nombre: nombreCtrl.text,
                      sector: sectorCtrl.text.isEmpty ? 'Sector Principal' : sectorCtrl.text,
                      responsable: respCtrl.text,
                    );
                  }
                  HapticFeedback.mediumImpact();
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  await _loadAdminData();
                },
                child: Text(isEdit ? 'Guardar cambios' : 'Crear bodega'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _abrirModalOpcionesCloud() async {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetRadius)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Sincronización Cloud (Railway & Supabase)',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 12),
              ListTile(
                tileColor: AppColors.background,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.border),
                ),
                leading: const Icon(Icons.sync_rounded, color: AppColors.primary),
                title: const Text('Sincronizar cola y catálogo ahora', style: TextStyle(fontWeight: FontWeight.w700)),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final res = await SyncService.instance.sincronizarColaPendiente();
                  await SyncService.instance.sincronizarCatalogoDesdeApi();
                  await _loadAdminData();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(res.mensaje), backgroundColor: AppColors.emeraldDark),
                    );
                  }
                },
              ),
              const SizedBox(height: 10),
              ListTile(
                tileColor: AppColors.background,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.border),
                ),
                leading: const Icon(Icons.storage_outlined, color: AppColors.primary),
                title: const Text('Forzar réplica Railway → Supabase', style: TextStyle(fontWeight: FontWeight.w700)),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final res = await SyncService.instance.postAdminAction(ApiConstants.adminSyncSupabase);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(res.ok ? 'Réplica hacia Supabase completada.' : res.message),
                        backgroundColor: res.ok ? AppColors.emeraldDark : AppColors.warning,
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 10),
              ListTile(
                tileColor: AppColors.errorLight,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.errorBorder),
                ),
                leading: const Icon(Icons.cleaning_services_outlined, color: AppColors.error),
                title: const Text(
                  'Limpiar bases de datos (SQLite + Cloud)',
                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.error),
                ),
                subtitle: const Text(
                  'Elimina movimientos, cola de envíos y auditoría para iniciar pruebas limpias',
                  style: TextStyle(fontSize: 12, color: AppColors.error),
                ),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await DatabaseHelper.instance.limpiarDatosTransaccionalesLocales();
                  final res = await SyncService.instance.postAdminAction(ApiConstants.adminResetTransacciones);
                  await SyncService.instance.sincronizarCatalogoDesdeApi();
                  await _loadAdminData();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          res.ok
                              ? 'Bases de datos local y cloud limpiadas correctamente.'
                              : 'SQLite local limpiada (${res.message}).',
                        ),
                        backgroundColor: res.ok ? AppColors.emeraldDark : AppColors.warning,
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const tabs = ['Usuarios', 'Inventario CRUD', 'Bodegas', 'Auditoría'];

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: _activeTab == 'Usuarios'
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: _abrirModalCrearUsuario,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Nuevo usuario', style: TextStyle(fontWeight: FontWeight.w700)),
            )
          : _activeTab == 'Bodegas'
              ? FloatingActionButton.extended(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  onPressed: () => _abrirModalFormularioBodega(),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Nueva bodega', style: TextStyle(fontWeight: FontWeight.w700)),
                )
              : null,
      body: SafeArea(
        child: Column(
          children: [
            AgroHeader(
              title: 'Administración',
              subtitle: 'Panel exclusivo de Administrador',
              onBack: Navigator.of(context).canPop() ? () => Navigator.of(context).pop() : null,
              trailingActions: [
                IconButton(
                  tooltip: 'Sincronización Cloud',
                  onPressed: _abrirModalOpcionesCloud,
                  icon: const Icon(Icons.cloud_sync_outlined, color: AppColors.primary),
                ),
              ],
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: tabs.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final t = tabs[idx];
                    return AgroFilterChipPill(
                      label: t,
                      selected: _activeTab == t,
                      onTap: () => setState(() => _activeTab = t),
                    );
                  },
                ),
              ),
            ),

            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                  : RefreshIndicator(
                      onRefresh: _loadAdminData,
                      color: AppColors.primary,
                      child: _buildActiveSection(),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveSection() {
    switch (_activeTab) {
      case 'Usuarios':
        return _buildUsuariosSection();
      case 'Inventario CRUD':
        return _buildInventarioOverviewSection();
      case 'Bodegas':
        return _buildBodegasSection();
      case 'Auditoría':
        return _buildAuditoriaSection();
      default:
        return _buildUsuariosSection();
    }
  }

  Widget _buildUsuariosSection() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 90),
      children: [
        ..._pendientesAprobacion.map((p) {
          final rut = p['rut']?.toString() ?? '22.222.222-2';
          final nombre = p['nombre']?.toString() ?? 'Solicitud de cuenta';
          final rol = p['rol']?.toString() ?? 'OPERARIO';

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.warningLight,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppColors.warningBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Solicitud de cuenta pendiente',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.warning),
                ),
                const SizedBox(height: 4),
                Text(
                  '$rut · $nombre ($rol)',
                  style: const TextStyle(fontSize: 13, color: AppColors.warning),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: ElevatedButton(
                          onPressed: () async {
                            if (AuthService.instance.hasRemoteSession) {
                              await SyncService.instance.resolverAprobacionUsuarioRemota(
                                idUsuarioOIdentificador: rut,
                                aprobar: true,
                              );
                            }
                            await DatabaseHelper.instance.resolverAprobacionUsuario(rut: rut, aprobar: true);
                            await _loadAdminData();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Cuenta $rut aprobada y activada.'),
                                  backgroundColor: AppColors.emeraldDark,
                                ),
                              );
                            }
                          },
                          child: const Text('Aprobar'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: OutlinedButton(
                          onPressed: () async {
                            if (AuthService.instance.hasRemoteSession) {
                              await SyncService.instance.resolverAprobacionUsuarioRemota(
                                idUsuarioOIdentificador: rut,
                                aprobar: false,
                              );
                            }
                            await DatabaseHelper.instance.resolverAprobacionUsuario(rut: rut, aprobar: false);
                            await _loadAdminData();
                          },
                          child: const Text('Rechazar'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),

        ..._usuarios.map((u) {
          final rut = u['rut']?.toString() ?? '';
          final nombre = u['nombre']?.toString() ?? '';
          final rol = u['rol']?.toString() ?? 'OPERARIO';
          final isActivo = (u['activo'] ?? 1) == 1;
          final badge = _rolBadge(rol);

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(nombre, style: AppTheme.itemTitleStyle),
                    ),
                    Switch(
                      value: isActivo,
                      activeColor: AppColors.primary,
                      onChanged: (v) async {
                        HapticFeedback.selectionClick();
                        await DatabaseHelper.instance.guardarUsuarioLocal(
                          rut: rut,
                          nombre: nombre,
                          rol: rol,
                          activo: v,
                        );
                        await _loadAdminData();
                      },
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(rut, style: AppTheme.metadataStyle),
                    AgroStatusBadge(label: badge.label, tone: badge.tone, compact: true),
                  ],
                ),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () => _restablecerPinDialog(u),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'Restablecer PIN',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildInventarioOverviewSection() {
    final lowCount = _insumos.where((i) => i.bajoStock).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
      children: [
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
                  Text('${_insumos.length} productos activos', style: AppTheme.itemTitleStyle),
                  AgroStatusBadge(
                    label: '$lowCount bajo mínimo',
                    tone: lowCount > 0 ? AgroBadgeTone.warning : AgroBadgeTone.optimal,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Gestiona SKU, presentaciones, lotes FEFO, vencimientos, resguardo de leche y conteos físicos.',
                style: AppTheme.metadataStyle,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => const AdminInventarioCrudScreen()))
                            .then((_) => _loadAdminData());
                      },
                      icon: const Icon(Icons.edit_note_rounded, size: 20),
                      label: const Text('Gestor CRUD'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => const AdminIngresoInsumoScreen()))
                            .then((_) => _loadAdminData());
                      },
                      icon: const Icon(Icons.south_rounded, size: 18),
                      label: const Text('Ingresar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        ..._insumos.map((item) {
          final isLow = item.bajoStock;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                AgroCategoryIcon(categoria: item.categoria, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.nombre, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                      Text(
                        '${item.codigo} · ${item.bodega.replaceAll("Bodega ", "")} · mín. ${formatStockNumber(item.stockMinimo)}',
                        style: AppTheme.metadataStyle,
                      ),
                    ],
                  ),
                ),
                Text(
                  '${formatStockNumber(item.stockActual)} ${item.unidadMedida}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: isLow ? AppColors.errorBar : AppColors.primary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildBodegasSection() {
    final mapCount = <String, int>{};
    for (var i in _insumos) {
      mapCount[i.bodega] = (mapCount[i.bodega] ?? 0) + 1;
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 90),
      itemCount: _bodegas.length,
      itemBuilder: (context, index) {
        final b = _bodegas[index];
        final nombre = b['nombre'].toString();
        final count = mapCount[nombre] ?? 0;

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.oliveLight,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.warehouse_outlined, color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(nombre, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('${b['sector']} · $count productos', style: AppTheme.metadataStyle),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined, color: AppColors.primary),
                onPressed: () => _abrirModalFormularioBodega(bodegaActual: b),
              ),
              if (_bodegas.length > 1)
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
                  onPressed: () async {
                    await DatabaseHelper.instance.eliminarBodegaLocal(b['id'] as int, nombre);
                    await _loadAdminData();
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAuditoriaSection() {
    if (_auditoria.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          AgroEmptyState(
            icon: Icons.fact_check_outlined,
            title: 'Sin eventos de auditoría',
            subtitle: 'Las operaciones administrativas, ingresos, traspasos y ajustes quedarán auditados aquí.',
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
      itemCount: _auditoria.length,
      itemBuilder: (context, index) {
        final a = _auditoria[index];
        final titulo = (a['titulo'] ?? 'Operación registrada').toString();
        final usuario = (a['usuario'] ?? 'Administrador').toString();
        final hora = _formatHoraRelativa(a['fecha']?.toString());
        final detalle = (a['detalle'] ?? '').toString();

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.successLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.check_rounded, color: AppColors.success, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('$usuario · $hora', style: AppTheme.metadataStyle),
                    if (detalle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(detalle, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
