import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/admin_directory.dart';

void main() {
  testWidgets('Dizin arama, özet, filtreler ve sayfalama', (tester) async {
    final calls = <Map<String, dynamic>>[];
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: AdminDirectory(load: (params) async {
      calls.add(params);
      return {
        'total': 42,
        'blocked': 2,
        'matches': 36,
        'users': [
          {'name': 'Ece', 'role': 'employee', 'salons': 'İpek', 'blocked': true}
        ]
      };
    }))));
    await tester.pumpAndSettle();
    expect(find.text('Toplam 42 • Aktif 40 • Engelli 2'), findsOneWidget);
    expect(find.text('Çalışan • Engelli\nİpek'), findsOneWidget);
    await tester.tap(find.byTooltip('Sonraki sayfa'));
    await tester.pumpAndSettle();
    expect(calls.last['p_page'], 1);
    await tester.enterText(find.byType(TextField), ' Ece ');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(calls.last['p_search'], 'Ece');
    expect(calls.last['p_page'], 0);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Çalışan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<bool?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Engelli').last);
    await tester.pumpAndSettle();
    expect(calls.last, {
      'p_search': 'Ece',
      'p_page': 0,
      'p_role': 'employee',
      'p_blocked': true
    });
  });

  testWidgets(
      'Dizin hata mesajında sunucu verisi göstermez, tekrar denenebilir',
      (tester) async {
    var tries = 0;
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: AdminDirectory(load: (params) async {
      if (tries++ == 0) throw Exception('private');
      return {'total': 0, 'blocked': 0, 'matches': 0, 'users': []};
    }))));
    await tester.pumpAndSettle();
    expect(find.textContaining('private'), findsNothing);
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();
    expect(find.text('Eşleşen kullanıcı yok.'), findsOneWidget);
  });
}
