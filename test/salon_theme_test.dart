import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/agenda.dart';
import 'package:kuaforum/feed_browser.dart';
import 'package:kuaforum/salon_theme.dart';

void main() {
  testWidgets('Tarih değiştirme izni olmayan randevu yalnızca iptal edilebilir',
      (tester) async {
    for (final enabled in [true, false]) {
      await tester.pumpWidget(MaterialApp(
          theme: salonTheme(),
          home: Scaffold(
              body: Agenda(
                  key: ValueKey(enabled),
                  viewerId: 'customer',
                  clock: () => DateTime.utc(2027, 1, 2),
                  load: () async => [
                        {
                          'customer_id': 'customer',
                          'business_name': 'Işıl',
                          'service_name': 'Kesim',
                          'staff_name': 'Derya',
                          'price': 450,
                          'starts_at': '2027-01-02T12:00:00Z',
                          'ends_at': '2027-01-02T12:30:00Z',
                          'status': 'confirmed',
                          'can_reschedule': enabled
                        }
                      ]))));
      await tester.pumpAndSettle();
      expect(find.text('Tarihi değiştir'),
          enabled ? findsOneWidget : findsNothing);
      expect(find.text('İptal et'), findsOneWidget);
    }
  });

  testWidgets('Dar ekranda büyük yazıyla takvim ve boş akış taşmaz',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final page in <Widget>[
      Agenda(viewerId: 'customer', load: () async => []),
      FeedBrowser(
          following: true,
          load: (_, __) async => [],
          card: (_) => const SizedBox.shrink())
    ]) {
      await tester.pumpWidget(MaterialApp(
          theme: salonTheme(),
          home: Scaffold(
              body: MediaQuery(
                  data:
                      const MediaQueryData(textScaler: TextScaler.linear(1.5)),
                  child: page))));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byType(SalonEmpty), 100,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.byType(SalonEmpty), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
