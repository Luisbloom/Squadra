import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/configuracion/servicio_arranque.dart';
import 'package:squadra/main.dart';

void main() {
  for (final (nombre, tamano) in [
    ('móvil', const Size(360, 740)),
    ('web', const Size(1280, 800)),
  ]) {
    testWidgets(
      'Muestra el arranque en $nombre antes y después de inicializar',
      (tester) async {
        ajustarPantalla(tester, tamano);
        final inicio = Completer<void>();
        await tester.pumpWidget(
          Squadra(
            destino: const Text('Área de cuenta'),
            inicializar: () => inicio.future,
          ),
        );
        await tester.pump();
        expect(find.text('SQUADRA'), findsOneWidget);
        expect(find.text('Preparando Squadra…'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        inicio.complete();
        await tester.pumpAndSettle();
        expect(find.text('Área de cuenta'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Un error de arranque admite un único reintento simultáneo', (
    tester,
  ) async {
    var intentos = 0;
    final segundo = Completer<void>();
    await tester.pumpWidget(
      Squadra(
        destino: const Text('Área de cuenta'),
        inicializar: () async {
          if (++intentos == 1) throw StateError('detalle interno');
          await segundo.future;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No se pudo iniciar Squadra'), findsOneWidget);
    expect(find.textContaining('detalle interno'), findsNothing);
    final boton = find.text('Reintentar');
    await tester.ensureVisible(boton);
    await tester.tap(boton);
    await tester.tap(boton);
    await tester.pump();
    expect(intentos, 2);
    expect(find.text('Preparando Squadra…'), findsOneWidget);
    segundo.complete();
    await tester.pumpAndSettle();
    expect(find.text('Área de cuenta'), findsOneWidget);
  });

  testWidgets('Indica cómo corregir la configuración con texto ampliado', (
    tester,
  ) async {
    ajustarPantalla(tester, const Size(320, 570));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      Squadra(
        destino: const Text('Área de cuenta'),
        inicializar: () async {
          const ConfiguracionSupabase(url: '', clavePublicable: '').validar();
        },
      ),
    );
    await tester.pumpAndSettle();
    final mensaje = find.textContaining('SUPABASE_URL');
    await tester.scrollUntilVisible(mensaje, 160);
    expect(mensaje, findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test(
    'La configuración acepta una clave publicable y rechaza valores inválidos',
    () {
      const url = 'https://club.example.org';
      const clavePublicable = 'sb_publishable_ejemplo';
      expect(
        const ConfiguracionSupabase(
          url: url,
          clavePublicable: clavePublicable,
        ).validar,
        returnsNormally,
      );
      for (final clave in [
        '',
        'sb_secret_ejemplo',
        'sb_publishable_',
        'valor',
      ]) {
        expect(
          ConfiguracionSupabase(url: url, clavePublicable: clave).validar,
          throwsA(isA<ErrorConfiguracion>()),
        );
      }
      // HTTP solo vale para el Supabase local de la demo.
      for (final urlLocal in [
        'http://127.0.0.1:55321',
        'http://localhost:55321',
      ]) {
        expect(
          ConfiguracionSupabase(
            url: urlLocal,
            clavePublicable: clavePublicable,
          ).validar,
          returnsNormally,
        );
      }
      for (final urlInvalida in [
        '',
        'https:/sin-host',
        'http://club.example.org',
        'http://192.168.1.10:55321',
        'https://usuario@club.example.org',
      ]) {
        expect(
          ConfiguracionSupabase(
            url: urlInvalida,
            clavePublicable: clavePublicable,
          ).validar,
          throwsA(isA<ErrorConfiguracion>()),
        );
      }
    },
  );
}

void ajustarPantalla(WidgetTester tester, Size tamano) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = tamano;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}
