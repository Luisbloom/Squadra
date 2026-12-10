import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Estilo de Squadra: la carpeta del entrenador sobre gris pizarra, con un
/// color por sección (lleno en la portada, como acento dentro de cada una) y
/// el dorado de las cartas para las acciones generales. Anton para titulares,
/// Teko para cifras de marcador, Kalam para lo escrito a mano y Barlow para
/// el texto.
abstract final class TemaSquadra {
  // La carpeta y sus hojas.
  static const pista = Color(0xFF2B3038);
  static const pistaProfunda = Color(0xFF22262D);
  static const pistaNoche = Color(0xFF14171C);
  static const barraNoche = Color(0xFF0E1013);
  static const sobreSeccion = Color(0xFF0E1013);
  static const linea = Color(0xFFFFFFFF);

  static const fondo = Color(0xFF14171C);
  static const superficie = Color(0xFF1B1E24);
  static const elevada = Color(0xFF22262D);
  static const borde = Color(0xFF2C313A);
  static const regla = Color(0xFF262A31);
  static const control = Color(0xFF3A404A);
  static const tinta = Color(0xFFECEEF2);
  static const tenue = Color(0xFF9AA1AD);
  static const icono = Color(0xFF7D8591);

  // El dorado de las cartas: acciones que no pertenecen a una sección.
  static const accion = Color(0xFFE8C25A);
  static const sobreAccion = Color(0xFF1A1405);
  static const acento = Color(0xFFE8C25A);
  static const acentoSuave = Color(0xFF3A3112);
  static const acentoPista = Color(0xFFF3DC93);
  static const acentoTinta = Color(0xFFF6E3A6);

  // Saldos: lo que se recibe y lo que se aporta.
  static const destacado = Color(0xFF5FE08A);
  static const negativo = Color(0xFFFF7B72);
  static const error = Color(0xFFFF7A8A);
  static const errorSuave = Color(0xFF3A1220);

  // Un color por sección.
  static const colorAgenda = Color(0xFF3D8BFD);
  static const colorGastos = Color(0xFF2FBF8A);
  static const colorBalance = Color(0xFFE8743B);
  static const colorPlantilla = Color(0xFF8B6CF0);
  static const colorDocumentos = Color(0xFFE0569B);

  static const marcador = 'Teko';
  static const mano = 'Kalam';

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
      selectedColor: pista,
      disabledColor: elevada,
      side: WidgetStateBorderSide.resolveWith(
        (estados) => estados.contains(WidgetState.selected)
            ? const BorderSide(color: accion)
            : const BorderSide(color: borde),
      ),
      // El chip fusiona este estilo con el suyo y pierde un
      // WidgetStateTextStyle; un WidgetStateColor sí lo resuelve.
      labelStyle: TextStyle(
        fontFamily: _fuente,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith(
          (estados) =>
              estados.contains(WidgetState.selected) ? acentoTinta : tinta,
        ),
      ),
      iconTheme: const IconThemeData(color: icono, size: 18),
      showCheckmark: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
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
    // Barra de desplazamiento fina y del tono de los controles: la gris
    // clara por defecto destacaba sobre el fondo oscuro.
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (estados) =>
            estados.contains(WidgetState.dragged) ||
                estados.contains(WidgetState.hovered)
            ? icono
            : control,
      ),
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(6),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: elevada,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borde),
      ),
      textStyle: const TextStyle(
        fontFamily: _fuente,
        fontSize: 13,
        color: tinta,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      waitDuration: const Duration(milliseconds: 400),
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
