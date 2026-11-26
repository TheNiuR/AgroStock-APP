import 'package:flutter/material.dart';

/// Sistema de Design Tokens AgroStock
/// Basado en ergonomía para terreno en lechería (alto contraste solar,
/// superficies limpias sin fatiga visual y semáforo semántico de 3 niveles).
class AppColors {
  // Primarios institucionales
  static const Color primary = Color(0xFF1B5E20); // Verde Bosque (Botones principales, barra activa, encabezados)
  static const Color primaryHover = Color(0xFF144818);
  static const Color dark = Color(0xFF144818); // Variante profunda para texto/bordes activos
  static const Color emerald = Color(0xFF10B981); // Verde Esmeralda (Confirmaciones, entradas de stock, sync OK)
  static const Color emeraldDark = Color(0xFF059669);

  // Superficies y fondos base
  static const Color background = Color(0xFFF8FAFC); // Gris Hielo (Fondo general pantallas)
  static const Color card = Color(0xFFFFFFFF); // Blanco Puro (Tarjetas, modales, Bottom Sheets)
  static const Color surfaceSubtle = Color(0xFFF1F5F9); // Fondo suave para tracks, pills neutros e íconos
  static const Color oliveLight = Color(0xFFECFDF5); // Fondo suave verde menta para resúmenes de stock

  // Encabezado contextual
  static const Color headerBg = Color(0xFF1B5E20); // Verde Bosque para hero/headers destacados
  static const Color headerBtn = Color(0x26FFFFFF); // Botón translúcido sobre header bosque
  static const Color headerSub = Color(0xFFD1FAE5); // Subtítulo legible sobre header bosque

  // Textos y bordes neutros
  static const Color textPrimary = Color(0xFF1E293B); // Azul Pizarra Oscuro (Títulos, insumos, cifras)
  static const Color textSecondary = Color(0xFF64748B); // Gris Pizarra (Subtítulos, fechas, lotes)
  static const Color textMuted = Color(0xFF94A3B8);
  static const Color olive = Color(0xFF334155); // Etiquetas de sección y labels
  static const Color border = Color(0xFFE2E8F0); // Gris Neutro 1dp para contornos de tarjetas
  static const Color inputBorder = Color(0xFFCBD5E1); // Borde nítido para inputs y chips

  // Teclas y botones secundarios
  static const Color keyBackground = Color(0xFFFFFFFF);
  static const Color keySpecialBg = Color(0xFFF1F5F9);
  static const Color keySpecialText = Color(0xFF334155);

  // Semáforo de Estados (Badges pastel con texto de alto contraste WCAG AAA)
  // 1. Óptimo (Stock normal / Vigente / Sincronizado)
  static const Color success = Color(0xFF166534);
  static const Color successLight = Color(0xFFDCFCE7);
  static const Color successBorder = Color(0xFFBBF7D0);

  // 2. Advertencia (Bajo mínimo / Vence < 30 días / Pendiente / Offline)
  static const Color warning = Color(0xFF92400E);
  static const Color warningLight = Color(0xFFFEF3C7);
  static const Color warningBorder = Color(0xFFFDE68A);
  static const Color warningAccent = Color(0xFFF59E0B);

  // 3. Crítico (Agotado / Vencido / Error / Bloqueo)
  static const Color error = Color(0xFF991B1B);
  static const Color errorBar = Color(0xFFDC2626);
  static const Color errorLight = Color(0xFFFEE2E2);
  static const Color errorBorder = Color(0xFFFECACA);

  // Salidas / Consumos (Acento cálido legible para diferenciar salidas de errores)
  static const Color outflow = Color(0xFFC2410C);
  static const Color outflowLight = Color(0xFFFFEDD5);

  // Informativo / Trazabilidad SAG / Traspasos
  static const Color info = Color(0xFF1E40AF);
  static const Color infoLight = Color(0xFFDBEAFE);
  static const Color infoBorder = Color(0xFFBFDBFE);
  static const Color infoAccent = Color(0xFF2563EB);

  // Compatibilidad offline
  static const Color offline = Color(0xFF92400E);
  static const Color offlineLight = Color(0xFFFEF3C7);
}
