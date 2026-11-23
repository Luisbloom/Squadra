// Recorrido contra el proyecto Supabase real con las cuentas de prueba.
// Necesita configuracion/local.json y configuracion/cuentas_prueba.json (fuera del repositorio).
// Ejecutar (PowerShell): $env:SQUADRA_SUPABASE='1'; flutter test test/supabase
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic>? _leer(String ruta) {
  final archivo = File(ruta);
  return archivo.existsSync() ? jsonDecode(archivo.readAsStringSync()) : null;
}

final _proyecto = _leer('configuracion/local.json');
final _cuentas = _leer('configuracion/cuentas_prueba.json');

Future<SupabaseClient> _entrar(String clave) async {
  final cliente = SupabaseClient(
    _proyecto!['SUPABASE_URL'] as String,
    _proyecto!['SUPABASE_PUBLISHABLE_KEY'] as String,
  );
  await cliente.auth.signInWithPassword(
    // Cuentas solo para pruebas, para no llenar de temporadas las de la demo.
    email: (_cuentas!['prueba'] as Map)[clave] as String,
    password: _cuentas!['clave'] as String,
  );
  return cliente;
}

DateTime _dia(int desdeHoy) {
  final hoy = DateTime.now();
  return DateTime(hoy.year, hoy.month, hoy.day + desdeHoy);
}

