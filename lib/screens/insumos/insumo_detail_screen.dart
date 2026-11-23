import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_colors.dart';
import '../../models/insumo_model.dart';
import '../retiros/registrar_retiro_screen.dart';

class InsumoDetailScreen extends StatelessWidget {
  final InsumoModel insumo;

  const InsumoDetailScreen({super.key, required this.insumo});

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
          'Detalle del insumo',
          style: TextStyle(
            fontSize: 20,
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
              // Tarjeta Superior de Presentación
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x06000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 90,
                        height: 90,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5E8),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(Icons.eco, size: 52, color: AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      insumo.nombre,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: AppColors.dark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Código: ${insumo.codigo}',
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        insumo.categoria,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      insumo.descripcion,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Tarjeta de Especificaciones Técnicas
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    _buildSpecRow(
                      icon: Icons.inventory_2_outlined,
                      label: 'Cantidad disponible',
                      value: '${insumo.stockActual} ${insumo.unidadMedida}',
                      isHighlight: true,
                    ),
                    const Divider(height: 24, color: Color(0xFFEEEEEE)),
                    _buildSpecRow(
                      icon: Icons.bar_chart_outlined,
                      label: 'Unidad de medida',
                      value: insumo.unidadMedida,
                    ),
                    const Divider(height: 24, color: Color(0xFFEEEEEE)),
                    _buildSpecRow(
                      icon: Icons.qr_code_outlined,
                      label: 'Código de bodega',
                      value: insumo.codigo,
                    ),
                    const Divider(height: 24, color: Color(0xFFEEEEEE)),
                    _buildSpecRow(
                      icon: Icons.category_outlined,
                      label: 'Categoría',
                      value: insumo.categoria,
                    ),
                    if (insumo.requiresDiio) ...[
                      const Divider(height: 24, color: Color(0xFFEEEEEE)),
                      _buildSpecRow(
                        icon: Icons.pets_outlined,
                        label: 'Control sanitario SAG',
                        value: 'Requiere DIIO Obligatorio',
                        isHighlight: true,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Botón Registrar Retiro
              SizedBox(
                height: 54,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => RegistrarRetiroScreen(preselectedInsumo: insumo),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Registrar retiro',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward, size: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSpecRow({
    required IconData icon,
    required String label,
    required String value,
    bool isHighlight = false,
  }) {
    return Row(
      children: [
        Icon(icon, color: isHighlight ? AppColors.primary : AppColors.textSecondary, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: isHighlight ? FontWeight.w900 : FontWeight.w700,
            color: isHighlight ? AppColors.primary : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
