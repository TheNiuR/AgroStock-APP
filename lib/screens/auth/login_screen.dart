import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/database/database_helper.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/agro_header.dart';
import '../../core/widgets/agro_ui_components.dart';
import '../../services/auth_service.dart';
import '../../services/sync_service.dart';
import '../home/main_navigation_screen.dart';
import 'widgets/agrostock_logo.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _rutController = TextEditingController(text: '14.821.903-K');
  String _pin = '';
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _rutController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _rutController.dispose();
    super.dispose();
  }

  bool _esRutValidoModulo11(String rawRut) {
    final clean = rawRut.toUpperCase().replaceAll(RegExp(r'[^0-9K]'), '');
    if (clean.length < 7) return false;
    final body = clean.substring(0, clean.length - 1);
    final dv = clean.substring(clean.length - 1);
    if (int.tryParse(body) == null) return false;

    int sum = 0;
    int factor = 2;
    for (int i = body.length - 1; i >= 0; i--) {
      sum += int.parse(body[i]) * factor;
      factor = factor == 7 ? 2 : factor + 1;
    }
    final mod = 11 - (sum % 11);
    final expectedDv = mod == 11 ? '0' : (mod == 10 ? 'K' : mod.toString());
    return dv == expectedDv;
  }

  void _onDigitPressed(String digit) {
    if (_pin.length < 6) {
      HapticFeedback.lightImpact();
      setState(() {
        _pin += digit;
        _errorMessage = null;
      });
      if (_pin.length == 6) {
        _login();
      }
    }
  }

  void _onBackspace() {
    if (_pin.isNotEmpty) {
      HapticFeedback.selectionClick();
      setState(() {
        _pin = _pin.substring(0, _pin.length - 1);
        _errorMessage = null;
      });
    }
  }

  void _selectDemoProfile(String rut) {
    HapticFeedback.selectionClick();
    setState(() {
      _rutController.text = rut;
      _pin = '123456';
      _errorMessage = null;
    });
    _login();
  }

  Future<void> _login() async {
    if (_pin.length < 6) {
      setState(() {
        _errorMessage = 'Ingresa los 6 dígitos de tu PIN';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await AuthService.instance.loginWithRutAndPin(
        rut: _rutController.text,
        pin: _pin,
      );
      HapticFeedback.heavyImpact();

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      );
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _abrirModalCrearCuenta() async {
    final rutCtrl = TextEditingController();
    final nombreCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    String rolSolicitado = 'OPERARIO';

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
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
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
                        const Text(
                          'Solicitar creación de cuenta',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const Text(
                      'Tu cuenta quedará pendiente hasta que el Administrador la apruebe en el panel de Administración.',
                      style: AppTheme.metadataStyle,
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: rutCtrl,
                      decoration: const InputDecoration(labelText: 'RUT (Ej: 22.222.222-2)'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nombreCtrl,
                      decoration: const InputDecoration(labelText: 'Nombre completo'),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: rolSolicitado,
                      decoration: const InputDecoration(labelText: 'Rol solicitado'),
                      items: const [
                        DropdownMenuItem(value: 'OPERARIO', child: Text('Operario de terreno')),
                        DropdownMenuItem(value: 'OPERARIO_SANITARIO', child: Text('Operario Sanitario (DIIO)')),
                        DropdownMenuItem(value: 'ASISTENTE_BODEGA', child: Text('Bodeguero / Asistente')),
                      ],
                      onChanged: (v) {
                        if (v != null) setModalState(() => rolSolicitado = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: pinCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'PIN de 6 dígitos'),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () async {
                        if (rutCtrl.text.trim().isEmpty ||
                            nombreCtrl.text.trim().isEmpty ||
                            pinCtrl.text.length != 6) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Completa RUT, nombre y un PIN de 6 dígitos.')),
                          );
                          return;
                        }
                        final remoto = await SyncService.instance.solicitarCuentaRemota(
                          rut: rutCtrl.text,
                          nombre: nombreCtrl.text,
                          rol: rolSolicitado,
                          pin: pinCtrl.text,
                        );
                        await DatabaseHelper.instance.registrarSolicitudCuentaLocal(
                          rut: rutCtrl.text,
                          nombre: nombreCtrl.text,
                          rol: rolSolicitado,
                          pin: pinCtrl.text,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(remoto.ok
                                  ? 'Solicitud enviada · Pendiente de aprobación del Administrador.'
                                  : 'Solicitud guardada localmente · ${remoto.message}'),
                              backgroundColor: AppColors.emeraldDark,
                            ),
                          );
                        }
                      },
                      child: const Text('Enviar solicitud de cuenta'),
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

  @override
  Widget build(BuildContext context) {
    final rutValido = _esRutValidoModulo11(_rutController.text);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.eco_outlined, color: Colors.white, size: 23),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'AgroStock',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textPrimary,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  Text(
                                    'Bodega Lechería Moncopulli',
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
                      const AgroNetworkPill(),
                    ],
                  ),
                  const SizedBox(height: 12),

                  const Center(child: AgroStockLogo(height: 104)),
                  const SizedBox(height: 10),

                  // Perfiles rápidos de prueba (PIN 123456)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildQuickRoleChip('Admin', '15.111.222-3'),
                        const SizedBox(width: 6),
                        _buildQuickRoleChip('Bodeguero', '16.222.333-4'),
                        const SizedBox(width: 6),
                        _buildQuickRoleChip('Sanitario', '17.333.444-5'),
                        const SizedBox(width: 6),
                        _buildQuickRoleChip('Operario', '14.821.903-K'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Tarjeta de acceso RUT + PIN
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
                        const Text('RUT', style: AppTheme.sectionLabelStyle),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _rutController,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                          decoration: const InputDecoration(hintText: '12.345.678-5'),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              rutValido ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                              size: 15,
                              color: rutValido ? AppColors.emerald : AppColors.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                rutValido
                                    ? 'RUT válido (módulo 11)'
                                    : 'Formato RUT chileno (cálculo módulo 11)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: rutValido ? AppColors.success : AppColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        const Text('PIN de 6 dígitos', style: AppTheme.sectionLabelStyle),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(6, (index) {
                            final filled = index < _pin.length;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 120),
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: filled ? AppColors.primary : Colors.white,
                                border: Border.all(
                                  color: filled ? AppColors.primary : AppColors.inputBorder,
                                  width: 2,
                                ),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 8),
                        if (_errorMessage != null)
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.error,
                            ),
                          )
                        else
                          const Text(
                            'Funciona sin conexión · 5 intentos fallidos bloquean 5 min',
                            textAlign: TextAlign.center,
                            style: AppTheme.metadataStyle,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Teclado Numérico 3x4 ergonómico (altura mínima garantizada 52dp en todo viewport)
                  GridView(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisExtent: 52,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                    ),
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9'])
                        _buildKeyButton(d),
                      const SizedBox.shrink(),
                      _buildKeyButton('0'),
                      Material(
                        color: AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          onTap: _onBackspace,
                          borderRadius: BorderRadius.circular(12),
                          child: const Center(
                            child: Icon(Icons.backspace_outlined, color: AppColors.olive, size: 22),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  ElevatedButton(
                    onPressed: _isLoading ? null : _login,
                    child: _isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                          )
                        : const Text('Ingresar'),
                  ),
                  const SizedBox(height: 6),

                  TextButton(
                    onPressed: _abrirModalCrearCuenta,
                    child: const Text('Crear cuenta · pendiente de aprobación'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeyButton(String digit) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => _onDigitPressed(digit),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Center(
            child: Text(
              digit,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickRoleChip(String label, String rut) {
    final isSelected = _rutController.text.trim() == rut;
    return AgroFilterChipPill(
      label: label,
      selected: isSelected,
      onTap: () => _selectDemoProfile(rut),
    );
  }
}
