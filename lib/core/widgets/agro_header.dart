import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_colors.dart';
import '../state/agro_data_bus.dart';

/// Píldora reactiva de conectividad + estado de sincronización offline-first.
/// Muestra:
/// - Verde: "Sincronizado" (online y 0 pendientes)
/// - Ámbar: "X pendientes" (online con cola por enviar) o "Offline · X pend."
class AgroNetworkPill extends StatefulWidget {
  final bool onDarkSurface;
  final VoidCallback? onTap;

  const AgroNetworkPill({
    super.key,
    this.onDarkSurface = false,
    this.onTap,
  });

  @override
  State<AgroNetworkPill> createState() => _AgroNetworkPillState();
}

class _AgroNetworkPillState extends State<AgroNetworkPill> {
  bool _isOnline = true;
  StreamSubscription<List<ConnectivityResult>>? _sub;

  @override
  void initState() {
    super.initState();
    _checkInitial();
    _sub = Connectivity().onConnectivityChanged.listen((results) {
      if (mounted) {
        setState(() {
          _isOnline = results.any((r) => r != ConnectivityResult.none);
        });
      }
    });
  }

  Future<void> _checkInitial() async {
    try {
      final results = await Connectivity().checkConnectivity();
      if (mounted) {
        setState(() {
          _isOnline = results.any((r) => r != ConnectivityResult.none);
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AgroDataBus.instance.pendingSyncCount,
      builder: (context, pending, _) {
        final bool allSynced = _isOnline && pending == 0;

        final Color bg;
        final Color fg;
        final Color dotColor;
        final Color borderColor;
        final String label;

        if (!_isOnline) {
          bg = widget.onDarkSurface ? const Color(0x33F59E0B) : AppColors.warningLight;
          fg = widget.onDarkSurface ? const Color(0xFFFEF3C7) : AppColors.warning;
          dotColor = AppColors.warningAccent;
          borderColor = widget.onDarkSurface ? const Color(0x66F59E0B) : AppColors.warningBorder;
          label = pending > 0 ? 'Offline · $pending' : 'Modo Offline';
        } else if (pending > 0) {
          bg = widget.onDarkSurface ? const Color(0x33F59E0B) : AppColors.warningLight;
          fg = widget.onDarkSurface ? const Color(0xFFFEF3C7) : AppColors.warning;
          dotColor = AppColors.warningAccent;
          borderColor = widget.onDarkSurface ? const Color(0x66F59E0B) : AppColors.warningBorder;
          label = '$pending pend.';
        } else {
          bg = widget.onDarkSurface ? const Color(0x2E10B981) : AppColors.successLight;
          fg = widget.onDarkSurface ? const Color(0xFFDCFCE7) : AppColors.success;
          dotColor = AppColors.emerald;
          borderColor = widget.onDarkSurface ? const Color(0x5510B981) : AppColors.successBorder;
          label = 'Sincronizado';
        }

        final pill = Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: fg,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (!allSynced && widget.onTap != null) ...[
                const SizedBox(width: 3),
                Icon(Icons.sync, size: 13, color: fg),
              ],
            ],
          ),
        );

        if (widget.onTap == null) return pill;
        return InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap!();
          },
          borderRadius: BorderRadius.circular(999),
          child: pill,
        );
      },
    );
  }
}

/// Encabezado limpio y consistente de AgroStock.
/// Soporta variante clara (Blanco Puro con borde #E2E8F0) y variante destacada Verde Bosque (#1B5E20).
class AgroHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onBack;
  final List<Widget>? trailingActions;
  final bool darkVariant;
  final VoidCallback? onSyncPillTap;
  final Widget? bottomContent;

  const AgroHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.onBack,
    this.trailingActions,
    this.darkVariant = false,
    this.onSyncPillTap,
    this.bottomContent,
  });

  @override
  Widget build(BuildContext context) {
    final bg = darkVariant ? AppColors.primary : AppColors.card;
    final titleColor = darkVariant ? Colors.white : AppColors.textPrimary;
    final subColor = darkVariant ? AppColors.headerSub : AppColors.textSecondary;
    final backBg = darkVariant ? AppColors.headerBtn : AppColors.surfaceSubtle;
    final backIconColor = darkVariant ? Colors.white : AppColors.textPrimary;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: darkVariant
            ? null
            : const Border(
                bottom: BorderSide(color: AppColors.border, width: 1),
              ),
        borderRadius: darkVariant && bottomContent != null
            ? const BorderRadius.vertical(bottom: Radius.circular(20))
            : null,
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        bottomContent != null ? 14 : 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (onBack != null) ...[
                InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onBack!();
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: backBg,
                      borderRadius: BorderRadius.circular(12),
                      border: darkVariant ? null : Border.all(color: AppColors.border),
                    ),
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: backIconColor,
                      size: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: subColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailingActions != null) ...trailingActions!,
              const SizedBox(width: 6),
              AgroNetworkPill(
                onDarkSurface: darkVariant,
                onTap: onSyncPillTap,
              ),
            ],
          ),
          if (bottomContent != null) ...[
            const SizedBox(height: 12),
            bottomContent!,
          ],
        ],
      ),
    );
  }
}
