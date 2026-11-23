import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Estilo «pista»: el suelo azul de una pista de fútbol sala, sus líneas
/// blancas y la banda naranja. Anton para títulos y cifras; Barlow para texto.
abstract final class TemaSquadra {
  // La pista: cabeceras, acceso y botón principal.
  static const pista = Color(0xFF1F4FD8);
  static const pistaProfunda = Color(0xFF0E2A8A);
  static const pistaNoche = Color(0xFF081A5C);
  static const linea = Color(0xFFFFFFFF);

  static const fondo = Color(0xFFF2F4FA);
  static const superficie = Color(0xFFFFFFFF);
  static const elevada = Color(0xFFE8ECF7);
  static const borde = Color(0xFFDCE2F0);
  static const regla = Color(0xFFEAEEF7);
  static const control = Color(0xFFC3CCE0);
  static const tinta = Color(0xFF0C1633);
  static const tenue = Color(0xFF4A5675);
  static const icono = Color(0xFF6D7898);

  // La banda naranja: lo que hay que mirar (saldo, aviso, selección).
  static const acento = Color(0xFFFF7A1A);
  static const acentoSuave = Color(0xFFFFEEDF);
  static const acentoPista = Color(0xFFFFD2B0);
  static const acentoTinta = Color(0xFF8A3300);
  static const error = Color(0xFFC0182A);
  static const errorSuave = Color(0xFFFFF1F2);

  static const degradadoPista = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [pista, pistaProfunda, pistaNoche],
    stops: [0, .6, 1],
  );

  static const titular = 'Anton';
  static const _fuente = 'Barlow';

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
      primary: pista,
      onPrimary: linea,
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
      displaySmall: TextStyle(
        fontFamily: titular,
        fontSize: 44,
        height: 1.02,
        letterSpacing: .2,
        color: tinta,
      ),
      headlineLarge: TextStyle(
        fontFamily: titular,
        fontSize: 36,
        height: 1.05,
        letterSpacing: .2,
        color: tinta,
      ),
      headlineMedium: TextStyle(
        fontFamily: titular,
        fontSize: 30,
        height: 1.08,
        letterSpacing: .2,
        color: tinta,
      ),
      headlineSmall: TextStyle(
        fontFamily: titular,
        fontSize: 24,
        height: 1.1,
        letterSpacing: .2,
        color: tinta,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: tinta,
      ),
      titleMedium: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: tinta,
      ),
      titleSmall: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: tenue,
      ),
      bodyLarge: TextStyle(fontSize: 17, height: 1.45, color: tinta),
      bodyMedium: TextStyle(fontSize: 16, height: 1.45, color: tinta),
      bodySmall: TextStyle(fontSize: 14, height: 1.4, color: tenue),
      labelLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      labelMedium: TextStyle(fontSize: 14, color: tenue),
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
        borderSide: const BorderSide(color: pista, width: 2),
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
        backgroundColor: pista,
        foregroundColor: linea,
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
        foregroundColor: pista,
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
        (estados) => estados.contains(WidgetState.selected) ? pista : null,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
  );
}
