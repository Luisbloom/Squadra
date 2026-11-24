import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:flutter/material.dart';
import 'package:squadra/cuenta/formulario_acceso.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/tema/marco_club.dart';

class PantallaMiCuenta extends StatefulWidget {
  const PantallaMiCuenta({
    super.key,
    required this.sesion,
    required this.servicio,
    required this.alCaducar,
    this.servicioTemporadas,
    this.servicioEquipo,
    this.servicioGastos,
  });
  final SesionCuenta sesion;
  final ServicioCuenta servicio;
  final VoidCallback alCaducar;
  final ServicioTemporadas? servicioTemporadas;
  final ServicioEquipo? servicioEquipo;
  final ServicioGastos? servicioGastos;

  @override
  State<PantallaMiCuenta> createState() => _PantallaMiCuentaState();
}

class _PantallaMiCuentaState extends State<PantallaMiCuenta> {
  final _nombre = TextEditingController();
  final _formulario = GlobalKey<FormState>();
  bool _cargando = true;
  bool _guardando = false;
  String? _errorCarga;
  String? _aviso;
  int _peticion = 0;
  late final Future<_Perfil> _perfil = _leerPerfil();

  /// Tus temporadas y tu carta en la primera activa. Acompañan al formulario:
  /// si no se pueden leer, la pantalla sigue sirviendo para editar y salir.
  Future<_Perfil> _leerPerfil() async {
    final id = widget.sesion.id;
    final temporadas = await (widget.servicioTemporadas ?? TemporadasSupabase())
        .listar(id);
    final activa = temporadas.where((t) => !t.archivada).firstOrNull;
    if (activa == null) return (temporadas: temporadas, carta: null, en: null);
    try {
      final miembros = (widget.servicioEquipo ?? EquipoSupabase()).miembros(
        id,
        activa.id,
      )..ignore();
      final servicio = widget.servicioGastos ?? GastosSupabase();
      final transferencias = servicio.transferencias(id, activa.id)..ignore();
      final gastos = await servicio.listar(id, activa.id);
      final mia = cartasDelEquipo(
        gastos,
        await miembros,
        await transferencias,
      ).where((c) => c.$1.usuarioId == id).firstOrNull;
      return (temporadas: temporadas, carta: mia, en: activa);
    } catch (_) {
      return (temporadas: temporadas, carta: null, en: activa);
    }
  }

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final peticion = ++_peticion;
    setState(() {
      _errorCarga = null;
      _aviso = null;
      _cargando = true;
    });
    final id = widget.sesion.id;
    try {
      final nombre = await widget.servicio.leerNombre(id);
      if (!mounted || peticion != _peticion) return;
      _nombre.text = nombre;
    } catch (causa) {
      if (!mounted || peticion != _peticion) return;
      final error = interpretarErrorCuenta(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
        return;
      }
      _errorCarga = error.mensaje;
    }
    if (mounted && peticion == _peticion) setState(() => _cargando = false);
  }

  Future<void> _actualizar({bool salir = false}) async {
    if (_guardando || (!salir && !_formulario.currentState!.validate())) return;
    setState(() {
      _guardando = true;
      _aviso = null;
    });
    try {
      if (salir) {
        await widget.servicio.salir();
      } else {
        await widget.servicio.guardarNombre(
          widget.sesion.id,
          _nombre.text.trim(),
        );
        if (mounted) {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => _aviso = 'Nombre actualizado.');
        }
      }
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorCuenta(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(() => _aviso = error.mensaje);
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_guardando,
    child: MarcoClub(
      color: TemaSquadra.accion,
      titulo: 'Mi perfil',
      descripcion: widget.sesion.correo,
      alVolver: _guardando ? null : () => Navigator.maybePop(context),
      etiquetaVolver: 'Volver a mis temporadas',
      lado: MediaQuery.sizeOf(context).width >= anchoAmplio
          ? _TuCarta(perfil: _perfil, grande: true)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (MediaQuery.sizeOf(context).width < anchoAmplio)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _TuCarta(perfil: _perfil, grande: false),
            ),
          if (_cargando)
            const LinearProgressIndicator(semanticsLabel: 'Cargando')
          else if (_errorCarga != null) ...[
            Semantics(liveRegion: true, child: Text(_errorCarga!)),
            TextButton.icon(
              onPressed: _cargar,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ] else ...[
            Form(
              key: _formulario,
              child: TextFormField(
                controller: _nombre,
                enabled: !_guardando,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre visible',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _actualizar(),
                validator: validarNombre,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _guardando ? null : _actualizar,
              child: const Text('Guardar nombre'),
            ),
          ],
          if (_aviso != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(liveRegion: true, child: Text(_aviso!)),
            ),
          const SizedBox(height: 24),
          _TusTemporadas(perfil: _perfil),
          const SizedBox(height: 16),
          const Divider(),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _guardando ? null : () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Mis temporadas'),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _guardando ? null : () => _actualizar(salir: true),
              icon: const Icon(Icons.logout),
              label: const Text('Cerrar sesión'),
            ),
          ),
        ],
      ),
    ),
  );
}

