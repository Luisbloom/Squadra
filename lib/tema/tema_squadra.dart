import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Paletas de Squadra. Se elige al compilar con
/// `--dart-define=PALETA=volt|cesped|champions`; sin ella, `noche`.
/// Anton para titulares y cifras de marcador; Barlow para el texto.
abstract final class TemaSquadra {
  static const _paleta = String.fromEnvironment('PALETA');

  // Cabeceras y fondos de pista.
  static const pista = _paleta == 'volt'
      ? Color(0xFF2A2D33)
      : _paleta == 'cesped'
      ? Color(0xFF1F6B45)
      : _paleta == 'champions'
      ? Color(0xFF1E3CFF)
      : Color(0xFF2747A8);
  static const pistaProfunda = _paleta == 'volt'
      ? Color(0xFF16181C)
      : _paleta == 'cesped'
      ? Color(0xFF0F3B27)
      : _paleta == 'champions'
      ? Color(0xFF0A1A8A)
      : Color(0xFF13265F);
  static const pistaNoche = _paleta == 'volt'
      ? Color(0xFF0B0C0E)
      : _paleta == 'cesped'
      ? Color(0xFF062016)
      : _paleta == 'champions'
      ? Color(0xFF040B3A)
      : Color(0xFF0A1430);
  static const linea = Color(0xFFFFFFFF);

  static const fondo = _paleta == 'volt'
      ? Color(0xFF0B0C0E)
      : _paleta == 'cesped'
      ? Color(0xFF061A11)
      : _paleta == 'champions'
      ? Color(0xFF030828)
      : Color(0xFF0A1128);
  static const superficie = _paleta == 'volt'
      ? Color(0xFF16181C)
      : _paleta == 'cesped'
      ? Color(0xFF0C2A1C)
      : _paleta == 'champions'
      ? Color(0xFF0A1550)
      : Color(0xFF121C3D);
  static const elevada = _paleta == 'volt'
      ? Color(0xFF1F2228)
      : _paleta == 'cesped'
      ? Color(0xFF123724)
      : _paleta == 'champions'
      ? Color(0xFF102068)
      : Color(0xFF1B2852);
  static const borde = _paleta == 'volt'
      ? Color(0xFF2C3038)
      : _paleta == 'cesped'
      ? Color(0xFF1C4A32)
      : _paleta == 'champions'
      ? Color(0xFF1B2F86)
      : Color(0xFF263563);
  static const regla = _paleta == 'volt'
      ? Color(0xFF22252B)
      : _paleta == 'cesped'
      ? Color(0xFF15402B)
      : _paleta == 'champions'
      ? Color(0xFF132672)
      : Color(0xFF1E2B55);
  static const control = _paleta == 'volt'
      ? Color(0xFF434852)
      : _paleta == 'cesped'
      ? Color(0xFF2E6A4B)
      : _paleta == 'champions'
      ? Color(0xFF2C45A8)
      : Color(0xFF3A4B80);
  static const tinta = _paleta == 'volt'
      ? Color(0xFFF5F6F2)
      : _paleta == 'cesped'
      ? Color(0xFFF1F7F2)
      : _paleta == 'champions'
      ? Color(0xFFF2F5FF)
      : Color(0xFFF3F5FF);
  static const tenue = _paleta == 'volt'
      ? Color(0xFFA9ADB5)
      : _paleta == 'cesped'
      ? Color(0xFFA4C2B0)
      : _paleta == 'champions'
      ? Color(0xFFA6B2E8)
      : Color(0xFFA7B2D4);
  static const icono = _paleta == 'volt'
      ? Color(0xFF8B9099)
      : _paleta == 'cesped'
      ? Color(0xFF84A894)
      : _paleta == 'champions'
      ? Color(0xFF8394D6)
      : Color(0xFF8A97C2);

