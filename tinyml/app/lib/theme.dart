// Shared look & feel: LeafScan's colour palette and a few reusable widgets.

import 'package:flutter/material.dart';

/// One complete set of app colours.
class LeafPalette {
  const LeafPalette({
    required this.name,
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.onAccent,
    required this.accentLight,
    required this.healthy,
    required this.diseased,
    required this.uncertain,
    required this.danger,
    required this.leafLight,
  });
  final String name;
  final Brightness brightness;
  final Color bg, surface, surface2, border;
  final Color textPrimary, textSecondary, textMuted;
  final Color accent, onAccent, accentLight;
  final Color healthy, diseased, uncertain, danger;
  final Color leafLight; // light end of the splash leaf's gradient
}

/// "Field & Soil": warm cream, deep leaf green, terracotta for disease.
const fieldAndSoil = LeafPalette(
  name: 'Field & Soil',
  brightness: Brightness.light,
  bg: Color(0xFFFAF7F0),
  surface: Color(0xFFFFFDF8),
  surface2: Color(0xFFF1ECE0),
  border: Color(0xFFE4DCCB),
  textPrimary: Color(0xFF2A2A22),
  textSecondary: Color(0xFF5A5A48),
  textMuted: Color(0xFF9A957F),
  accent: Color(0xFF2F6B3A),
  onAccent: Color(0xFFFFFFFF),
  accentLight: Color(0xFFE3EEDC),
  healthy: Color(0xFF4E9A3F),
  diseased: Color(0xFFC8643B),
  uncertain: Color(0xFF9A8F78),
  danger: Color(0xFFB3412E),
  leafLight: Color(0xFF6DB33F),
);

/// "Night Field": dark green-black, mint accent, coral for disease.
const nightField = LeafPalette(
  name: 'Night Field',
  brightness: Brightness.dark,
  bg: Color(0xFF121A14),
  surface: Color(0xFF1C261E),
  surface2: Color(0xFF243027),
  border: Color(0xFF2F3D32),
  textPrimary: Color(0xFFE8F0E6),
  textSecondary: Color(0xFFB4C4B2),
  textMuted: Color(0xFF7D8F7C),
  accent: Color(0xFF7BD389),
  onAccent: Color(0xFF0E2414),
  accentLight: Color(0xFF213A27),
  healthy: Color(0xFF7BD389),
  diseased: Color(0xFFFF8A65),
  uncertain: Color(0xFFA0A894),
  danger: Color(0xFFFF6B5B),
  leafLight: Color(0xFFA6E3A1),
);

/// The colours every screen reads. They come from the active palette, so
/// switching dark mode recolours the whole app (see [applyPalette]).
class LeafColors {
  static LeafPalette palette = fieldAndSoil;
  static Color get bg => palette.bg;
  static Color get surface => palette.surface;
  static Color get surface2 => palette.surface2;
  static Color get border => palette.border;
  static Color get textPrimary => palette.textPrimary;
  static Color get textSecondary => palette.textSecondary;
  static Color get textMuted => palette.textMuted;
  static Color get accent => palette.accent;
  static Color get onAccent => palette.onAccent;
  static Color get accentLight => palette.accentLight;
  static Color get healthy => palette.healthy;
  static Color get diseased => palette.diseased;
  static Color get uncertain => palette.uncertain;
  static Color get danger => palette.danger;
  static Color get leafLight => palette.leafLight;
}

/// Switch palettes and repaint every widget that already read the old colours.
void applyPalette(bool dark) {
  final next = dark ? nightField : fieldAndSoil;
  if (identical(next, LeafColors.palette)) return;
  LeafColors.palette = next;
  void mark(Element e) {
    e.markNeedsBuild();
    e.visitChildren(mark);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(mark);
}

/// A soft background tint of [c] on the current card colour (light or dark).
Color tintOf(Color c) => Color.alphaBlend(
  c.withValues(alpha: LeafColors.palette.brightness == Brightness.dark ? 0.16 : 0.10),
  LeafColors.surface,
);

const serif = TextStyle(fontFamily: 'Georgia', fontFamilyFallback: ['serif']);

ThemeData leafTheme() {
  final p = LeafColors.palette;
  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: p.brightness,
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.diseased,
      error: p.danger,
      surface: p.surface,
      onSurface: p.textPrimary,
    ),
    scaffoldBackgroundColor: p.bg,
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.textPrimary,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.accentLight,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(backgroundColor: p.surface, surfaceTintColor: Colors.transparent),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.surface, surfaceTintColor: Colors.transparent),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.textPrimary,
      contentTextStyle: TextStyle(color: p.bg),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface2,
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
    ),
  );
}

/// White rounded card with LeafScan's border colour.
class LeafCard extends StatelessWidget {
  const LeafCard({super.key, required this.child, this.color, this.borderColor, this.onTap, this.padding});
  final Widget child;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color ?? LeafColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? LeafColors.border),
      ),
      child: child,
    );
    if (onTap == null) return card;
    return InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap, child: card);
  }
}

/// Serif page / section heading.
class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.size = 22});
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: serif.copyWith(fontSize: size, color: LeafColors.textPrimary),
  );
}

/// Large filled button used for the main actions.
class BigButton extends StatelessWidget {
  const BigButton({super.key, required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56,
    child: FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    ),
  );
}

/// Compact outlined button whose label never wraps onto two lines.
class SmallButton extends StatelessWidget {
  const SmallButton({super.key, required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: Icon(icon, size: 18),
    label: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10)),
  );
}

/// "8 Dec 2026, 10:31" — small formatter so we don't need the intl package.
String formatDateTime(DateTime t) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final hh = t.hour.toString().padLeft(2, '0'), mm = t.minute.toString().padLeft(2, '0');
  return '${t.day} ${months[t.month - 1]} ${t.year}, $hh:$mm';
}
