import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import '../../core/constants/api_constants.dart';
import '../../core/constants/app_colors.dart';
import '../../services/auth_service.dart';

class AdminReportesScreen extends StatefulWidget {
  const AdminReportesScreen({super.key});

  @override
  State<AdminReportesScreen> createState() => _AdminReportesScreenState();
}

class _AdminReportesScreenState extends State<AdminReportesScreen> {
  bool _loading = true;
  String? _error;
  List<dynamic> _items = [];
  List<dynamic> _auditoria = [];
  int _alertasCount = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final headers = AuthService.instance.authHeaders;
      final repRes = await http
          .get(Uri.parse('${ApiConstants.baseUrl}/api/v1/admin/reportes/stock'), headers: headers)
          .timeout(const Duration(seconds: 6));
      final audRes = await http
          .get(Uri.parse('${ApiConstants.baseUrl}/api/v1/admin/auditoria?limit=25'), headers: headers)
          .timeout(const Duration(seconds: 6));

      if (repRes.statusCode == 200 && audRes.statusCode == 200) {
        final repData = jsonDecode(repRes.body);
        final audData = jsonDecode(audRes.body) as List<dynamic>;
        if (mounted) {
          setState(() {
            _items = repData['items'] as List<dynamic>? ?? [];
            _alertasCount = repData['alertas_bajo_stock'] ?? 0;
            _auditoria = audData;
            _loading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _error = 'Error al cargar reportes (HTTP ${repRes.statusCode}).';
            _loading = false;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Sin conexión con el servidor para consultar reportes globales.';
          _loading = false;
        });
      }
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
          'Reportes y Auditoría',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.dark),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppColors.dark),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _alertasCount > 0 ? const Color(0xFFFFF3E0) : const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _alertasCount > 0 ? AppColors.warning : AppColors.primary),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _alertasCount > 0 ? Icons.warning_amber_rounded : Icons.check_circle_outline,
                            color: _alertasCount > 0 ? AppColors.warning : AppColors.primary,
                            size: 28,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _alertasCount > 0
                                  ? '$_alertasCount insumos bajo stock mínimo'
                                  : 'Todos los insumos sobre stock mínimo',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Estado de Inventario', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    ..._items.map((item) => Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(color: AppColors.border),
                          ),
                          child: ListTile(
                            title: Text(item['descripcion'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                            subtitle: Text('${item['codigo_sku']} · Mín: ${item['stock_minimo']} ${item['unidad_medida']}'),
                            trailing: Text(
                              '${item['stock_actual']} ${item['unidad_medida']}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: item['alerta_bajo_stock'] == true ? AppColors.error : AppColors.primary,
                              ),
                            ),
                          ),
                        )),
                    const SizedBox(height: 18),
                    const Text('Bitácora de Auditoría Reciente', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    ..._auditoria.map((a) => Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(color: AppColors.border),
                          ),
                          child: ListTile(
                            leading: const Icon(Icons.security, color: AppColors.primary),
                            title: Text(a['accion'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            subtitle: Text('${a['entidad']} · ${a['creado_en'] ?? ''}', style: const TextStyle(fontSize: 11)),
                          ),
                        )),
                  ],
                ),
    );
  }
}