  // La acción principal y lo que hay que mirar.
  static const accion = _paleta == 'volt'
      ? Color(0xFFD7FF3A)
      : _paleta == 'cesped'
      ? Color(0xFFF2C14E)
      : _paleta == 'champions'
      ? Color(0xFF00D4FF)
      : Color(0xFFB5174A);
  static const sobreAccion = _paleta == 'volt'
      ? Color(0xFF0B0C0E)
      : _paleta == 'cesped'
      ? Color(0xFF1A1405)
      : _paleta == 'champions'
      ? Color(0xFF02122E)
      : Color(0xFFFFFFFF);
  static const acento = _paleta == 'volt'
      ? Color(0xFFD7FF3A)
      : _paleta == 'cesped'
      ? Color(0xFFF2C14E)
      : _paleta == 'champions'
      ? Color(0xFF00D4FF)
      : Color(0xFFF2385F);
  static const acentoSuave = _paleta == 'volt'
      ? Color(0xFF2B3313)
      : _paleta == 'cesped'
      ? Color(0xFF3A3112)
      : _paleta == 'champions'
      ? Color(0xFF0A2E5E)
      : Color(0xFF3A1534);
  static const acentoPista = _paleta == 'volt'
      ? Color(0xFFE8FF8A)
      : _paleta == 'cesped'
      ? Color(0xFFF8DC8F)
      : _paleta == 'champions'
      ? Color(0xFF7FE9FF)
      : Color(0xFFFF9BB0);
  static const acentoTinta = _paleta == 'volt'
      ? Color(0xFFE3FF7A)
      : _paleta == 'cesped'
      ? Color(0xFFFBE3A1)
      : _paleta == 'champions'
      ? Color(0xFF9FEFFF)
      : Color(0xFFFFC2CF);

  // Segundo acento: lo que se recibe y las cifras de marcador.
  static const destacado = _paleta == 'volt'
      ? Color(0xFFFF6A2B)
      : _paleta == 'cesped'
      ? Color(0xFF6FE3A8)
      : _paleta == 'champions'
      ? Color(0xFFFFD23F)
      : Color(0xFFE8A75C);
  static const error = Color(0xFFFF7A8A);
  static const errorSuave = Color(0xFF3A1220);

  static const degradadoPista = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [pista, pistaProfunda, pistaNoche],
    stops: [0, .55, 1],
  );

  static const titular = 'Anton';
  static const _fuente = 'Barlow';

  /// Fondo y tinta de cada persona, estables para su identificador.
  static (Color, Color) tonoPersona(String id) {
    final tono = (id.codeUnits.fold(0, (a, b) => a * 31 + b) % 6) * 60.0 + 10;
    return (
      HSLColor.fromAHSL(1, tono, .45, .26).toColor(),
      HSLColor.fromAHSL(1, tono, .85, .84).toColor(),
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
    brightness: Brightness.dark,
    fontFamily: _fuente,
    scaffoldBackgroundColor: fondo,
    canvasColor: fondo,
    splashFactory: InkSparkle.splashFactory,
    colorScheme: const ColorScheme.dark(
      primary: accion,
      onPrimary: sobreAccion,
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
      systemOverlayStyle: SystemUiOverlayStyle.light,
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
        borderSide: const BorderSide(color: acento, width: 2),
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
        backgroundColor: accion,
        foregroundColor: sobreAccion,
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
        foregroundColor: acentoPista,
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
        selectedBackgroundColor: accion,
        selectedForegroundColor: sobreAccion,
        foregroundColor: tenue,
        side: const BorderSide(color: elevada),
        shape: _forma,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: pistaNoche,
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
      linearTrackColor: elevada,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: elevada,
      contentTextStyle: const TextStyle(
        fontFamily: _fuente,
        fontSize: 15,
        color: tinta,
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
      checkColor: const WidgetStatePropertyAll(sobreAccion),
      fillColor: WidgetStateProperty.resolveWith(
        (estados) => estados.contains(WidgetState.selected) ? accion : null,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
  );
}
