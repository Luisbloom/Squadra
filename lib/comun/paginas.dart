/// Lee todas las filas de una consulta por páginas. PostgREST corta las
/// respuestas en un tope de filas (1.000 en Supabase) sin avisar, así que una
/// temporada grande saldría incompleta y los saldos, mal.
///
/// [pagina] recibe el rango inclusivo `desde`–`hasta` y debe ir ordenada de
/// forma estable (con el `id` al final) para no repetir ni saltar filas.
Future<List<T>> leerTodo<T>(
  Future<List<T>> Function(int desde, int hasta) pagina, {
  int limite = 500,
}) async {
  final filas = <T>[];
  for (var desde = 0; ; desde += limite) {
    final parte = await pagina(desde, desde + limite - 1);
    filas.addAll(parte);
    if (parte.length < limite) return filas;
  }
}