typedef _Perfil = ({
  List<Temporada> temporadas,
  (MiembroEquipo, DatosCarta)? carta,
  Temporada? en,
});

/// Tu carta en la temporada activa: oro, plata o bronce según tu saldo.
class _TuCarta extends StatelessWidget {
  const _TuCarta({required this.perfil, required this.grande});
  final Future<_Perfil> perfil;
  final bool grande;

  @override
  Widget build(BuildContext context) => FutureBuilder<_Perfil>(
    future: perfil,
    builder: (context, respuesta) {
      final datos = respuesta.data;
      final carta = datos?.carta;
      if (carta == null || datos?.en == null) return const SizedBox.shrink();
      final saldo = carta.$2.saldo;
      final nota =
          '${switch (nivelCarta(saldo)) {
            NivelCarta.oro => 'Oro',
            NivelCarta.plata => 'Plata',
            NivelCarta.bronce => 'Bronce',
          }} en ${datos!.en!.datos.nombre}: '
          '${saldo == 0
              ? 'estás al día'
              : saldo < 0
              ? 'debes aportar ${euros(-saldo)}'
              : 'te deben ${euros(saldo)}'}.';
      final estilo = TextStyle(
        fontFamily: TemaSquadra.mano,
        fontSize: 17,
        height: 1.3,
        color: saldo < 0 ? TemaSquadra.negativo : TemaSquadra.destacado,
      );
      if (grande) {
        return Column(
          spacing: 14,
          children: [
            const SizedBox(height: 20),
            CartaJugador(carta.$2, ancho: 240),
            const TituloHoja('Tu carta'),
            Text(nota, textAlign: TextAlign.center, style: estilo),
          ],
        );
      }
      return Row(
        spacing: 14,
        children: [
          CartaJugador(carta.$2, ancho: 110),
          Expanded(child: Text(nota, style: estilo)),
        ],
      );
    },
  );
}

/// Las temporadas en las que estás, con tu cargo en cada una.
class _TusTemporadas extends StatelessWidget {
  const _TusTemporadas({required this.perfil});
  final Future<_Perfil> perfil;

  @override
  Widget build(BuildContext context) => FutureBuilder<_Perfil>(
    future: perfil,
    builder: (context, respuesta) {
      final temporadas = respuesta.data?.temporadas;
      if (temporadas == null || temporadas.isEmpty) {
        return const SizedBox.shrink();
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TituloHoja('Tus temporadas', tamano: 24),
          const SizedBox(height: 6),
          for (final t in temporadas)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: TemaSquadra.borde)),
              ),
              child: Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.datos.nombre,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          t.archivada
                              ? '${t.datos.equipo} · archivada'
                              : t.datos.equipo,
                          style: const TextStyle(
                            fontSize: 13,
                            color: TemaSquadra.tenue,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PastillaSquadra(t.nombreCargo),
                ],
              ),
            ),
        ],
      );
    },
  );
}
