import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/agenda.dart';

void main() {
  test('Türkiye gün sınırı ve saat dilimi', () {
    expect(displayDate('2026-12-31T21:05:00Z'), '01.01.2027 • 00:05');
    expect(displayDate('2027-01-01T00:05:00+03:00'), '01.01.2027 • 00:05');
  });
  test('Randevu durumlarına göre izin verilen eylemler', () {
    expect(availableActions('pending', true, false), ['cancelled']);
    expect(
        availableActions('pending', false, false), ['confirmed', 'rejected']);
    expect(availableActions('pending', false, true), ['rejected']);
    expect(
        availableActions('confirmed', false, true), ['completed', 'no_show']);
    expect(availableActions('confirmed', true, true), isEmpty);
    expect(availableActions('confirmed', true, false), ['cancelled']);
    for (final state in ['completed', 'no_show', 'rejected', 'cancelled']) {
      expect(availableActions(state, false, true), isEmpty);
      expect(availableActions(state, true, false), isEmpty);
    }
  });
  testWidgets('Liste hatasında tekrar deneme ve yükleme', (tester) async {
    int calls = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DataList(
                load: () async {
                  if (++calls == 1) throw StateError('offline');
                  return [
                    {'name': 'Ayşe'}
                  ];
                },
                content: (c, list, refresh) => [Text(list.single['name'])]))));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect(find.text('Ayşe'), findsOneWidget);
    expect(calls, 2);
  });
}
