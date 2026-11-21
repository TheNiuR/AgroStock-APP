import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/constants/api_constants.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../models/insumo_model.dart';
import '../../models/sync_transaction_model.dart';
import '../../services/auth_service.dart';

class AdminIngresoInsumoScreen extends StatefulWidget {
  const AdminIngresoInsumoScreen({super.key});

  @override
  State<AdminIngresoInsumoScreen> createState() => _AdminIngresoInsumoScreenState();
}

class _AdminIngresoInsumoScreenState extends State<AdminIngresoInsumoScreen> {
  List<InsumoModel> _insumos = [];
  InsumoModel? _selectedInsumo;
  final TextEditingController _cantidadController = TextEditingController();
  final TextEditingController _documentoController = TextEditingController();
  final TextEditingController _proveedorController = TextEditingController();
  final TextEditingController _observacionController = TextEditingController();

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadInsumos();
  }

  @override
  void dispose() {
    _cantidadController.dispose();
    _documentoController.dispose();
    _proveedorController.dispose();
    _observacionController.dispose();
    super.dispose();
  }

  Future<void> _loadInsumos() async {
    final list = await DatabaseHelper.instance.getAllInsumos();
    if (mounted) {
      setState(() {
        _insumos = list;
        if (_insumos.isNotEmpty) {
          _selectedInsumo = _insumos.first;
        }
      });
    }
  }

  Future<void> _registrarIngreso() async {
    if (_selectedInsumo == null) return;

    final cantidad = double.tryParse(_cantidadController.text) ?? 0;
    if (cantidad <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor ingresa una cantidad mayor a 0')),
      );
      return;
    }

    final doc = _documentoController.text.trim();
    if (doc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Requisito Administrativo: El N° de Guía o Factura es obligatorio.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final user = AuthService.instance.currentUser;
    final rut = user?.rut ?? 'ADMIN-BODEGA';

    // 1. Aumento atómico local en SQLite
    await DatabaseHelper.instance.sumarStockLocal(_selectedInsumo!.id, cantidad);

    // 2. Transacción de INGRESO para sincronización batch
    final obs = [
      if (_proveedorController.text.trim().isNotEmpty) 'Prov: ${_proveedorController.text.trim()}',
      if (_observacionController.text.trim().isNotEmpty) _observacionController.text.trim(),
    ].join(' • ');

    final transaccion = SyncTransactionModel(
      insumoId: _selectedInsumo!.id,
      insumoCodigo: _selectedInsumo!.codigo,
      insumoNombre: _selectedInsumo!.nombre,
      tipoMovimiento: 'INGRESO',
      cantidad: cantidad,
      unidadMedida: _selectedInsumo!.unidadMedida,
      observacion: obs.isEmpty ? 'Recepción de mercadería en bodega' : obs,
      diio: null,
      documentoReferencia: doc,
      rutUsuario: rut,
      syncStatus: 'PENDIENTE',
    );

    await DatabaseHelper.instance.encolarTransaccion(transaccion);

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Ingreso de $cantidad ${_selectedInsumo!.unidadMedida} con guía $doc registrado con éxito.'),
        backgroundColor: AppColors.primary,
      ),
    );

    Navigator.of(context).pop(true);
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
        title: const Text(
          'Recepción de Insumos',
          style: TextStyle(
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
              // Badge de Rol Administrador
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFA5D6A7)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.admin_panel_settings, color: AppColors.primary, size: 22),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Módulo Exclusivo: Administración e Ingreso a Bodega',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.dark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Selector de Insumo
              const Text(
                'Insumo a recepcionar',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<InsumoModel>(
                    value: _selectedInsumo,
                    isExpanded: true,
                    items: _insumos.map((i) {
                      return DropdownMenuItem(
                        value: i,
                        child: Text(
                          '${i.nombre} (${i.codigo}) - Stock actual: ${i.stockActual} ${i.unidadMedida}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedInsumo = val);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Cantidad
              const Text(
                'Cantidad a ingresar',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _cantidadController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        hintText: 'Ej. 500',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5E8),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      _selectedInsumo?.unidadMedida ?? 'kg',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // N° Guía de Despacho o Factura
              const Text(
                'N° Guía de Despacho / Factura (Obligatorio)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _documentoController,
                decoration: InputDecoration(
                  hintText: 'Ej. GD-2026-8841',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
              ),
              const SizedBox(height: 16),

              // Proveedor
              const Text(
                'Razón Social o Proveedor',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _proveedorController,
                decoration: InputDecoration(
                  hintText: 'Ej. BioAgro Chile S.A.',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
              ),
              const SizedBox(height: 16),

              // Observaciones
              const Text(
                'Observaciones de recepción',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.dark),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _observacionController,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Lote, condición del embalaje, fecha de expiración...',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
              const SizedBox(height: 24),

              // Botón Guardar Ingreso
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _registrarIngreso,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.add_shopping_cart, size: 22),
                  label: Text(
                    _isLoading ? 'Registrando ingreso...' : 'Ingresar a Bodega',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
