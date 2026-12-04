// Recorrido contra el proyecto Supabase real con las cuentas de prueba.
// Necesita configuracion/.env y configuracion/cuentas_prueba.json (fuera del repositorio).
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

/// `CLAVE=valor` por línea; se saltan los comentarios y las líneas vacías.
Map<String, String>? _leerEnv(String ruta) {
  final archivo = File(ruta);
  if (!archivo.existsSync()) return null;
  return {
    for (final linea in archivo.readAsLinesSync())
      if (linea.trim().isNotEmpty &&
          !linea.trimLeft().startsWith('#') &&
          linea.contains('='))
        linea.substring(0, linea.indexOf('=')).trim(): linea
            .substring(linea.indexOf('=') + 1)
            .trim(),
  };
}

final _config =
    Platform.environment['SQUADRA_CONFIG_PRUEBAS'] ?? 'configuracion';
final _proyecto = _leerEnv('$_config/.env');
final _cuentas = _leer('$_config/cuentas_prueba.json');

Future<SupabaseClient> _entrar(String clave, {bool demo = false}) async {
  final cliente = SupabaseClient(
    _proyecto!['SUPABASE_URL']!,
    _proyecto!['SUPABASE_PUBLISHABLE_KEY']!,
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
      ? 'Faltan $_config/.env o $_config/cuentas_prueba.json'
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
      await temporadas.guardarEscudo(idLucia, temporada, primera);
      final temporadasJugador = TemporadasSupabase(cliente: marcos);
      expect(
        (await temporadasJugador.leer(idMarcos, temporada)).escudo,
        primera,
      );
      await expectLater(
        temporadasJugador.guardarEscudo(idMarcos, temporada, primera),
        throwsA(isA<PostgrestException>()),
      );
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
      // Esperar a la réplica antes de la primera escritura: una pausa fija
      // puede perder el cambio si el canal acaba de despertar.
      expect(
        await eventos.moveNext().timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw TimeoutException(
            'Supabase Realtime no confirmó la réplica de temporadas.',
          ),
        ),
        isTrue,
      );
      expect(eventos.current, EventoAgenda.conectada);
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
      expect(await siguiente(), EventoAgenda.actividad(entrenamiento.id));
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
        expect(await siguiente(), EventoAgenda.actividad(entrenamiento.id));
        final actividad = (await agendaAna.listar(idAna, temporada)).single;
        expect(actividad.respuestas, {idMarcos: respuesta});
      }
      // El menú pide solo lo que queda desde un día: ese día entra, el
      // siguiente ya no.
      expect(
        await agendaAna.listar(idAna, temporada, desdeDia: entrenamiento.fecha),
        hasLength(1),
      );
      expect(
        await agendaAna.listar(
          idAna,
          temporada,
          desdeDia: entrenamiento.fecha.add(const Duration(days: 1)),
        ),
        isEmpty,
      );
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

      final gastosLucia = GastosSupabase(cliente: lucia);
      final gastosMarcos = GastosSupabase(cliente: marcos);
      final gastosAna = GastosSupabase(cliente: ana);
      final gasto = Gasto(
        id: nuevoIdentificador(),
        autorId: idAna,
        pagadorId: idAna,
        concepto: 'Balones',
        importe: 1000,
        fecha: _dia(1),
        categoria: CategoriaGasto.balones,
        personalizado: false,
        partes: [
          (usuarioId: idMarcos, importe: 334),
          (usuarioId: idLucia, importe: 333),
          (usuarioId: idAna, importe: 333),
        ],
      );
      await expectLater(
        gastosMarcos.guardar(idMarcos, temporada, gasto),
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'código', '42501'),
        ),
      );
      expect(await gastosLucia.listar(idLucia, temporada), isEmpty);
      await equipoLucia.cambiarCargo(idLucia, temporada, idAna, 'entrenador');
      await gastosAna.guardar(idAna, temporada, gasto);
      await gastosAna.guardar(idAna, temporada, gasto);
      final guardado = (await gastosMarcos.listar(idMarcos, temporada)).single;
      expect(guardado.autorId, idAna);
      expect(guardado.id, gasto.id);
      expect(guardado.importe, 1000);
      expect(guardado.partes, gasto.partes);
      await equipoLucia.cambiarCargo(idLucia, temporada, idAna, 'capitan');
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
      // Los clientes antiguos tampoco pueden registrar un cobro manual. La
      // llamada usa un cargo real y la cuenta con más permisos de la temporada.
      for (final metodo in ['bizum', 'efectivo', 'transferencia']) {
        await expectLater(
          lucia.rpc(
            'pagar_cuota',
            params: {
              'p_temporada': temporada,
              'p_id': nuevoIdentificador(),
              'p_cuota': cuota,
              'p_usuario': idMarcos,
              'p_metodo': metodo,
            },
          ),
          throwsA(isA<PostgrestException>()),
        );
      }
      await expectLater(
        lucia.rpc(
          'pagar_con_caja',
          params: {
            'p_temporada': temporada,
            'p_id': nuevoIdentificador(),
            'p_concepto': 'Árbitro',
            'p_importe_centimos': 100,
            'p_fecha': _dia(0).toIso8601String().split('T').first,
            'p_categoria': CategoriaGasto.arbitraje.clave,
          },
        ),
        throwsA(isA<PostgrestException>()),
      );

      Future<Map> reservar(
        SupabaseClient cliente,
        String id,
        int centimos,
      ) async => ((await cliente.rpc(
        'iniciar_pago_tarjeta',
        params: {
          'p_temporada': temporada,
          'p_id': id,
          'p_cuota': cuota,
          'p_importe_esperado': centimos,
        },
      )) as List).cast<Map>().single;

      // Solo la persona a quien se dirige el cargo puede reservar su pago.
      await expectLater(
        reservar(lucia, nuevoIdentificador(), 1500),
        throwsA(isA<PostgrestException>()),
      );
      final tarjeta = nuevoIdentificador();
      for (final centimos in [1499, 1501]) {
        await expectLater(
          reservar(marcos, tarjeta, centimos),
          error(
            'El importe de la cuota ha cambiado. Revisa el cobro antes de pagar.',
          ),
        );
      }
      final enDirecto = Completer<void>();
      final conexion = Completer<void>();
      final suscripcion = gastosAna.cambios(idAna, temporada).listen((evento) {
        if (evento == EventoTesoreria.conectada && !conexion.isCompleted) {
          conexion.complete();
        }
        if (evento == EventoTesoreria.revision && !enDirecto.isCompleted) {
          enDirecto.complete();
        }
      });
      try {
        await conexion.future.timeout(const Duration(seconds: 15));
        final reserva = await reservar(marcos, tarjeta, 1500);
        expect(
          (reserva['pago_id'], reserva['importe_centimos']),
          (tarjeta, 1500),
        );
        await enDirecto.future.timeout(const Duration(seconds: 15));
      } finally {
        await suscripcion.cancel();
      }
      expect(
        (await reservar(marcos, nuevoIdentificador(), 1500))['pago_id'],
        tarjeta,
      );
      final pago = (await gastosLucia.pagos(idLucia, temporada)).single;
      expect(
        (pago.id, pago.de, pago.importe, pago.metodo, pago.estado),
        (tarjeta, idMarcos, 1500, MetodoPago.tarjeta, EstadoPago.pendiente),
      );
      expect(await gastosAna.pagos(idAna, temporada), isEmpty);
      await expectLater(
        gastosLucia.editarCargo(
          idLucia,
          temporada,
          cuota: cuota,
          usuario: idMarcos,
          importe: 1400,
        ),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(
        gastosLucia.eliminarCuota(idLucia, temporada, cuota),
        error('Esta cuota ya tiene pagos; no se puede borrar.'),
      );
      // Ni siquiera la responsable puede confirmar una reserva de Stripe.
      await expectLater(
        lucia.rpc(
          'resolver_pago',
          params: {
            'p_temporada': temporada,
            'p_id': tarjeta,
            'p_accion': 'confirmar',
          },
        ),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(
        lucia.rpc(
          'confirmar_pago_tarjeta',
          params: {
            'p_pago': tarjeta,
            'p_sesion': 'cs_de_prueba',
            'p_importe_centimos': 1500,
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
      expect(await gastosLucia.caja(idLucia, temporada), (
        ingresos: 0,
        salidas: 0,
        porCobrar: 2500,
      ));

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
      expect(await siguiente(), EventoAgenda.actividad(entrenamiento.id));

      final ida = nuevoIdentificador();
      final vuelta = nuevoIdentificador();
      for (final (id, dia) in [(ida, 8), (vuelta, 15)]) {
        await agendaAna.guardar(
          idAna,
          temporada,
          Actividad(
            id: id,
            autorId: idAna,
            titulo: 'Jornada de prueba',
            fecha: _dia(dia),
            inicio: '19:00',
            categoria: CategoriaActividad.partido,
          ),
          editar: false,
        );
        await agendaMarcos.participar(idMarcos, temporada, id, true);
        await agendaAna.participar(
          idAna,
          temporada,
          id,
          true,
          convocado: idMarcos,
        );
      }
      await equipoLucia.cambiarAlineacion(
        idLucia,
        temporada,
        idMarcos,
        'pivot',
        partido: ida,
      );
      expect(
        await equipoLucia.completarAlineacion(
          idLucia,
          temporada,
          partido: vuelta,
        ),
        1,
      );
      final partidos = await agendaMarcos.listar(idMarcos, temporada);
      expect(partidos.singleWhere((a) => a.id == ida).titulares, {
        idMarcos: 'pivot',
      });
      expect(partidos.singleWhere((a) => a.id == vuelta).titulares, {
        idMarcos: 'ala',
      });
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
