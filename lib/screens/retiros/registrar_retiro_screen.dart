import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../models/insumo_model.dart';
import '../../models/sync_transaction_model.dart';
import '../../services/auth_service.dart';
import 'retiro_success_screen.dart';

class RegistrarRetiroScreen extends StatefulWidget {
  final InsumoModel? preselectedInsumo;
  final String initialOperation;

  const RegistrarRetiroScreen({super.key, this.preselectedInsumo, this.initialOperation = 'EGRESO'});

  @override
  State<RegistrarRetiroScreen> createState() => _RegistrarRetiroScreenState();
}

class _RegistrarRetiroScreenState extends State<RegistrarRetiroScreen> {
  List<InsumoModel> _insumos = [];
  InsumoModel? _selectedInsumo;
  String _tipoOperacion = 'EGRESO';
  final TextEditingController _cantidadController = TextEditingController(text: '50');
  final TextEditingController _observacionController = TextEditingController(text: 'Retiro para aplicación en lote 3.');
  final TextEditingController _diioController = TextEditingController();
  final TextEditingController _documentoController = TextEditingController();

  bool _isLoading = false;
  bool _isQuantityExceeded = false;

  bool get _canIngreso {
    final rol = AuthService.instance.currentUser?.rol.toUpperCase() ?? '';
    return rol == 'ADMINISTRADOR' || rol == 'ASISTENTE_BODEGA';
  }

  bool get _canDiio {
    final rol = AuthService.instance.currentUser?.rol.toUpperCase() ?? '';
    return rol == 'ADMINISTRADOR' || rol == 'OPERARIO_SANITARIO';
  }

  @override
  void initState() {
    super.initState();
    _tipoOperacion = widget.initialOperation;
    if (_tipoOperacion == 'INGRESO') {
      _cantidadController.text = '1';
      _observacionController.text = 'Ingreso de inventario.';
    }
    _loadInsumos();
    _cantidadController.addListener(_validateQuantity);
  }

  @override
  void dispose() {
    _cantidadController.dispose();
    _observacionController.dispose();
    _diioController.dispose();
    _documentoController.dispose();
    super.dispose();
  }

  Future<void> _loadInsumos() async {
    final list = await DatabaseHelper.instance.getAllInsumos();
    if (mounted) {
      setState(() {
        _insumos = list;
        if (widget.preselectedInsumo != null) {
          _selectedInsumo = _insumos.firstWhere(
            (i) => i.id == widget.preselectedInsumo!.id,
            orElse: () => widget.preselectedInsumo!,
          );
        } else if (_insumos.isNotEmpty) {
          _selectedInsumo = _insumos.first;
        }
        _validateQuantity();
      });
    }
  }

  void _validateQuantity() {
    if (_selectedInsumo == null) return;
    final entered = double.tryParse(_cantidadController.text) ?? 0;
    setState(() {
      _isQuantityExceeded = _tipoOperacion == 'EGRESO' && entered > _selectedInsumo!.stockActual;
    });
  }

  void _changeQuantity(double delta) {
    final current = double.tryParse(_cantidadController.text.replaceAll(',', '.')) ?? 0;
    final next = (current + delta).clamp(0, double.infinity);
    _cantidadController.text = next.toStringAsFixed(next % 1 == 0 ? 0 : 2);
    _cantidadController.selection = TextSelection.collapsed(
      offset: _cantidadController.text.length,
    );
    _validateQuantity();
    setState(() {});
  }

  Future<void> _confirmarRetiro() async {
    if (_selectedInsumo == null) return;
    final cantidad = double.tryParse(_cantidadController.text) ?? 0;

    if (cantidad <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa una cantidad mayor a 0')),
      );
      return;
    }

