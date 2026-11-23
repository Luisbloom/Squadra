import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class TemaSquadra {
  static const noche = Color(0xFF0A1226);
  static const panel = Color(0xFF172340);
  static const borde = Color(0xFF657693);
  static const plata = Color(0xFFD4DDEE);
  static const blanco = Color(0xFFFAFBFF);
  static const coral = Color(0xFFFF91AA);
  static const carmesi = Color(0xFF9C294F);
  static const hielo = Color(0xFFC5DCFF);
  static const _error = Color(0xFFFFB8C2);

  static const _titular = TextStyle(
    fontFamily: 'Barlow Condensed',
    fontWeight: FontWeight.w800,
    color: blanco,
    height: 1.04,
    letterSpacing: -.5,
  );
  static final _contorno = OutlineInputBorder(
    borderRadius: BorderRadius.circular(9),
    borderSide: const BorderSide(color: borde),
  );
  static final _focoBoton = WidgetStateProperty.resolveWith<BorderSide?>(
    (estados) => estados.contains(WidgetState.focused)
        ? const BorderSide(color: hielo, width: 2)
        : null,
  );
  static final tema = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: noche,
    canvasColor: noche,
    colorScheme: const ColorScheme.dark(
      primary: coral,
      onPrimary: noche,
      primaryContainer: carmesi,
      onPrimaryContainer: blanco,
      secondary: hielo,
      onSecondary: noche,
      surface: panel,
      onSurface: blanco,
      onSurfaceVariant: plata,
      error: _error,
      outline: Color(0xFF98A7C0),
      outlineVariant: borde,
    ),
    textTheme: TextTheme(
      displayLarge: _titular.copyWith(fontSize: 84),
      headlineLarge: _titular.copyWith(fontSize: 42),
      headlineMedium: _titular.copyWith(fontSize: 34),
      titleLarge: _titular.copyWith(fontSize: 33, fontStyle: FontStyle.italic),
      titleMedium: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: blanco,
      ),
      labelLarge: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: plata,
      ),
      bodyLarge: const TextStyle(fontSize: 17, height: 1.45, color: blanco),
      bodyMedium: const TextStyle(fontSize: 16, height: 1.45, color: blanco),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: noche,
      foregroundColor: blanco,
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xBB0B1429),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
      labelStyle: const TextStyle(color: plata),
      helperMaxLines: 3,
      errorMaxLines: 4,
      errorStyle: const TextStyle(color: _error),
      border: _contorno,
      enabledBorder: _contorno,
      focusedBorder: _contorno.copyWith(
        borderSide: const BorderSide(color: hielo, width: 2),
      ),
      errorBorder: _contorno.copyWith(
        borderSide: const BorderSide(color: _error),
      ),
      focusedErrorBorder: _contorno.copyWith(
        borderSide: const BorderSide(color: _error, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        foregroundColor: blanco,
        backgroundColor: carmesi,
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ).copyWith(side: _focoBoton),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: hielo,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ).copyWith(side: _focoBoton),
    ),
    dividerTheme: const DividerThemeData(color: borde, thickness: 1),
  );
}
