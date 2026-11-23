import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/tema/tema_squadra.dart';

void main() {
  testWidgets('los chips se leen claros con y sin selección', (tester) async {
    for (final (seleccionado, color) in [
      (false, TemaSquadra.tinta),
      (true, TemaSquadra.acentoTinta),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaSquadra.tema,
          home: Scaffold(
            body: ChoiceChip(
              label: const Text('Balones'),
              selected: seleccionado,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      final estilo = tester
          .widget<DefaultTextStyle>(
            find
                .ancestor(
                  of: find.text('Balones'),
                  matching: find.byType(DefaultTextStyle),
                )
                .first,
          )
          .style;
      expect(estilo.color?.toARGB32(), color.toARGB32());
    }
  });
}