void main() {
  final omitir = Platform.environment['SQUADRA_SUPABASE'] != '1'
      ? 'Prueba contra Supabase real: define SQUADRA_SUPABASE=1'
      : _proyecto == null || _cuentas == null
      ? 'Faltan configuracion/local.json o configuracion/cuentas_prueba.json'
      : false;

  test(
    'recorrido de temporada, invitaciones, permisos y agenda en directo',
    () async {
      final lucia = await _entrar('responsable');
      final ana = await _entrar('capitana');
      final marcos = await _entrar('jugador');
      addTearDown(() async {
        for (final c in [lucia, ana, marcos]) {
          await c.auth.signOut(scope: SignOutScope.local);
          await c.dispose();
        }
      });
      final idLucia = lucia.auth.currentUser!.id;
      final idAna = ana.auth.currentUser!.id;
      final idMarcos = marcos.auth.currentUser!.id;

      // Lucía crea la temporada y queda como responsable.
      final temporadas = TemporadasSupabase(cliente: lucia);
      final datos = DatosTemporada(
        nombre: 'Prueba automática ${DateTime.now().toIso8601String()}',
        equipo: 'Squadra FS',
        sede: 'Pabellón Municipal',
        inicio: _dia(0),
        fin: _dia(60),
      );
      final temporada = await temporadas.crear(idLucia, datos);
      // Se archiva siempre, aunque la prueba falle, para no ensuciar la lista activa.
      addTearDown(() => temporadas.archivar(idLucia, temporada, true));
      final creada = await temporadas.leer(idLucia, temporada);
      expect(creada.cargo, 'responsable');
      expect(
        (await temporadas.listar(idLucia)).map((t) => t.id),
        contains(temporada),
      );

      // Marcos usa el código emitido para Ana: se rechaza y sigue pendiente.
      final equipoLucia = EquipoSupabase(cliente: lucia);
      final codigoAna = nuevoIdentificador();
      await equipoLucia.crear(
        idLucia,
        temporada,
        (_cuentas!['prueba'] as Map)['capitana'] as String,
        'capitan',
        codigoAna,
      );
      await expectLater(
        EquipoSupabase(cliente: marcos).aceptar(idMarcos, codigoAna),
        throwsA(
          isA<PostgrestException>().having(
            (e) => e.message,
            'mensaje',
            'La invitación pertenece a otra cuenta.',
          ),
        ),
      );
      expect(
        (await equipoLucia.invitaciones(idLucia, temporada)).single.estado,
        'pendiente',
      );

      // Ana acepta desde dos dispositivos casi a la vez: una sola membresía.
      final ana2 = await _entrar('capitana');
      addTearDown(ana2.dispose);
      await Future.wait([
        EquipoSupabase(cliente: ana).aceptar(idAna, codigoAna),
        EquipoSupabase(cliente: ana2).aceptar(idAna, codigoAna),
      ]);
      final codigoMarcos = nuevoIdentificador();
      await equipoLucia.crear(
        idLucia,
        temporada,
        (_cuentas!['prueba'] as Map)['jugador'] as String,
        'jugador',
        codigoMarcos,
      );
      await EquipoSupabase(cliente: marcos).aceptar(idMarcos, codigoMarcos);
      final miembros = await equipoLucia.miembros(idLucia, temporada);
      expect(miembros.where((m) => m.usuarioId == idAna), hasLength(1));
      expect(
        {for (final m in miembros) m.usuarioId: m.cargo},
        {idLucia: 'responsable', idAna: 'capitan', idMarcos: 'jugador'},
      );

      // Ficha: el responsable edita a cualquiera y cada miembro la suya.
      await equipoLucia.cambiarFicha(
        idLucia,
        temporada,
        idAna,
        posicion: 'pivot',
        dorsal: 10,
      );
      final equipoMarcos = EquipoSupabase(cliente: marcos);
      await equipoMarcos.cambiarFicha(
        idMarcos,
        temporada,
        idMarcos,
        posicion: 'ala',
        dorsal: 11,
      );
      await expectLater(
        equipoMarcos.cambiarFicha(idMarcos, temporada, idAna, dorsal: 7),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(
        equipoMarcos.cambiarFicha(idMarcos, temporada, idMarcos, dorsal: 10),
        throwsA(
          isA<PostgrestException>().having(
            (e) => e.message,
            'mensaje',
            'Ese dorsal ya lo lleva otro miembro.',
          ),
        ),
      );
      final fichas = {
        for (final m in await equipoMarcos.miembros(idMarcos, temporada))
          m.usuarioId: (m.posicion, m.dorsal),
      };
      expect(fichas[idAna], ('pivot', 10));
      expect(fichas[idMarcos], ('ala', 11));

      // Lucía vigila la agenda mientras Ana crea y cambia el pabellón.
      final eventos = StreamIterator(
        AgendaSupabase(cliente: lucia).vigilar(idLucia, temporada),
      );
      addTearDown(eventos.cancel);
      // El canal avisa al unirse y otra vez cuando la réplica está lista.
      Future<EventoAgenda> siguiente() async {
        do {
          expect(
            await eventos.moveNext().timeout(const Duration(seconds: 15)),
            isTrue,
          );
        } while (eventos.current == EventoAgenda.conectada);
        return eventos.current;
      }

      expect(
        await eventos.moveNext().timeout(const Duration(seconds: 15)),
        isTrue,
      );
      expect(eventos.current, EventoAgenda.conectada);
      await Future<void>.delayed(const Duration(seconds: 2));
      final agendaAna = AgendaSupabase(cliente: ana);
      final entrenamiento = Actividad(
        id: nuevoIdentificador(),
        autorId: idAna,
        titulo: 'Entrenamiento',
        fecha: _dia(7),
        inicio: '19:00',
        categoria: CategoriaActividad.entrenamiento,
        pabellon: 'Pabellón Municipal',
      );
      await agendaAna.guardar(idAna, temporada, entrenamiento, editar: false);
      expect(await siguiente(), EventoAgenda.revision);
      await agendaAna.guardar(
        idAna,
        temporada,
        Actividad(
          id: entrenamiento.id,
          autorId: idAna,
          titulo: entrenamiento.titulo,
          fecha: entrenamiento.fecha,
          inicio: entrenamiento.inicio,
          categoria: entrenamiento.categoria,
          pabellon: 'Polideportivo Norte',
        ),
        editar: true,
      );
      expect(await siguiente(), EventoAgenda.revision);
      expect(
        (await AgendaSupabase(
          cliente: lucia,
        ).listar(idLucia, temporada)).single.pabellon,
        'Polideportivo Norte',
      );

      // Marcos, lector, intenta actualizar la actividad directamente.
      await expectLater(
        marcos
            .from('actividades')
            .update({'titulo': 'Cambiado'})
            .eq('id', entrenamiento.id),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(
        AgendaSupabase(cliente: marcos)
            .guardar(idMarcos, temporada, entrenamiento, editar: true),
        throwsA(isA<PostgrestException>()),
      );
      expect(
        (await AgendaSupabase(
          cliente: marcos,
        ).listar(idMarcos, temporada)).single.titulo,
        'Entrenamiento',
      );

      // El cambio de cargo se aplica al siguiente intento de escritura.
      await equipoLucia.cambiarCargo(idLucia, temporada, idAna, 'jugador');
      await expectLater(
        agendaAna.eliminar(idAna, temporada, entrenamiento.id),
        throwsA(isA<PostgrestException>()),
      );
      await equipoLucia.cambiarCargo(idLucia, temporada, idAna, 'capitan');

      // Gastos: 10 € a partes iguales entre los tres, en orden de selección.
      final gastosLucia = GastosSupabase(cliente: lucia);
      Gasto gasto(
        String id,
        int importe,
        List<String> personas, {
        List<int>? partes,
      }) => Gasto(
        id: id,
        autorId: idLucia,
        pagadorId: idLucia,
        concepto: 'Balones',
        importe: importe,
        fecha: _dia(1),
        categoria: CategoriaGasto.balones,
        personalizado: partes != null,
        partes: [
          for (final (i, p) in personas.indexed)
            (usuarioId: p, importe: partes?[i] ?? 0),
        ],
      );
      final balones = nuevoIdentificador();
      await gastosLucia.guardar(
        idLucia,
        temporada,
        gasto(balones, 1000, [idMarcos, idAna, idLucia]),
        editar: false,
      );
      final leidos = await GastosSupabase(cliente: marcos)
          .listar(idMarcos, temporada);
      expect(leidos.single.partes, [
        (usuarioId: idMarcos, importe: 334),
        (usuarioId: idAna, importe: 333),
        (usuarioId: idLucia, importe: 333),
      ]);

      // 20 € con un reparto de 19,99 €: rechazado y sin registros parciales.
      await expectLater(
        gastosLucia.guardar(
          idLucia,
          temporada,
          gasto(
            nuevoIdentificador(),
            2000,
            [idAna, idLucia],
            partes: [1000, 999],
          ),
          editar: false,
        ),
        throwsA(
          isA<PostgrestException>().having(
            (e) => e.message,
            'mensaje',
            'Los importes del reparto deben sumar exactamente el total.',
          ),
        ),
      );
      // Tampoco al editar: el gasto conserva su reparto anterior.
      await expectLater(
        gastosLucia.guardar(
          idLucia,
          temporada,
          gasto(balones, 2000, [idAna, idLucia], partes: [1000, 999]),
          editar: true,
        ),
        throwsA(isA<PostgrestException>()),
      );
      final despues = await gastosLucia.listar(idLucia, temporada);
      expect(despues, hasLength(1));
      expect(despues.single.importe, 1000);
      expect(despues.single.partes.map((p) => p.importe), [334, 333, 333]);

      // El balance calculado en Dart coincide con la vista saldos de Supabase.
      final vista = await marcos
          .from('saldos')
          .select('usuario_id,pagado_centimos,asignado_centimos,saldo_centimos')
          .eq('temporada_id', temporada);
      final calculado = calcularBalance(despues, [idLucia, idAna, idMarcos]);
      expect(
        {
          for (final f in vista)
            f['usuario_id']: (
              (f['pagado_centimos'] as num).toInt(),
              (f['asignado_centimos'] as num).toInt(),
              (f['saldo_centimos'] as num).toInt(),
            ),
        },
        {
          for (final f in calculado)
            f.usuarioId: (f.pagado, f.asignado, f.saldo),
        },
      );
      expect(calculado.fold(0, (s, f) => s + f.saldo), 0);

      // El jugador puede leer el gasto pero no escribirlo.
      await expectLater(
        GastosSupabase(cliente: marcos).eliminar(idMarcos, temporada, balones),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(
        marcos.from('repartos').delete().eq('gasto_id', balones),
        throwsA(isA<PostgrestException>()),
      );
      expect(await gastosLucia.listar(idLucia, temporada), hasLength(1));

      // Recortar las fechas dejando fuera la actividad se rechaza.
      await expectLater(
        temporadas.editar(
          idLucia,
          temporada,
          DatosTemporada(
            nombre: datos.nombre,
            equipo: datos.equipo,
            sede: datos.sede,
            inicio: datos.inicio,
            fin: _dia(3),
          ),
        ),
        throwsA(isA<PostgrestException>()),
      );

      // Archivada: lectura sí, escritura no; después se reactiva.
      await temporadas.archivar(idLucia, temporada, true);
      await expectLater(
        agendaAna.eliminar(idAna, temporada, entrenamiento.id),
        throwsA(isA<PostgrestException>()),
      );
      expect(await agendaAna.listar(idAna, temporada), hasLength(1));
      await temporadas.archivar(idLucia, temporada, false);
      await agendaAna.eliminar(idAna, temporada, entrenamiento.id);
      expect(await siguiente(), EventoAgenda.revision);
    },
    skip: omitir,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
