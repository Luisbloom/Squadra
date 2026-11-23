import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Estilo «accent ladder»: la frambuesa solo en marcas pequeñas y sus tintes
/// pálidos en las áreas. Sin sombras ni degradados.
abstract final class TemaSquadra {
  static const fondo = Color(0xFFFBF7F8);
  static const superficie = Color(0xFFFFFFFF);
  static const elevada = Color(0xFFF6F0F2);
  static const borde = Color(0xFFEFE6E9);
  static const regla = Color(0xFFF4EEF0);
  static const control = Color(0xFFD9CDD1);
  static const tinta = Color(0xFF1A1416);
  static const tenue = Color(0xFF5F5458);
  static const icono = Color(0xFF8A7D82);
  static const acento = Color(0xFFB8336A);
  static const acentoSuave = Color(0xFFFDF2F7);
  static const acentoPista = Color(0xFFF8DBE8);
  static const acentoTinta = Color(0xFF6B1D3E);
  static const error = Color(0xFFA11D23);
  static const errorSuave = Color(0xFFFFF7F6);

  static const _fuente = 'DM Sans';

  /// Fondo pálido y tinta de cada persona, estables para su identificador.
  static (Color, Color) tonoPersona(String id) {
    final tono = (id.codeUnits.fold(0, (a, b) => a * 31 + b) % 6) * 60.0 + 10;
    return (
      HSLColor.fromAHSL(1, tono, .6, .94).toColor(),
      HSLColor.fromAHSL(1, tono, .55, .3).toColor(),
    );
  }

  static const cifras = [FontFeature.tabularFigures()];

  static final _contorno = OutlineInputBorder(
    borderRadius: BorderRadius.circular(6),
    borderSide: const BorderSide(color: control),
  );
  static final _forma = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(6),
  );

  static final tema = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: _fuente,
    scaffoldBackgroundColor: fondo,
    canvasColor: fondo,
    splashFactory: InkSparkle.splashFactory,
    colorScheme: const ColorScheme.light(
      primary: tinta,
      onPrimary: superficie,
      primaryContainer: acentoSuave,
      onPrimaryContainer: acentoTinta,
      secondary: acento,
      onSecondary: superficie,
      secondaryContainer: acentoSuave,
      onSecondaryContainer: acentoTinta,
      tertiary: acento,
      surface: superficie,
      onSurface: tinta,
      onSurfaceVariant: tenue,
      surfaceContainerLowest: superficie,
      surfaceContainerLow: fondo,
      surfaceContainer: elevada,
      surfaceContainerHigh: elevada,
      surfaceContainerHighest: elevada,
      error: error,
      onError: superficie,
      errorContainer: errorSuave,
      onErrorContainer: error,
      outline: control,
      outlineVariant: borde,
    ),
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        letterSpacing: -.6,
        height: 1.1,
        color: tinta,
      ),
      headlineMedium: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -.5,
        height: 1.15,
        color: tinta,
      ),
      headlineSmall: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -.4,
        color: tinta,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: tinta,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: tinta,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: tenue,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 1.45, color: tinta),
      bodyMedium: TextStyle(fontSize: 15, height: 1.45, color: tinta),
      bodySmall: TextStyle(fontSize: 13, height: 1.4, color: tenue),
      labelLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      labelMedium: TextStyle(fontSize: 13, color: tenue),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: fondo,
      foregroundColor: tinta,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    cardTheme: CardThemeData(
      color: superficie,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: borde),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      tileColor: superficie,
      iconColor: icono,
      subtitleTextStyle: TextStyle(fontSize: 13, color: tenue),
    ),
    dividerTheme: const DividerThemeData(color: regla, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: superficie,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      labelStyle: const TextStyle(color: tenue),
      floatingLabelStyle: const TextStyle(color: tinta),
      helperMaxLines: 3,
      errorMaxLines: 4,
      errorStyle: const TextStyle(color: error, fontSize: 13),
      border: _contorno,
      enabledBorder: _contorno,
      focusedBorder: _contorno.copyWith(
        borderSide: const BorderSide(color: tinta, width: 1.5),
      ),
      errorBorder: _contorno.copyWith(
        borderSide: const BorderSide(color: error),
      ),
      focusedErrorBorder: _contorno.copyWith(
        borderSide: const BorderSide(color: error, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: tinta,
        foregroundColor: superficie,
        disabledBackgroundColor: control,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: _forma,
        textStyle: const TextStyle(
          fontFamily: _fuente,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: tinta,
        backgroundColor: superficie,
        side: const BorderSide(color: control),
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: _forma,
        textStyle: const TextStyle(
          fontFamily: _fuente,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: acento,
        minimumSize: const Size(48, 48),
        shape: _forma,
        textStyle: const TextStyle(
          fontFamily: _fuente,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: tinta,
        minimumSize: const Size.square(44),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: superficie,
      selectedColor: acentoSuave,
      disabledColor: elevada,
      side: WidgetStateBorderSide.resolveWith(
        (estados) => estados.contains(WidgetState.selected)
            ? const BorderSide(color: acentoSuave)
            : const BorderSide(color: borde),
      ),
      labelStyle: WidgetStateTextStyle.resolveWith(
        (estados) => estados.contains(WidgetState.selected)
            ? const TextStyle(
                fontFamily: _fuente,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: acentoTinta,
              )
            : const TextStyle(fontFamily: _fuente, fontSize: 14, color: tinta),
      ),
      iconTheme: const IconThemeData(color: icono, size: 18),
      showCheckmark: false,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: elevada,
        selectedBackgroundColor: superficie,
        selectedForegroundColor: tinta,
        foregroundColor: tenue,
        side: const BorderSide(color: elevada),
        shape: _forma,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: superficie,
      surfaceTintColor: Colors.transparent,
      indicatorColor: acentoSuave,
      elevation: 0,
      height: 64,
      labelTextStyle: WidgetStateTextStyle.resolveWith(
        (estados) => TextStyle(
          fontFamily: _fuente,
          fontSize: 12,
          fontWeight: estados.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w400,
          color: estados.contains(WidgetState.selected) ? tinta : tenue,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (estados) => IconThemeData(
          color: estados.contains(WidgetState.selected) ? acento : icono,
        ),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: acento,
      linearTrackColor: acentoPista,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: tinta,
      contentTextStyle: const TextStyle(
        fontFamily: _fuente,
        fontSize: 15,
        color: superficie,
      ),
      actionTextColor: acentoPista,
      behavior: SnackBarBehavior.floating,
      shape: _forma,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: superficie,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: superficie,
      surfaceTintColor: Colors.transparent,
    ),
    timePickerTheme: const TimePickerThemeData(backgroundColor: superficie),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (estados) => estados.contains(WidgetState.selected) ? acento : null,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
  );
}
