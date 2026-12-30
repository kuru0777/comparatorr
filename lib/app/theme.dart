import 'package:material_ui/material_ui.dart';

/// Renkler, karbon kopyalı fatura koçanından gelir: karbon mavisi mürekkep,
/// beyaz asıl nüsha (bizim ekstre), pembe ikinci nüsha (karşı taraf) ve sarı
/// koçan. Taraf rengi uygulamanın her yerinde aynıdır.
@immutable
class Inks extends ThemeExtension<Inks> {
  /// Masanın rengi: nüshaların arkasında kalan zemin.
  final Color desk;
  final Color ours;
  final Color oursTint;
  final Color theirs;
  final Color theirsTint;
  final Color text;
  final Color muted;
  final Color line;

  /// Zemin üstündeki vurgu metni ve simgeler.
  final Color accent;
  final Color danger;
  final Color ok;

  const Inks({
    required this.desk,
    required this.ours,
    required this.oursTint,
    required this.theirs,
    required this.theirsTint,
    required this.text,
    required this.muted,
    required this.line,
    required this.accent,
    required this.danger,
    required this.ok,
  });

  /// İki temada da değişmeyen renkler.
  static const carbon = Color(0xFF1A2BC3);
  static const carbonDeep = Color(0xFF101C8F);
  static const onCarbon = Color(0xFFFFFFFF);
  static const onCarbonMuted = Color(0xFFC9D0FF);
  static const stub = Color(0xFFFFDD33);
  static const onStub = Color(0xFF14183A);
  static const pink = Color(0xFFFFB9CB);
  static const mint = Color(0xFF7DF0BB);

  static const light = Inks(
    desk: Color(0xFFE9ECFF),
    ours: Color(0xFFFFFFFF),
    oursTint: Color(0xFFF3F5FF),
    theirs: Color(0xFFFFE3EA),
    theirsTint: Color(0xFFFFD3DE),
    text: Color(0xFF14183A),
    muted: Color(0xFF555B82),
    line: Color(0xFFCBD1F2),
    accent: carbon,
    danger: Color(0xFFB4123B),
    ok: Color(0xFF08703F),
  );

  static const dark = Inks(
    desk: Color(0xFF0B0F33),
    ours: Color(0xFF171E54),
    oursTint: Color(0xFF202966),
    theirs: Color(0xFF45203F),
    theirsTint: Color(0xFF572B4F),
    text: Color(0xFFF0F2FF),
    muted: Color(0xFFB0B7E6),
    line: Color(0xFF343E85),
    accent: Color(0xFFAFB9FF),
    danger: Color(0xFFFF93AB),
    ok: mint,
  );

  static Inks of(BuildContext context) => Theme.of(context).extension<Inks>()!;

  @override
  Inks copyWith() => this;

  @override
  Inks lerp(Inks? other, double t) => t < 0.5 || other == null ? this : other;
}

/// Tek aile, iki genişlik: başlıklar geniş ve ağır, tablo dar. Rakamlar her
/// yerde eş genişliktedir ki tutarlar alt alta hizalansın.
abstract final class Type {
  static TextStyle _archivo(double size, double weight, double width, {double? height, Color? color}) =>
      TextStyle(
        fontFamily: 'Archivo',
        fontSize: size,
        height: height,
        color: color,
        fontVariations: [FontVariation('wght', weight), FontVariation('wdth', width)],
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle display({Color? color, double size = 44}) =>
      _archivo(size, 820, 118, height: 1.02, color: color).copyWith(letterSpacing: -size * 0.022);
  static TextStyle title({Color? color, double size = 20}) =>
      _archivo(size, 760, 112, height: 1.15, color: color).copyWith(letterSpacing: -0.2);
  static TextStyle strong({Color? color, double size = 14}) =>
      _archivo(size, 680, 100, height: 1.3, color: color);
  static TextStyle body({Color? color, double size = 14}) =>
      _archivo(size, 430, 100, height: 1.45, color: color);
  static TextStyle cell({Color? color, double weight = 460}) =>
      _archivo(13.5, weight, 92, height: 1.35, color: color);
  static TextStyle amount({Color? color}) => _archivo(14, 640, 96, height: 1.3, color: color);
  static TextStyle small({Color? color, double weight = 500}) =>
      _archivo(12.5, weight, 98, height: 1.35, color: color);
}

ThemeData buildTheme(Brightness brightness) {
  final ink = brightness == Brightness.dark ? Inks.dark : Inks.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: Inks.carbon,
    brightness: brightness,
    primary: ink.accent,
    surface: ink.ours,
    onSurface: ink.text,
    error: ink.danger,
    outline: ink.line,
  );
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(4),
    borderSide: BorderSide(color: ink.line, width: 1.5),
  );
  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Archivo',
    scaffoldBackgroundColor: ink.desk,
    extensions: [ink],
    splashFactory: NoSplash.splashFactory,
    visualDensity: VisualDensity.standard,
    textTheme: TextTheme(
      bodyMedium: Type.body(color: ink.text),
      bodyLarge: Type.body(color: ink.text),
      titleMedium: Type.strong(color: ink.text),
      labelLarge: Type.strong(color: ink.text),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(color: Inks.onStub, borderRadius: BorderRadius.circular(3)),
      textStyle: Type.small(color: Colors.white),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: ink.ours,
      hintStyle: Type.body(color: ink.muted),
      labelStyle: Type.body(color: ink.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: BorderSide(color: ink.accent, width: 2)),
    ),
    checkboxTheme: CheckboxThemeData(
      side: BorderSide(color: ink.muted, width: 1.6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? ink.accent : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(ink.ours),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Inks.onStub : ink.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Inks.stub : ink.oursTint,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Inks.onStub : ink.muted,
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(ink.ours),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        textStyle: WidgetStatePropertyAll(Type.body()),
        foregroundColor: WidgetStatePropertyAll(ink.text),
        iconColor: WidgetStatePropertyAll(ink.accent),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(ink.muted.withValues(alpha: 0.5)),
      radius: const Radius.circular(2),
    ),
  );
}
