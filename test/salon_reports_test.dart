import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/salon_reports.dart';

void main() {
  Map<String, dynamic> appointment(String customer, String status, num price) =>
      {
        'business_id': 'b',
        'business_name': 'Salon',
        'customer_id': customer,
        'customer_name': customer,
        'service_name': 'Kesim',
        'service_id': 'service',
        'staff_id': 'staff',
        'staff_name': 'Ece',
        'status': status,
        'price': price,
        'starts_at': '2026-01-01T21:00:00Z'
      };
  testWidgets('report counts completed prices only and searches Turkish names',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SalonReports(
                load: () async => [
                      appointment('İpek', 'completed', 10.05),
                      appointment('İpek', 'completed', 100.15),
                      appointment('Ada', 'no_show', 450),
                      appointment('Ada', 'cancelled', 500)
                    ]))));
    await tester.pumpAndSettle();
    expect(find.text('110,20 ₺'), findsOneWidget);
    expect(find.text('İptal edildi · 1'), findsOneWidget);
    expect(find.text('Gelmedi · 1'), findsOneWidget);
    expect(find.text('Kesim • 2 işlem'), findsOneWidget);
    await tester.scrollUntilVisible(find.byType(TextField), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.enterText(find.byType(TextField), 'ipek');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('İpek'));
    await tester.tap(find.text('İpek'));
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsNothing);
    expect(find.textContaining('02.01.2026 • 00:00'), findsNWidgets(2));
  });
  testWidgets('loading failure is recoverable', (tester) async {
    int attempts = 0;
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: SalonReports(load: () async {
      if (attempts++ == 0) throw StateError('offline');
      return [];
    }))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yeniden dene'));
    await tester.pumpAndSettle();
    expect(find.text('Bu dönemde randevu yok.'), findsOneWidget);
  });

  testWidgets(
      'Hızlı rapor filtreleri Türkiye saatini ve hafta sınırlarını kullanır',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SalonReports(
                clock: () => DateTime.parse('2026-01-01T21:05:00Z'),
                load: () async => [
                      appointment('Ada', 'completed', 100),
                      {
                        ...appointment('Naz', 'completed', 50),
                        'starts_at': '2025-12-31T18:00:00Z'
                      },
                      {
                        ...appointment('Ece', 'completed', 20),
                        'starts_at': '2026-01-04T21:10:00Z'
                      },
                    ]))));
    await tester.pumpAndSettle();
    for (final entry in {
      'Bugün': '100,00 ₺',
      'Bu hafta': '150,00 ₺',
      'Bu ay': '120,00 ₺',
      'Tüm tarihler': '170,00 ₺'
    }.entries) {
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
    }
  });
}