    if (_tipoOperacion == 'EGRESO' && _isQuantityExceeded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Regla crítica: No es posible retirar más stock del disponible.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (_tipoOperacion == 'INGRESO' && _documentoController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El ingreso requiere número de guía o documento de referencia.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    if (_tipoOperacion == 'EGRESO' && _selectedInsumo!.requiresDiio) {
      if (!_canDiio) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tu perfil no está autorizado para retirar insumos con trazabilidad DIIO.'),
            backgroundColor: AppColors.error,
          ),
        );
        return;
      }
      if (_diioController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Control Sanitario SAG: El número de arete DIIO es obligatorio.'),
            backgroundColor: AppColors.warning,
          ),
        );
        return;
      }
    }

    setState(() {
      _isLoading = true;
    });

    final user = AuthService.instance.currentUser;
    final rut = user?.rut ?? 'OPERARIO-OFFLINE';

    // 1. Actualización atómica local en SQLite
    final stockOk = _tipoOperacion == 'INGRESO'
        ? await DatabaseHelper.instance.sumarStockLocal(_selectedInsumo!.id, cantidad)
        : await DatabaseHelper.instance.descontarStockLocal(_selectedInsumo!.id, cantidad);

    if (!stockOk) {
      setState(() {
        _isLoading = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Error al actualizar inventario local. Stock insuficiente.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    // 2. Registro de la transacción con UUID para sincronización idempotente
    final transaccion = SyncTransactionModel(
      insumoId: _selectedInsumo!.id,
      insumoCodigo: _selectedInsumo!.codigo,
      insumoNombre: _selectedInsumo!.nombre,
      tipoMovimiento: _tipoOperacion,
      cantidad: cantidad,
      unidadMedida: _selectedInsumo!.unidadMedida,
      observacion: _observacionController.text.trim(),
      diio: (_tipoOperacion == 'EGRESO' && _selectedInsumo!.requiresDiio)
          ? _diioController.text.trim().toUpperCase()
          : null,
      documentoReferencia: _tipoOperacion == 'INGRESO' ? _documentoController.text.trim() : null,
      rutUsuario: rut,
      syncStatus: 'PENDIENTE',
    );

    await DatabaseHelper.instance.encolarTransaccion(transaccion);

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });

    // 3. Navegar a pantalla de éxito
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => RetiroSuccessScreen(transaccion: transaccion),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.dark),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          _tipoOperacion == 'INGRESO' ? 'Agregar inventario' : 'Registrar retiro de insumos',
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: AppColors.dark,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Tarjeta Resumen del Producto
              if (_selectedInsumo != null)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5E8),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.eco, size: 34, color: AppColors.primary),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedInsumo!.nombre,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              _selectedInsumo!.categoria,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Hay ${_selectedInsumo!.stockActual} ${_selectedInsumo!.unidadMedida}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 18),

              // Selector de tipo de operación (solo visible para roles con permiso de ingreso)
              if (_canIngreso) ...[
                const Text(
                  'Tipo de operación',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Retirar'),
                        selected: _tipoOperacion == 'EGRESO',
                        onSelected: (_) {
                          setState(() {
                            _tipoOperacion = 'EGRESO';
                            _validateQuantity();
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Ingreso (Guía)'),
                        selected: _tipoOperacion == 'INGRESO',
                        onSelected: (_) {
                          setState(() {
                            _tipoOperacion = 'INGRESO';
                            _validateQuantity();
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],

              // Campo de Cantidad y Unidad
              const Text(
                'Cantidad',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              Container(
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _isQuantityExceeded ? AppColors.warning : AppColors.border,
                    width: _isQuantityExceeded ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _cantidadController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => _changeQuantity(-1),
                      icon: const Icon(Icons.remove_circle_outline),
                      color: AppColors.primary,
                      tooltip: 'Restar',
                    ),
                    Text(
                      _selectedInsumo?.unidadMedida ?? 'kg',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    IconButton(
                      onPressed: () => _changeQuantity(1),
                      icon: const Icon(Icons.add_circle_outline),
                      color: AppColors.primary,
                      tooltip: 'Sumar',
                    ),
                  ],
                ),
              ),

              // Alerta Visual: Cantidad supera la disponibilidad
              if (_isQuantityExceeded) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFFB74D)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Color(0xFFE65100), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'La cantidad supera la disponibilidad',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFBF360C),
                              ),
                            ),
                            Text(
                              'Solo hay ${_selectedInsumo?.stockActual} ${_selectedInsumo?.unidadMedida} disponibles.',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFFE65100),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Campo Arete DIIO (si el producto lo requiere y es EGRESO)
              if (_tipoOperacion == 'EGRESO' && (_selectedInsumo?.requiresDiio ?? false)) ...[
                const SizedBox(height: 16),
                const Text(
                  'Número Arete DIIO (SAG)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 54,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: TextField(
                    controller: _diioController,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    decoration: const InputDecoration(
                      hintText: 'Ej: CL-123456789',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
              ],

              // Campo Guía / Documento de Referencia (para INGRESO)
              if (_tipoOperacion == 'INGRESO') ...[
                const SizedBox(height: 16),
                const Text(
                  'Guía de Despacho / Documento',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 54,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: TextField(
                    controller: _documentoController,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    decoration: const InputDecoration(
                      hintText: 'Ej: GD-2026-001',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 16),
              // Observación (opcional)
              const Text(
                'Observación (opcional)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: TextField(
                  controller: _observacionController,
                  maxLines: 3,
                  style: const TextStyle(fontSize: 14),
                  decoration: const InputDecoration(
                    hintText: 'Detalle de aplicación en potrero o lote',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Banner Offline
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.cloud_off_outlined, color: Color(0xFF64748B), size: 24),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sin conexión a internet',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF334155),
                            ),
                          ),
                          Text(
                            'El retiro se guardará en el dispositivo y quedará pendiente de sincronización.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Botones Inferiores: Cancelar y Confirmar retiro
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE2E8F0),
                          foregroundColor: const Color(0xFF334155),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Cancelar',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: (_isLoading || _isQuantityExceeded) ? null : _confirmarRetiro,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(
                                _tipoOperacion == 'INGRESO' ? 'Guardar ingreso' : 'Confirmar retiro',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
