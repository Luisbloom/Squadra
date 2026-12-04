import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/comun/lectura.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:flutter/material.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/exportar_csv.dart';
import 'package:squadra/gastos/formulario_gasto.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';

class PanelGastos extends StatefulWidget {
  const PanelGastos({
    super.key,
    required this.cuenta,
    required this.temporada,
    required this.alCaducar,
    required this.alAbrirTesoreria,
    required this.alActualizarFicha,
    this.servicio,
    this.servicioEquipo,
  });

  final String cuenta;
  final Temporada temporada;
  final ServicioGastos? servicio;
  final ServicioEquipo? servicioEquipo;
  final VoidCallback alCaducar, alAbrirTesoreria, alActualizarFicha;

  @override
  State<PanelGastos> createState() => _PanelGastosState();
}

class _PanelGastosState extends State<PanelGastos> {
  late final _servicio = widget.servicio ?? GastosSupabase();
  late final _equipo = widget.servicioEquipo ?? EquipoSupabase();
  Future<(List<Gasto>, List<MiembroEquipo>)>? _consulta;
  CategoriaGasto? _categoria;
  String? _pagador;

  Future<(List<Gasto>, List<MiembroEquipo>)> _leer() async {
    // Las dos lecturas van en paralelo; ignore() evita un error sin atender
    // si la primera falla antes de esperar la segunda.
    final miembros = _equipo.miembros(widget.cuenta, widget.temporada.id)
      ..ignore();
    try {
      final gastos = await _servicio.listar(widget.cuenta, widget.temporada.id);
      return (gastos, await miembros);
    } catch (causa) {
      throw _interpretar(causa);
    }
  }

  ErrorCuenta _interpretar(Object causa) {
    final error = interpretarErrorGasto(causa);
    if (mounted && error is SesionCaducada) widget.alCaducar();
    return error;
  }

  void _recargar() => setState(() => _consulta = null);

