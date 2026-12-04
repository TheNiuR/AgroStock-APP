import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../models/insumo_model.dart';
import '../../services/auth_service.dart';

/// Bottom Sheet de Traspaso entre Bodegas (Guía Sección 3.B).
Future<bool> showTransferenciaBodegaSheet(
  BuildContext context, {
  InsumoModel? preselectedInsumo,
}) async {
  final rol = AuthService.instance.currentUser?.rol.toUpperCase();
  if (rol != 'ADMINISTRADOR' && rol != 'ASISTENTE_BODEGA') {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Solo Administrador o Asistente de Bodega pueden realizar traspasos entre bodegas.'),
      ),
    );
    return false;
  }
  final res = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetRadius)),
    ),
    builder: (_) => _TransferenciaBodegaSheet(preselectedInsumo: preselectedInsumo),
  );
  return res ?? false;
}

class _TransferenciaBodegaSheet extends StatefulWidget {
  final InsumoModel? preselectedInsumo;

  const _TransferenciaBodegaSheet({this.preselectedInsumo});

  @override
  State<_TransferenciaBodegaSheet> createState() => _TransferenciaBodegaSheetState();
}

class _TransferenciaBodegaSheetState extends State<_TransferenciaBodegaSheet> {
  List<InsumoModel> _insumos = [];
  List<String> _bodegas = [];
  InsumoModel? _selectedInsumo;
  String? _bodegaDestino;
  final TextEditingController _obsCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _obsCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final insumos = await DatabaseHelper.instance.getAllInsumos();
    final bods = await DatabaseHelper.instance.getAllBodegas();
    final bodNames = bods.map((b) => b['nombre'].toString()).toList();

    InsumoModel? sel;
    if (widget.preselectedInsumo != null) {
      sel = insumos.firstWhere(
        (i) => i.id == widget.preselectedInsumo!.id,
        orElse: () => widget.preselectedInsumo!,
      );
    } else if (insumos.isNotEmpty) {
      sel = insumos.first;
    }

    final destinos = bodNames.where((b) => b != sel?.bodega).toList();
    if (mounted) {
      setState(() {
        _insumos = insumos;
        _bodegas = bodNames;
        _selectedInsumo = sel;
        _bodegaDestino = destinos.isNotEmpty ? destinos.first : null;
      });
    }
  }

  Future<void> _confirmarTraspaso() async {
    if (_selectedInsumo == null || _bodegaDestino == null || _saving) return;
    setState(() => _saving = true);

    final user = AuthService.instance.currentUser;
    await DatabaseHelper.instance.registrarTraspasoBodegaLocal(
      insumo: _selectedInsumo!,
      bodegaDestino: _bodegaDestino!,
      cantidad: _selectedInsumo!.stockActual,
      rutUsuario: user?.rut ?? '15.111.222-3',
      usuarioNombre: user?.nombre ?? 'Operario',
      observacion: _obsCtrl.text.trim(),
    );

    HapticFeedback.heavyImpact();
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final destinos = _bodegas.where((b) => b != _selectedInsumo?.bodega).toList();
    if (_bodegaDestino != null && !destinos.contains(_bodegaDestino)) {
      _bodegaDestino = destinos.isNotEmpty ? destinos.first : null;
    }

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.inputBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Traspaso entre bodegas',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Traslada insumos entre ubicaciones del predio',
                      style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close, color: AppColors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 14),

            const Text('Insumo a trasladar', style: AppTheme.sectionLabelStyle),
            const SizedBox(height: 6),
            DropdownButtonFormField<InsumoModel>(
              value: _selectedInsumo,
              isExpanded: true,
              items: _insumos
                  .map((i) => DropdownMenuItem(
                        value: i,
                        child: Text(
                          '${i.nombre} (${formatStockNumber(i.stockActual)} ${i.unidadMedida})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ))
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    _selectedInsumo = val;
                    final nextDest = _bodegas.where((b) => b != val.bodega).toList();
                    _bodegaDestino = nextDest.isNotEmpty ? nextDest.first : null;
                  });
                }
              },
            ),
            const SizedBox(height: 12),

            if (_selectedInsumo != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.infoLight.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.infoBorder),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warehouse_outlined, color: AppColors.info, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Bodega de origen actual',
                            style: TextStyle(fontSize: 11.5, color: AppColors.info, fontWeight: FontWeight.w600),
                          ),
                          Text(
                            _selectedInsumo!.bodega,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),

            const Text('Bodega de destino', style: AppTheme.sectionLabelStyle),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              value: _bodegaDestino,
              isExpanded: true,
              items: destinos
                  .map((b) => DropdownMenuItem(
                        value: b,
                        child: Text(b, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (val) => setState(() => _bodegaDestino = val),
            ),
            const SizedBox(height: 12),

            TextField(
              controller: _obsCtrl,
              decoration: const InputDecoration(
                labelText: 'Motivo u observación (opcional)',
                hintText: 'Ej. Abastecimiento para turno de ordeña tarde',
              ),
            ),
            const SizedBox(height: 18),

            ElevatedButton.icon(
              onPressed: (_selectedInsumo != null && _bodegaDestino != null && !_saving)
                  ? _confirmarTraspaso
                  : null,
              icon: const Icon(Icons.swap_horiz_rounded, size: 22),
              label: Text(_saving ? 'Registrando traspaso...' : 'Confirmar traspaso'),
            ),
          ],
        ),
      ),
    );
  }
}
