import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../models/sync_transaction_model.dart';
import '../retiros/quick_movement_sheet.dart';

/// Ficha Sanitaria del Animal (DIIO) con detección offline de Período de Resguardo de Leche
/// (inspirada en Herdwatch / AgriWebb para cumplimiento lechero SAG).
class FichaAnimalScreen extends StatefulWidget {
  final String? initialDiio;

  const FichaAnimalScreen({super.key, this.initialDiio});

  @override
  State<FichaAnimalScreen> createState() => _FichaAnimalScreenState();
}

class _FichaAnimalScreenState extends State<FichaAnimalScreen> {
  late final TextEditingController _diioController;
  List<Map<String, dynamic>> _animales = [];
  Map<String, dynamic>? _animalActual;
  List<SyncTransactionModel> _tratamientos = [];
  Map<String, dynamic>? _resguardoActivo;

  @override
  void initState() {
    super.initState();
    _diioController = TextEditingController(text: widget.initialDiio ?? '152 034 871');
    _cargarAnimales();
    _diioController.addListener(_consultarFicha);
  }

  @override
  void dispose() {
    _diioController.dispose();
    super.dispose();
  }

  Future<void> _cargarAnimales() async {
    final list = await DatabaseHelper.instance.getAllAnimales();
    if (mounted) {
      setState(() => _animales = list);
    }
    await _consultarFicha();
  }

  Future<void> _consultarFicha() async {
    final found = await DatabaseHelper.instance.buscarAnimalPorDiio(_diioController.text);
    final movs = await DatabaseHelper.instance.getMovimientosPorDiio(_diioController.text);
    final resguardos = await DatabaseHelper.instance.getAnimalesEnResguardoLeche();
    final digits = DatabaseHelper.instance.normalizeDiioDigits(_diioController.text);

    Map<String, dynamic>? activeHold;
    for (final r in resguardos) {
      if (r['diio_digits'] == digits) {
        activeHold = r;
        break;
      }
    }

    if (mounted) {
      setState(() {
        _animalActual = found;
        _tratamientos = movs;
        _resguardoActivo = activeHold;
      });
    }
  }

  String _formatFechaHora(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      final dd = dt.day.toString().padLeft(2, '0');
      final mm = dt.month.toString().padLeft(2, '0');
      final hh = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      return '$dd-$mm-${dt.year} $hh:$min';
    } catch (_) {
      return iso;
    }
  }

  String _formatFechaCorta(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    return '$dd-$mm-${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final animal = _animalActual;
    final isActive = animal != null && animal['estado'] == 'ACTIVO';
    final displayDiio = DatabaseHelper.instance.formatDiioDisplay(_diioController.text);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            AgroHeader(
              title: 'Ficha del animal',
              subtitle: 'Trazabilidad SAG por arete DIIO',
              onBack: () => Navigator.of(context).pop(),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Buscador de DIIO
                    TextField(
                      controller: _diioController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                      decoration: const InputDecoration(
                        hintText: '152 034 871',
                        prefixIcon: Icon(Icons.qr_code_scanner_rounded, color: AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Chips rápidos de animales del predio
                    SizedBox(
                      height: 38,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _animales.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, idx) {
                          final a = _animales[idx];
                          final formatted = DatabaseHelper.instance.formatDiioDisplay(a['diio'].toString());
                          final isSelected = displayDiio == formatted;
                          return AgroFilterChipPill(
                            label: 'DIIO $formatted',
                            selected: isSelected,
                            onTap: () => _diioController.text = formatted,
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Tarjeta de Identificación del Animal
                    Container(
                      padding: const EdgeInsets.all(16),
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
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: isActive ? AppColors.successLight : AppColors.warningLight,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        Icons.pets_rounded,
                                        color: isActive ? AppColors.success : AppColors.warning,
                                        size: 22,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'DIIO ${displayDiio.isEmpty ? "—" : displayDiio}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 17.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.textPrimary,
                                              fontFeatures: [FontFeature.tabularFigures()],
                                            ),
                                          ),
                                          if (animal != null)
                                            Text(
                                              animal['raza'].toString(),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTheme.metadataStyle,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              AgroStatusBadge(
                                label: animal == null ? 'No registrado' : (isActive ? 'Activo' : 'Inactivo'),
                                tone: animal == null
                                    ? AgroBadgeTone.critical
                                    : (isActive ? AgroBadgeTone.optimal : AgroBadgeTone.warning),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            animal != null
                                ? animal['lote'].toString()
                                : 'Este DIIO no se encuentra en el maestro local del predio Moncopulli.',
                            style: const TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Tarjeta de Estado de Ordeña / Período de Resguardo de Leche (Herdwatch Compliance)
                    if (isActive)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _resguardoActivo != null ? AppColors.errorLight : AppColors.successLight,
                          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                          border: Border.all(
                            color: _resguardoActivo != null ? AppColors.errorBorder : AppColors.successBorder,
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _resguardoActivo != null
                                  ? Icons.warning_amber_rounded
                                  : Icons.verified_outlined,
                              color: _resguardoActivo != null ? AppColors.error : AppColors.success,
                              size: 26,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _resguardoActivo != null
                                        ? 'EN RESGUARDO DE LECHE (${_resguardoActivo!['dias_restantes']}d restantes)'
                                        : 'Apta para estanque de ordeña',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: _resguardoActivo != null ? AppColors.error : AppColors.success,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _resguardoActivo != null
                                        ? 'Tratada con ${_resguardoActivo!['insumo_nombre']}. Liberación estimada: ${_formatFechaCorta(_resguardoActivo!['fin_resguardo'] as DateTime)}.'
                                        : 'Sin tratamientos antibióticos con período de resguardo activo.',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: _resguardoActivo != null ? AppColors.error : AppColors.success,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),

                    // Historial de Tratamientos Aplicados
                    const Text('Insumos sanitarios aplicados', style: AppTheme.sectionLabelStyle),
                    const SizedBox(height: 8),

                    if (_tratamientos.isEmpty)
                      const AgroEmptyState(
                        icon: Icons.vaccines_outlined,
                        title: 'Sin tratamientos registrados',
                        subtitle: 'Cuando apliques fármacos con DIIO a este animal quedarán trazados aquí.',
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          children: [
                            for (int i = 0; i < _tratamientos.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: AppColors.infoLight,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(Icons.vaccines_outlined, color: AppColors.info, size: 19),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _tratamientos[i].insumoNombre,
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${_formatFechaHora(_tratamientos[i].fechaLocal)}${_tratamientos[i].lote != null ? " · Lote ${_tratamientos[i].lote}" : ""}',
                                            style: AppTheme.metadataStyle,
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '${formatStockNumber(_tratamientos[i].cantidad)} ${_tratamientos[i].unidadMedida}',
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textPrimary,
                                        fontFeatures: [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    const SizedBox(height: 20),

                    ElevatedButton.icon(
                      onPressed: isActive
                          ? () async {
                              HapticFeedback.selectionClick();
                              final tx = await showQuickMovementSheet(
                                context,
                                initialMode: QuickMovementMode.salida,
                                preselectedDiio: displayDiio,
                              );
                              if (tx != null && context.mounted) {
                                showMovementSavedFeedback(context, tx);
                                await _consultarFicha();
                              }
                            }
                          : null,
                      icon: const Icon(Icons.vaccines_outlined, size: 20),
                      label: const Text('Registrar tratamiento para este animal'),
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
