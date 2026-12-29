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

  testWidgets(
      'Dar ekranda gün, hafta ve durum filtreleri TSİ sınırlarında çalışır',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 1024);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    RowData booking(String name, String date, [String status = 'confirmed']) =>
        {
          'business_name': name,
          'customer_id': 'user',
          'staff_name': 'Ayşe',
          'service_name': 'Kesim',
          'price': 200,
          'status': status,
          'starts_at': date,
          'ends_at': DateTime.parse(date)
              .add(const Duration(minutes: 30))
              .toIso8601String()
        };
    int calls = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Agenda(
                viewerId: 'user',
                clock: () => DateTime.utc(2027, 1, 3, 21),
                load: () async {
                  calls++;
                  return [
                    booking('Pazartesi', '2027-01-03T21:00:00Z'),
                    booking('Salı', '2027-01-04T21:00:00Z'),
                    booking('Pazar', '2027-01-10T20:59:59Z'),
                    booking('Yeni hafta', '2027-01-10T21:00:00Z'),
                    booking('Geçen hafta', '2027-01-03T20:59:59Z', 'completed'),
                  ];
                }))));
    await tester.pumpAndSettle();
    Future<void> tap(Finder selector) async {
      await tester.tap(selector);
      await tester.pumpAndSettle();
    }

    expect(find.text('Pazartesi'), findsOneWidget);
    expect(find.text('Salı'), findsOneWidget);
    expect(find.text('Geçen hafta'), findsNothing);
    await tap(find.text('Gün'));
    expect(find.text('04.01.2027'), findsOneWidget);
    expect(find.text('Pazartesi'), findsOneWidget);
    expect(find.text('Salı'), findsNothing);
    await tap(find.byTooltip('Sonraki dönem'));
    expect(find.text('Salı'), findsOneWidget);
    expect(find.text('Pazartesi'), findsNothing);
    await tap(find.text('Bugün'));
    await tap(find.text('Hafta'));
    expect(find.text('04.01.2027 – 10.01.2027'), findsOneWidget);
    expect(find.text('Pazar'), findsOneWidget);
    expect(find.text('Yeni hafta'), findsNothing);
    await tap(find.byTooltip('Önceki dönem'));
    expect(find.text('Bu seçimde randevu yok.'), findsOneWidget);
    await tap(find.text('Geçmiş'));
    expect(find.text('Geçen hafta'), findsOneWidget);
    await tap(find.text('Bu hafta'));
    expect(find.text('Geçen hafta'), findsNothing);
    await tap(find.text('Tüm tarihler'));
    expect(find.text('Geçen hafta'), findsOneWidget);
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });
}
