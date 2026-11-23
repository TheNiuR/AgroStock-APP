import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../models/insumo_model.dart';
import '../../services/sync_service.dart';
import 'insumo_detail_screen.dart';

class InsumosScreen extends StatefulWidget {
  const InsumosScreen({super.key});

  @override
  State<InsumosScreen> createState() => _InsumosScreenState();
}

class _InsumosScreenState extends State<InsumosScreen> {
  List<InsumoModel> _allInsumos = [];
  List<InsumoModel> _filteredInsumos = [];
  String _searchQuery = '';
  String _selectedCategory = 'Todos';

  @override
  void initState() {
    super.initState();
    _loadInsumos();
  }

  Future<void> _loadInsumos() async {
    await SyncService.instance.sincronizarCatalogoDesdeApi();
    final list = await DatabaseHelper.instance.getAllInsumos();
    if (mounted) {
      setState(() {
        _allInsumos = list;
        _applyFilters();
      });
    }
  }

  void _applyFilters() {
    setState(() {
      _filteredInsumos = _allInsumos.where((item) {
        final matchesSearch = item.nombre.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            item.codigo.toLowerCase().contains(_searchQuery.toLowerCase());
        final matchesCategory = _selectedCategory == 'Todos' || item.categoria == _selectedCategory;
        return matchesSearch && matchesCategory;
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final categories = [
      'Todos',
      'Fertilizante',
      'Herbicida',
      'Higiene y Sala',
      'Sanitario Animal',
      'Nutrición Animal',
      'Identificación y SAG',
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        centerTitle: false,
        title: const Text(
          'Insumos',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w900,
            color: AppColors.dark,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Barra de Búsqueda
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: TextField(
                  onChanged: (val) {
                    _searchQuery = val;
                    _applyFilters();
                  },
                  decoration: const InputDecoration(
                    hintText: 'Buscar por nombre o código',
                    hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 14),
                    prefixIcon: Icon(Icons.search, color: AppColors.textMuted),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),

            // Selector de Categoría
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedCategory,
                    isExpanded: true,
                    icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.textSecondary),
                    items: categories.map((c) {
                      return DropdownMenuItem(
                        value: c,
                        child: Text(
                          c == 'Todos' ? 'Todos los insumos' : c,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _selectedCategory = val;
                          _applyFilters();
                        });
                      }
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Lista de Insumos
            Expanded(
              child: _filteredInsumos.isEmpty
                  ? const Center(
                      child: Text(
                        'No se encontraron insumos.',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      itemCount: _filteredInsumos.length,
                      itemBuilder: (context, index) {
                        final item = _filteredInsumos[index];
                        return _buildInsumoCard(item);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInsumoCard(InsumoModel item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5E8),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            item.categoria == 'Herbicida' || item.categoria == 'Fungicida'
                ? Icons.sanitizer_outlined
                : item.requiresDiio
                    ? Icons.medical_services_outlined
                    : Icons.eco_outlined,
            color: AppColors.primary,
            size: 26,
          ),
        ),
        title: Text(
          item.nombre,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        subtitle: Text(
          '${item.codigo} • ${item.categoria}\n📍 ${item.bodega}',
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary,
            height: 1.3,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${item.stockActual.toInt()}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  item.unidadMedida,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => InsumoDetailScreen(insumo: item),
            ),
          ).then((_) => _loadInsumos());
        },
      ),
    );
  }
}
