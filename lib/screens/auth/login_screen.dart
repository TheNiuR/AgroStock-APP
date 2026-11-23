import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_colors.dart';
import '../../services/auth_service.dart';
import '../home/main_navigation_screen.dart';
import 'widgets/agrostock_logo.dart';
import 'widgets/numeric_keypad.dart';
import 'widgets/pin_dots_indicator.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _rutController = TextEditingController(text: '14.821.903-K');
  String _pin = '';
  bool _isPinVisible = false;
  bool _isLoading = false;
  String? _errorMessage;

  void _onDigitPressed(String digit) {
    if (_pin.length < 6) {
      setState(() {
        _pin += digit;
        _errorMessage = null;
      });
      // Si se completan los 6 dígitos, intentar login automático o dejar listo para "INGRESAR"
      if (_pin.length == 6) {
        _login();
      }
    }
  }

  void _onClear() {
    setState(() {
      _pin = '';
      _errorMessage = null;
    });
  }

  void _onBackspace() {
    if (_pin.isNotEmpty) {
      setState(() {
        _pin = _pin.substring(0, _pin.length - 1);
        _errorMessage = null;
      });
    }
  }

  Future<void> _login() async {
    if (_pin.length < 6) {
      setState(() {
        _errorMessage = 'Por favor ingresa los 6 dígitos de tu PIN';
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
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Ingreso directo como invitado (sin clave ni PIN)
  Future<void> _loginAsGuest() async {
    setState(() {
      _isLoading = true;
    });

    try {
      await AuthService.instance.loginAsGuest();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Título Superior
                  const Text(
                    'INICIAR SESIÓN',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: AppColors.dark,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Logotipo Oficial AgroStock (Árbol y Vaca)
                  const AgroStockLogo(height: 100),
                  const SizedBox(height: 20),

                  // Campo RUT
                  Container(
                    height: 56,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border, width: 1.2),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x08000000),
                          blurRadius: 4,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _rutController,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                              letterSpacing: 0.5,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Ej: 14.821.903-K',
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.person,
                          color: AppColors.primary,
                          size: 26,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Indicador de PIN de 6 dígitos
                  PinDotsIndicator(
                    pin: _pin,
                    isVisible: _isPinVisible,
                    onToggleVisibility: () {
                      setState(() {
                        _isPinVisible = !_isPinVisible;
                      });
                    },
                  ),
                  const SizedBox(height: 8),

                  const Text(
                    'PIN DE 6 DÍGITOS',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMuted,
                      letterSpacing: 1.0,
                    ),
                  ),

                  // Mensaje de Error
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.errorLight,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                color: AppColors.error,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Selector rápido de credenciales de los 4 perfiles oficiales
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.agriculture, size: 14, color: AppColors.primary),
                        label: const Text('Operario', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                        backgroundColor: _rutController.text == '14.821.903-K' ? const Color(0xFFE8F5E9) : Colors.white,
                        onPressed: () {
                          setState(() {
                            _rutController.text = '14.821.903-K';
                            _pin = '123456';
                          });
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.admin_panel_settings, size: 14, color: AppColors.dark),
                        label: const Text('Admin', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                        backgroundColor: _rutController.text == '15.111.222-3' ? const Color(0xFFE8F5E9) : Colors.white,
                        onPressed: () {
                          setState(() {
                            _rutController.text = '15.111.222-3';
                            _pin = '123456';
                          });
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.warehouse, size: 14, color: Color(0xFF2563EB)),
                        label: const Text('Asistente', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                        backgroundColor: _rutController.text == '16.222.333-4' ? const Color(0xFFE8F5E9) : Colors.white,
                        onPressed: () {
                          setState(() {
                            _rutController.text = '16.222.333-4';
                            _pin = '123456';
                          });
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.medical_services, size: 14, color: Color(0xFFD97706)),
                        label: const Text('Sanitario DIIO', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                        backgroundColor: _rutController.text == '17.333.444-5' ? const Color(0xFFE8F5E9) : Colors.white,
                        onPressed: () {
                          setState(() {
                            _rutController.text = '17.333.444-5';
                            _pin = '123456';
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Teclado Numérico Diseñado para Guantes de Terreno
                  NumericKeypad(
                    onDigitPress: _onDigitPressed,
                    onClear: _onClear,
                    onBackspace: _onBackspace,
                  ),
                  const SizedBox(height: 18),

                  // Botón Principal INGRESAR
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _login,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'INGRESAR',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward, size: 20),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // REQUERIMIENTO ESPECIAL: Botón "Ingresar como invitado" (sin clave ni PIN)
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: _isLoading ? null : _loginAsGuest,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary, width: 1.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.no_accounts_outlined, size: 20),
                      label: const Text(
                        'Ingresar como invitado',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Enlace "¿Olvidaste tu PIN?"
                  Center(
                    child: TextButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Contacta al Administrador de Bodega para restablecer tu PIN de 6 dígitos.',
                            ),
                            backgroundColor: AppColors.dark,
                          ),
                        );
                      },
                      child: const Text(
                        '¿Olvidaste tu PIN?',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),

                  // Badge Informativo Offline / SQLite
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.lock_outline, size: 14, color: AppColors.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        'Base local SQLite cifrada • AgroStock v2.4',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted.withValues(alpha: 0.85),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
