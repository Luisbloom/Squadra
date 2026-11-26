// Recorrido contra el proyecto Supabase real con las cuentas de prueba.
// Necesita configuracion/local.json y configuracion/cuentas_prueba.json (fuera del repositorio).
// Ejecutar (PowerShell): $env:SQUADRA_SUPABASE='1'; flutter test test/supabase
@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/cuenta/servicio_foto.dart';
import 'package:squadra/documentos/documento.dart';
import 'package:squadra/documentos/servicio_documentos.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic>? _leer(String ruta) {
  final archivo = File(ruta);
  return archivo.existsSync() ? jsonDecode(archivo.readAsStringSync()) : null;
}

final _proyecto = _leer('configuracion/local.json');
final _cuentas = _leer('configuracion/cuentas_prueba.json');

Future<SupabaseClient> _entrar(String clave, {bool demo = false}) async {
  final cliente = SupabaseClient(
    _proyecto!['SUPABASE_URL'] as String,
    _proyecto!['SUPABASE_PUBLISHABLE_KEY'] as String,
  );
  await cliente.auth.signInWithPassword(
    // Cuentas solo para pruebas, para no llenar de temporadas las de la demo.
    email: ((demo ? _cuentas : _cuentas!['prueba']) as Map)[clave] as String,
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

      // Retrato personal compartido entre compañeros de temporada.
      final fotosAna = FotosSupabase(cliente: ana);
      final fotosMarcos = FotosSupabase(cliente: marcos);
      final nora = await _entrar('ajena', demo: true);
      addTearDown(nora.dispose);
      // La cuenta de integración debe empezar sin foto. No sustituir un
      // retrato que haya dejado alguien en esta cuenta compartida.
      expect(await fotosAna.revision(idAna), isNull);
      final muestra = img.Image(width: 12, height: 12);
      final primera = img.encodeJpg(muestra);
      final revisionUno = await fotosAna.guardar(idAna, primera);
      addTearDown(() => fotosAna.quitar(idAna));
      expect(await fotosMarcos.leer(idAna, revisionUno), primera);
      await expectLater(
        FotosSupabase(cliente: nora).leer(idAna, revisionUno),
        throwsA(isA<StorageException>()),
      );
      await expectLater(
        marcos.storage
            .from('fotos-perfil')
            .uploadBinary(
              '$idAna.jpg',
              primera,
              fileOptions: const FileOptions(
                contentType: 'image/jpeg',
                upsert: true,
              ),
            ),
        throwsA(isA<StorageException>()),
      );
      img.fill(muestra, color: img.ColorRgb8(200, 30, 0));
      final segunda = img.encodeJpg(muestra);
      final revisionDos = await fotosAna.guardar(idAna, segunda);
      expect(revisionDos, isNot(revisionUno));
      expect(await fotosMarcos.leer(idAna, revisionDos), segunda);
      expect(await fotosAna.revision(idAna), revisionDos);
      await fotosAna.quitar(idAna);
      expect(await fotosAna.revision(idAna), isNull);
      await expectLater(
        fotosMarcos.leer(idAna, revisionDos),
        throwsA(isA<StorageException>()),
      );

      // Ficha deportiva: el responsable edita a cualquiera y cada miembro la suya.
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

      // Alineación: solo responsable y editores; un puesto ocupado se rechaza
      // y un cambio con el banquillo deja a cada uno en su sitio.
      Future<Map<String, String?>> puestos() async => {
        for (final m in await equipoLucia.miembros(idLucia, temporada))
          m.usuarioId: m.puesto,
      };
      await equipoLucia.cambiarAlineacion(idLucia, temporada, idAna, 'pivot');
      await expectLater(
        equipoMarcos.cambiarAlineacion(idMarcos, temporada, idMarcos, 'ala'),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(
        equipoLucia.cambiarAlineacion(idLucia, temporada, idMarcos, 'pivot'),
        throwsA(
          isA<PostgrestException>().having(
            (e) => e.message,
            'mensaje',
            'Ese puesto ya está ocupado.',
          ),
        ),
      );
      await equipoLucia.cambiarAlineacion(
        idLucia,
        temporada,
        idMarcos,
        'pivot',
        por: idAna,
      );
      expect((await puestos())[idMarcos], 'pivot');
      expect((await puestos())[idAna], isNull);
      // Al banquillo y «Completar alineación» coloca a cada uno en lo suyo.
      await equipoLucia.cambiarAlineacion(idLucia, temporada, idMarcos, null);
      expect(await equipoLucia.completarAlineacion(idLucia, temporada), 2);
      expect((await puestos())[idAna], 'pivot');
      expect((await puestos())[idMarcos], 'ala');
      // El cuerpo técnico no sale a la pista.
      await equipoLucia.cambiarAlineacion(idLucia, temporada, idMarcos, null);
      await equipoLucia.cambiarCargo(
        idLucia,
        temporada,
        idMarcos,
        'entrenador',
      );
      await expectLater(
        equipoLucia.cambiarAlineacion(idLucia, temporada, idMarcos, 'ala'),
        throwsA(
          isA<PostgrestException>().having(
            (e) => e.message,
            'mensaje',
            'El cuerpo técnico no juega en la pista.',
          ),
        ),
      );
      await equipoLucia.cambiarCargo(idLucia, temporada, idMarcos, 'jugador');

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

      final agendaMarcos = AgendaSupabase(cliente: marcos);
      for (final respuesta in [true, false]) {
        await agendaMarcos.participar(
          idMarcos,
          temporada,
          entrenamiento.id,
          respuesta,
        );
        expect(await siguiente(), EventoAgenda.revision);
        final actividad = (await agendaAna.listar(idAna, temporada)).single;
        expect(actividad.respuestas, {idMarcos: respuesta});
      }
      await expectLater(
        agendaMarcos.participar(
          idMarcos,
          temporada,
          entrenamiento.id,
          true,
          convocado: idAna,
        ),
        throwsA(isA<PostgrestException>()),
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

      // Saldos: Marcos debe 3,34 € y Ana 3,33 €; a Lucía le deben 6,67 €.
      // Todo pasa por el equipo: nadie se paga entre sí.
      final gastosMarcos = GastosSupabase(cliente: marcos);
      final gastosAna = GastosSupabase(cliente: ana);
      Future<int> saldoDe(String usuario) async =>
          ((await marcos
                      .from('saldos')
                      .select('saldo_centimos')
                      .eq('temporada_id', temporada)
                      .eq('usuario_id', usuario)
                      .single())['saldo_centimos']
                  as num)
              .toInt();
      Matcher error(String mensaje) => throwsA(
        isA<PostgrestException>().having((e) => e.message, 'mensaje', mensaje),
      );
      // Nadie escribe en la tabla de pagos directamente.
      await expectLater(
        marcos.from('pagos').insert({
          'id': nuevoIdentificador(),
          'temporada_id': temporada,
          'de_id': idMarcos,
          'a_id': idLucia,
          'importe_centimos': 334,
          'metodo': 'bizum',
          'estado': 'confirmado',
          'registrado_por': idMarcos,
          'resuelto_el': DateTime.now().toIso8601String(),
        }),
        throwsA(isA<PostgrestException>()),
      );
      // Los pagos entre compañeros ya no existen.
      await expectLater(
        marcos.rpc(
          'registrar_pago',
          params: {
            'p_temporada': temporada,
            'p_id': nuevoIdentificador(),
            'p_de': idMarcos,
            'p_a': idLucia,
            'p_importe_centimos': 334,
            'p_metodo': 'bizum',
          },
        ),
        throwsA(isA<PostgrestException>()),
      );
      // Solo el responsable pide los saldos, una vez por deuda.
      await expectLater(
        gastosAna.cobrarSaldos(idAna, temporada, nuevoIdentificador()),
        throwsA(isA<PostgrestException>()),
      );
      final cobroSaldo = nuevoIdentificador();
      for (var i = 0; i < 2; i++) {
        expect(
          await gastosLucia.cobrarSaldos(idLucia, temporada, cobroSaldo),
          2,
        );
      }
      await expectLater(
        gastosLucia.cobrarSaldos(idLucia, temporada, nuevoIdentificador()),
        error('Nadie debe nada por los gastos.'),
      );
      final deSaldo = (await gastosMarcos.cuotas(idMarcos, temporada)).single;
      expect((deSaldo.deSaldo, deSaldo.cargos.single.importe), (true, 334));
      // Marcos lo paga al equipo; no cuenta hasta que Lucía lo confirma.
      final pagoMarcos = nuevoIdentificador();
      expect(
        await gastosMarcos.pagarCuota(
          idMarcos,
          temporada,
          id: pagoMarcos,
          cuota: cobroSaldo,
          usuario: idMarcos,
          metodo: MetodoPago.bizum,
        ),
        EstadoPago.pendiente,
      );
      await expectLater(
        gastosMarcos.resolverPago(idMarcos, temporada, pagoMarcos, 'confirmar'),
        error('No puedes cambiar este pago.'),
      );
      expect(await saldoDe(idMarcos), -334);
      // Ana tiene la tesorería abierta: se entera en directo de la
      // confirmación de Lucía.
      final enDirecto = Completer<void>();
      final suscripcion = gastosAna.cambios(idAna, temporada).listen((_) {
        if (!enDirecto.isCompleted) enDirecto.complete();
      });
      await Future<void>.delayed(const Duration(seconds: 3));
      for (var i = 0; i < 2; i++) {
        await gastosLucia.resolverPago(
          idLucia,
          temporada,
          pagoMarcos,
          'confirmar',
        );
      }
      expect(await saldoDe(idMarcos), 0);
      await enDirecto.future.timeout(const Duration(seconds: 15));
      await suscripcion.cancel();
      // El pago de un saldo cuenta en el balance, así que lo ve todo el equipo.
      expect(
        (await gastosAna.pagos(idAna, temporada)).map((p) => p.id),
        contains(pagoMarcos),
      );
      // Ana lo paga en mano y Lucía lo apunta.
      await gastosLucia.pagarCuota(
        idLucia,
        temporada,
        id: nuevoIdentificador(),
        cuota: cobroSaldo,
        usuario: idAna,
        metodo: MetodoPago.efectivo,
      );
      expect(await saldoDe(idAna), 0);
      // Devolver a quien le deben: nunca más de lo que se le debe ni de lo
      // que hay en caja (6,67 €), y cuenta cuando lo confirma quien lo recibe.
      await expectLater(
        gastosLucia.devolver(
          idLucia,
          temporada,
          id: nuevoIdentificador(),
          usuario: idAna,
          importe: 1,
        ),
        error('No se le puede devolver más de lo que se le debe.'),
      );
      final devolucion = nuevoIdentificador();
      await gastosLucia.devolver(
        idLucia,
        temporada,
        id: devolucion,
        usuario: idLucia,
        importe: 600,
      );
      expect(await saldoDe(idLucia), 667);
      await expectLater(
        gastosMarcos.responderDevolucion(
          idMarcos,
          temporada,
          devolucion,
          recibida: true,
        ),
        error('Solo quien la recibe puede confirmarla.'),
      );
      await gastosLucia.responderDevolucion(
        idLucia,
        temporada,
        devolucion,
        recibida: true,
      );
      expect(await saldoDe(idLucia), 67);
      // La vista coincide con el cálculo en Dart, con la caja como una fila
      // más (aún guarda los 67 céntimos que debe devolver a Lucía).
      final conEquipo = calcularBalance(
        despues,
        [idLucia, idAna, idMarcos],
        conElEquipo(await gastosLucia.pagos(idLucia, temporada), {
          cobroSaldo,
        }, await gastosLucia.salidas(idLucia, temporada)),
      );
      expect(
        {for (final f in conEquipo) f.usuarioId: f.saldo},
        {idLucia: 67, idAna: 0, idMarcos: 0, idCaja: -67},
      );
      expect(await gastosAna.caja(idAna, temporada), (
        ingresos: 667,
        salidas: 600,
        porCobrar: 0,
      ));

      // Cuotas: solo el responsable las pide; cada uno ve lo suyo y la paga a
      // la caja por su importe exacto.
      final cuota = nuevoIdentificador();
      await expectLater(
        gastosAna.crearCuota(
          idAna,
          temporada,
          id: nuevoIdentificador(),
          concepto: 'Cuota',
          usuarios: [idMarcos],
          importes: [1500],
        ),
        throwsA(isA<PostgrestException>()),
      );
      for (var i = 0; i < 2; i++) {
        // El segundo envío con el mismo id no duplica la cuota.
        await gastosLucia.crearCuota(
          idLucia,
          temporada,
          id: cuota,
          concepto: 'Cuota de diciembre',
          usuarios: [idAna, idMarcos],
          importes: [1000, 1500],
          fechaLimite: DateTime.now().add(const Duration(days: 7)),
        );
      }
      expect(
        (await gastosLucia.cuotas(
          idLucia,
          temporada,
        )).firstWhere((c) => c.id == cuota).cargos,
        hasLength(2),
      );
      final deMarcos = (await gastosMarcos.cuotas(
        idMarcos,
        temporada,
      )).firstWhere((c) => c.id == cuota);
      expect(deMarcos.cargos.map((c) => (c.usuarioId, c.importe)), [
        (idMarcos, 1500),
      ]);
      expect(deMarcos.fechaLimite, isNotNull);
      // Marcos no puede pagar por Ana ni apuntar nada en la caja directamente.
      await expectLater(
        gastosMarcos.pagarCuota(
          idMarcos,
          temporada,
          id: nuevoIdentificador(),
          cuota: cuota,
          usuario: idAna,
          metodo: MetodoPago.bizum,
        ),
        error(
          'Solo quien debe la cuota o el responsable pueden apuntar su pago.',
        ),
      );
      final cuotaMarcos = nuevoIdentificador();
      expect(
        await gastosMarcos.pagarCuota(
          idMarcos,
          temporada,
          id: cuotaMarcos,
          cuota: cuota,
          usuario: idMarcos,
          metodo: MetodoPago.bizum,
        ),
        EstadoPago.pendiente,
      );
      await expectLater(
        gastosMarcos.pagarCuota(
          idMarcos,
          temporada,
          id: nuevoIdentificador(),
          cuota: cuota,
          usuario: idMarcos,
          metodo: MetodoPago.efectivo,
        ),
        error('Esta cuota ya está pagada o pendiente de confirmar.'),
      );
      // Ana no ve el pago de la cuota de Marcos.
      expect(
        (await gastosAna.pagos(idAna, temporada)).map((p) => p.id),
        isNot(contains(cuotaMarcos)),
      );
      expect(await gastosAna.caja(idAna, temporada), (
        ingresos: 667,
        salidas: 600,
        porCobrar: 2500,
      ));
      await gastosLucia.resolverPago(
        idLucia,
        temporada,
        cuotaMarcos,
        'confirmar',
      );
      expect(await gastosAna.caja(idAna, temporada), (
        ingresos: 2167,
        salidas: 600,
        porCobrar: 1000,
      ));
      await expectLater(
        gastosLucia.eliminarCuota(idLucia, temporada, cuota),
        error('Esta cuota ya tiene pagos; no se puede borrar.'),
      );
      // Ana paga en mano y Lucía lo apunta: confirmado al momento.
      expect(
        await gastosLucia.pagarCuota(
          idLucia,
          temporada,
          id: nuevoIdentificador(),
          cuota: cuota,
          usuario: idAna,
          metodo: MetodoPago.efectivo,
        ),
        EstadoPago.confirmado,
      );
      expect(await gastosMarcos.caja(idMarcos, temporada), (
        ingresos: 3167,
        salidas: 600,
        porCobrar: 0,
      ));
      // Las cuotas normales no tocan los saldos de los gastos.
      expect(await saldoDe(idMarcos), 0);

      // Tarjeta: la reserva del pago la hace la base de datos con el importe
      // del cargo; repetirla devuelve el mismo pago y nadie la confirma a mano.
      final otraCuota = nuevoIdentificador();
      await gastosLucia.crearCuota(
        idLucia,
        temporada,
        id: otraCuota,
        concepto: 'Inscripción',
        usuarios: [idMarcos],
        importes: [2000],
      );
      Future<Map> reservar(String id) async => ((await marcos.rpc(
        'iniciar_pago_tarjeta',
        params: {'p_temporada': temporada, 'p_id': id, 'p_cuota': otraCuota},
      )) as List).cast<Map>().single;
      final tarjeta = nuevoIdentificador();
      final reserva = await reservar(tarjeta);
      expect(
        (reserva['pago_id'], reserva['importe_centimos']),
        (tarjeta, 2000),
      );
      expect((await reservar(nuevoIdentificador()))['pago_id'], tarjeta);
      await expectLater(
        gastosLucia.resolverPago(idLucia, temporada, tarjeta, 'confirmar'),
        error('Los pagos con tarjeta los confirma Stripe.'),
      );
      await expectLater(
        gastosMarcos.pagarCuota(
          idMarcos,
          temporada,
          id: nuevoIdentificador(),
          cuota: otraCuota,
          usuario: idMarcos,
          metodo: MetodoPago.bizum,
        ),
        error('Esta cuota ya está pagada o pendiente de confirmar.'),
      );
      // Las funciones del servidor no están al alcance de un usuario.
      await expectLater(
        marcos.rpc(
          'confirmar_pago_tarjeta',
          params: {
            'p_pago': tarjeta,
            'p_sesion': 'cs_falsa',
            'p_importe_centimos': 2000,
          },
        ),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(
        marcos.rpc(
          'correos_aviso',
          params: {'p_actor': idLucia, 'p_tipo': 'cuota', 'p_id': cuota},
        ),
        throwsA(isA<PostgrestException>()),
      );

      // Gastos pagados con la caja: solo el responsable y nunca más de lo
      // que hay. Anular devuelve el dinero sin borrar nada.
      Future<void> pagarConCaja(GastosSupabase g, String cuenta, int importe) =>
          g.pagarConCaja(
            cuenta,
            temporada,
            id: nuevoIdentificador(),
            concepto: 'Árbitro',
            importe: importe,
            fecha: DateTime.now(),
            categoria: CategoriaGasto.arbitraje,
          );
      await expectLater(
        pagarConCaja(gastosAna, idAna, 1000),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(
        pagarConCaja(gastosLucia, idLucia, 2568),
        error('No hay tanto dinero en la caja.'),
      );
      await pagarConCaja(gastosLucia, idLucia, 2000);
      expect((await gastosMarcos.caja(idMarcos, temporada)).salidas, 2600);
      await expectLater(
        pagarConCaja(gastosLucia, idLucia, 568),
        error('No hay tanto dinero en la caja.'),
      );
      bool esArbitro(SalidaCaja s) => s.concepto == 'Árbitro';
      final salida = (await gastosMarcos.salidas(
        idMarcos,
        temporada,
      )).firstWhere(esArbitro);
      await gastosLucia.anularSalida(idLucia, temporada, salida.id);
      expect((await gastosMarcos.caja(idMarcos, temporada)).salidas, 600);
      expect(
        (await gastosMarcos.salidas(
          idMarcos,
          temporada,
        )).firstWhere(esArbitro).anulada,
        isTrue,
      );
      // Una devolución confirmada ya no se anula.
      await expectLater(
        gastosLucia.anularSalida(idLucia, temporada, devolucion),
        error('Esa devolución ya está confirmada.'),
      );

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
        agendaMarcos.participar(idMarcos, temporada, entrenamiento.id, true),
        throwsA(isA<PostgrestException>()),
      );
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

  test(
    'documentos: subida con progreso, reintento, descarga y rechazo a cuenta ajena',
    () async {
      final lucia = await _entrar('responsable');
      final nora = await _entrar('ajena', demo: true);
      addTearDown(() async {
        for (final c in [lucia, nora]) {
          await c.auth.signOut(scope: SignOutScope.local);
          await c.dispose();
        }
      });
      final idLucia = lucia.auth.currentUser!.id;
      final temporadas = TemporadasSupabase(cliente: lucia);
      final temporada = await temporadas.crear(
        idLucia,
        DatosTemporada(
          nombre: 'Prueba de documentos ${DateTime.now().toIso8601String()}',
          equipo: 'Squadra FS',
          sede: 'Pabellón Municipal',
          inicio: _dia(0),
          fin: _dia(30),
        ),
      );
      addTearDown(() => temporadas.archivar(idLucia, temporada, true));
      final docs = DocumentosSupabase(cliente: lucia);

      // Una reserva sin archivo (subida cortada) no aparece en la lista.
      final cortada = nuevoIdentificador();
      await lucia.rpc(
        'preparar_documento',
        params: {
          'p_temporada': temporada,
          'p_id': cortada,
          'p_titulo': 'Cortada',
          'p_categoria': 'otro',
          'p_tipo_mime': 'application/pdf',
          'p_tamano_bytes': 10,
        },
      );
      expect(await docs.listar(idLucia, temporada), isEmpty);
      await docs.eliminar(idLucia, temporada, cortada);

      // 300 KB con progreso; repetir con el mismo id no duplica.
      final bytes = Uint8List.fromList(
        List.generate(300 * 1024, (i) => i % 251),
      );
      final archivo = (nombre: 'reglamento.pdf', bytes: bytes);
      final id = nuevoIdentificador();
      final avances = <double>[];
      for (var intento = 0; intento < 2; intento++) {
        await docs.subir(
          idLucia,
          temporada,
          id: id,
          titulo: 'Reglamento',
          categoria: CategoriaDocumento.reglamento,
          archivo: archivo,
          alAvanzar: avances.add,
        );
      }
      expect(avances.last, 1);
      expect(avances.where((a) => a < 1), isNotEmpty);
      final lista = await docs.listar(idLucia, temporada);
      expect(lista.single.id, id);
      expect(lista.single.tamano, bytes.length);

      // Un miembro descarga el archivo con un enlace firmado.
      final enlace = await docs.enlace(idLucia, lista.single);
      final descarga = await http.get(enlace);
      expect(descarga.statusCode, 200);
      expect(descarga.bodyBytes, bytes);

      // Una cuenta ajena no ve la ficha ni puede descargar ni firmar enlaces.
      expect(
        await nora.from('documentos').select().eq('temporada_id', temporada),
        isEmpty,
      );
      await expectLater(
        nora.storage.from(bucketDocumentos).download(lista.single.ruta),
        throwsA(isA<StorageException>()),
      );
      await expectLater(
        nora.storage
            .from(bucketDocumentos)
            .createSignedUrl(lista.single.ruta, 60),
        throwsA(isA<StorageException>()),
      );

      // Retirada completa: sin ficha y sin archivo.
      await docs.eliminar(idLucia, temporada, id);
      expect(await docs.listar(idLucia, temporada), isEmpty);
      await expectLater(
        lucia.storage.from(bucketDocumentos).download(lista.single.ruta),
        throwsA(isA<StorageException>()),
      );
    },
    skip: omitir,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
