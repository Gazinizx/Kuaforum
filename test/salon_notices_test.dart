import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/agenda.dart';
import 'package:kuaforum/salon_theme.dart';

void main() {
  testWidgets('Dar ekranda tek bildirim ve tümünü okundu işaretleme',
      (tester) async {
    tester.view.physicalSize = const Size(320, 830);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final items = <RowData>[
      for (final id in ['ilk', 'ikinci'])
        {
          'id': id,
          'title': 'Randevu güncellendi',
          'body': id,
          'created_at': '2027-01-01T11:00:00Z',
          'is_read': false
        }
    ];
    final requests = <String?>[];
    await tester.pumpWidget(MaterialApp(
        theme: salonTheme(),
        home: Scaffold(
            body: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
                child: Notices(
                    load: () async => items,
                    markRead: (id) async {
                      requests.add(id);
                      for (final row in items) {
                        if (id == null || row['id'] == id)
                          row['is_read'] = true;
                      }
                    })))));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.mark_email_unread_outlined), findsNWidgets(2));
    await tester.tap(find.text('ilk'));
    await tester.pumpAndSettle();
    expect(requests, ['ilk']);
    expect(find.byIcon(Icons.mark_email_unread_outlined), findsOneWidget);
    await tester.tap(find.byIcon(Icons.done_all));
    await tester.pumpAndSettle();
    expect(requests, ['ilk', null]);
    expect(find.byIcon(Icons.drafts_outlined), findsNWidgets(2));
    expect(find.byIcon(Icons.done_all), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