  Future<void> _formulario(
    List<MiembroEquipo> miembros, [
    Gasto? original,
  ]) async {
    final guardado = await abrirPanel<Gasto>(
      context,
      FormularioGasto(
        cuenta: widget.cuenta,
        temporada: widget.temporada,
        // Las cuentas eliminadas solo salen si ya estaban en el gasto.
        miembros: [
          for (final m in miembros)
            if (!m.eliminado ||
                original?.pagadorId == m.usuarioId ||
                (original?.partes.any((p) => p.usuarioId == m.usuarioId) ??
                    false))
              m,
        ],
        original: original,
        servicio: _servicio,
        alCaducar: widget.alCaducar,
        alCambiarPermiso: widget.alActualizarFicha,
      ),
      lateral: true,
    );
    if (!mounted) return;
    if (guardado == null) {
      // Otra sesión pudo rectificarlo mientras este formulario estaba abierto.
      if (original != null) _recargar();
      return;
    }
    setState(() {
      _categoria = null;
      _pagador = null;
      _consulta = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          original == null ? 'Gasto guardado.' : 'Rectificación guardada.',
        ),
      ),
    );
  }

  Future<void> _exportar(
    List<Gasto> gastos,
    List<MiembroEquipo> miembros,
  ) async {
    final List<Pago> movimientos;
    try {
      // Lo saldado con el equipo, como en Tesorería: cobros de saldo pagados y
      // devoluciones confirmadas (todos los miembros pueden leerlos).
      // En paralelo; ignore() evita errores sin atender si falla la primera.
      final cuenta = widget.cuenta, id = widget.temporada.id;
      final cuotas = _servicio.cuotas(cuenta, id)..ignore();
      final salidas = _servicio.salidas(cuenta, id)..ignore();
      final pagos = await _servicio.pagos(cuenta, id);
      movimientos = conElEquipo(pagos, {
        for (final c in await cuotas)
          if (c.deSaldo) c.id,
      }, await salidas);
    } catch (causa) {
      final error = _interpretar(causa);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.mensaje)));
      return;
    }
    final csv = gastosCsv(
      gastos,
      {for (final m in miembros) m.usuarioId: m.nombre},
      miembros: miembros.map((m) => m.usuarioId),
      movimientos: movimientos,
    );
    final nombre = widget.temporada.datos.nombre
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9áéíóúñü]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    try {
      final guardado = await FilePicker.saveFile(
        fileName: 'gastos-$nombre.csv',
        // BOM para que Excel lea las tildes.
        bytes: Uint8List.fromList(utf8.encode('\uFEFF$csv')),
        mimeType: 'text/csv',
        dialogTitle: 'Guardar gastos en CSV',
      );
      if (!mounted || guardado == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gastos exportados en CSV.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo guardar el CSV.')),
      );
    }
  }

  Future<void> _detalle(
    Gasto gasto,
    List<MiembroEquipo> miembros,
    Map<String, String> nombres,
  ) async {
    final rectificar = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: false,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DetalleGasto(
        gasto: gasto,
        nombres: nombres,
        puedeRectificar: widget.temporada.puedeModificar(
          widget.cuenta,
          gasto.autorId,
        ),
        historial: () =>
            _servicio.historial(widget.cuenta, widget.temporada.id, gasto.id),
      ),
    );
    if (mounted && rectificar == true) await _formulario(miembros, gasto);
  }

  @override
  Widget build(BuildContext context) =>
      Lectura<(List<Gasto>, List<MiembroEquipo>)>(
        clave: ('gastos', widget.cuenta, widget.temporada.id),
        futuro: _consulta ??= _leer(),
        cargando: const LinearProgressIndicator(
          semanticsLabel: 'Cargando gastos',
        ),
        error: (error) => ErrorLecturaTemporada(
          error is ErrorCuenta
              ? error.mensaje
              : interpretarErrorGasto(error).mensaje,
          reintentar: _recargar,
        ),
        datos: (datos) => _lista(datos.$1, datos.$2),
      );

  Widget _lista(List<Gasto> gastos, List<MiembroEquipo> miembros) {
    final textos = Theme.of(context).textTheme;
    final nombres = {for (final m in miembros) m.usuarioId: m.nombre};
    String nombre(String id) => nombres[id] ?? 'Antiguo miembro';
    final visibles = [
      for (final g in gastos)
        if ((_categoria == null || g.categoria == _categoria) &&
            (_pagador == null || g.pagadorId == _pagador))
          g,
    ];
    final total = gastos.fold(0, (suma, g) => suma + g.importe);
    final filtrado = visibles.fold(0, (suma, g) => suma + g.importe);
    final pagadores = {for (final g in gastos) g.pagadorId};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TituloHoja('Gastos compartidos', nota: 'Total registrado'),
        Text(
          euros(total),
          style: TextStyle(
            fontFamily: TemaSquadra.marcador,
            fontWeight: FontWeight.w600,
            fontSize: 48,
            height: 1.05,
            color: Theme.of(context).colorScheme.primary,
            fontFeatures: TemaSquadra.cifras,
          ),
        ),
        if (widget.temporada.puedeEscribir)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: () => _formulario(miembros),
              icon: const Icon(Icons.add),
              label: const Text('Nuevo gasto'),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.alAbrirTesoreria,
            icon: const Icon(Icons.account_balance_wallet_outlined),
            label: const Text('Ver cobros y caja en Tesorería'),
          ),
        ),
        if (gastos.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _exportar(gastos, miembros),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Exportar CSV'),
            ),
          ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Todas'),
                selected: _categoria == null,
                onSelected: (_) => setState(() => _categoria = null),
              ),
              for (final tipo in CategoriaGasto.values)
                ChoiceChip(
                  label: Text(tipo.etiqueta),
                  selected: _categoria == tipo,
                  onSelected: (_) => setState(
                    () => _categoria = _categoria == tipo ? null : tipo,
                  ),
                ),
            ],
          ),
        ),
        if (pagadores.length > 1)
          Align(
            alignment: Alignment.centerLeft,
            child: PopupMenuButton<String>(
              tooltip: 'Filtrar por quién pagó',
              initialValue: _pagador ?? '',
              onSelected: (id) =>
                  setState(() => _pagador = id.isEmpty ? null : id),
              itemBuilder: (_) => [
                const PopupMenuItem(value: '', child: Text('Pagó cualquiera')),
                for (final id in pagadores)
                  PopupMenuItem(value: id, child: Text('Pagó ${nombre(id)}')),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    const Icon(Icons.filter_list, size: 20),
                    Text(
                      _pagador == null
                          ? 'Pagó cualquiera'
                          : 'Pagó ${nombre(_pagador!)}',
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        if (gastos.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Todavía no hay gastos compartidos.'),
          )
        else if (visibles.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Semantics(
              liveRegion: true,
              child: const Text('Ningún gasto coincide con los filtros.'),
            ),
          )
        else ...[
          if (visibles.length != gastos.length)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${visibles.length} de ${gastos.length} gastos · '
                '${euros(filtrado)}',
                style: textos.bodySmall?.copyWith(
                  fontFeatures: TemaSquadra.cifras,
                ),
              ),
            ),
          Card(
            child: Column(
              children: [
                for (final (i, gasto) in visibles.indexed) ...[
                  if (i > 0) const Divider(),
                  ListTile(
                    onTap: () => _detalle(gasto, miembros, nombres),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    title: Text(gasto.concepto),
                    subtitle: Text(
                      '${gasto.categoria.etiqueta} · pagó '
                      '${nombre(gasto.pagadorId)} · ${fechaCorta(gasto.fecha)}',
                    ),
                    trailing: Text(
                      euros(gasto.importe),
                      style: const TextStyle(
                        fontFamily: TemaSquadra.marcador,
                        fontWeight: FontWeight.w600,
                        fontSize: 24,
                        color: TemaSquadra.tinta,
                        fontFeatures: TemaSquadra.cifras,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DetalleGasto extends StatefulWidget {
  const _DetalleGasto({
    required this.gasto,
    required this.nombres,
    required this.puedeRectificar,
    required this.historial,
  });

  final Gasto gasto;
  final Map<String, String> nombres;
  final bool puedeRectificar;
  final Future<List<RectificacionGasto>> Function() historial;

  @override
  State<_DetalleGasto> createState() => _DetalleGastoState();
}

class _DetalleGastoState extends State<_DetalleGasto> {
  Future<List<RectificacionGasto>>? _historial;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final gasto = widget.gasto;
    String nombre(String id) => widget.nombres[id] ?? 'Antiguo miembro';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Semantics(
              header: true,
              child: Text(gasto.concepto, style: textos.headlineSmall),
            ),
            Text(
              euros(gasto.importe),
              style: textos.headlineMedium?.copyWith(
                fontFeatures: TemaSquadra.cifras,
              ),
            ),
            Text(
              '${gasto.categoria.etiqueta} · ${fechaCorta(gasto.fecha)}',
              style: textos.bodySmall?.copyWith(fontSize: 14),
            ),
            Text(
              'Pagó ${nombre(gasto.pagadorId)} · registrado por '
              '${nombre(gasto.autorId)}',
              style: textos.bodySmall?.copyWith(fontSize: 14),
            ),
            const SizedBox(height: 12),
            Text(
              gasto.personalizado
                  ? 'Reparto personalizado'
                  : 'Reparto a partes iguales',
              style: textos.titleSmall,
            ),
            Card(
              child: Column(
                children: [
                  for (final (i, parte) in gasto.partes.indexed) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      dense: true,
                      title: Text('${i + 1}. ${nombre(parte.usuarioId)}'),
                      trailing: Text(
                        euros(parte.importe),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          fontFeatures: TemaSquadra.cifras,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (widget.puedeRectificar)
              OutlinedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Rectificar gasto'),
              ),
            if (gasto.revision > 0 && _historial == null)
              TextButton(
                onPressed: () =>
                    setState(() => _historial = widget.historial()),
                child: const Text('Ver historial'),
              ),
            if (_historial case final historial?)
              FutureBuilder<List<RectificacionGasto>>(
                future: historial,
                builder: (context, estado) {
                  if (estado.hasError) {
                    return ErrorLecturaTemporada(
                      interpretarErrorGasto(estado.error!).mensaje,
                      reintentar: () =>
                          setState(() => _historial = widget.historial()),
                    );
                  }
                  final versiones = estado.data;
                  if (versiones == null) {
                    return const LinearProgressIndicator(
                      semanticsLabel: 'Cargando historial',
                    );
                  }
                  return Column(
                    children: [
                      for (final v in versiones)
                        ExpansionTile(
                          title: Text(
                            'Versión ${v.anterior.revision + 1} · ${euros(v.anterior.importe)}',
                          ),
                          subtitle: Text(
                            'Rectificada por ${nombre(v.actor)} el ${fechaCorta(v.fecha)}',
                          ),
                          children: [
                            ListTile(
                              title: Text(v.anterior.concepto),
                              subtitle: Text(
                                '${v.anterior.categoria.etiqueta} · ${fechaCorta(v.anterior.fecha)} · pagó ${nombre(v.anterior.pagadorId)}',
                              ),
                            ),
                            Text(
                              v.anterior.personalizado
                                  ? 'Reparto personalizado'
                                  : 'Reparto a partes iguales',
                            ),
                            for (final p in v.anterior.partes)
                              ListTile(
                                title: Text(nombre(p.usuarioId)),
                                trailing: Text(euros(p.importe)),
                              ),
                          ],
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
