import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/management.dart';

void main() {
  Map<String, dynamic>? result;
  Future<void> open(WidgetTester tester, Widget dialog) async {
    result = null;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () async {
                      result = await showDialog<Map<String, dynamic>>(
                          context: context, builder: (_) => dialog);
                    },
                    child: const Text('Aç'))))));
    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
  }

  testWidgets('Hizmet için belirli uzmanların seçilmesi', (tester) async {
    await open(
        tester,
        const SalonServiceEditor(
            service: {'name': 'Kesim', 'price': 150, 'minutes': 30},
            team: {'a': 'Ayşe', 'b': 'Buse'}));
    await tester.ensureVisible(find.text('Tüm uzmanlar'));
    await tester.tap(find.text('Tüm uzmanlar'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(result, isNull);
    await tester.ensureVisible(find.text('Buse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buse'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(result!['staff_ids'], ['b']);
  });

  testWidgets(
      'service requires fields, accepts Turkish decimal comma and trims name',
      (tester) async {
    await open(tester, const SalonServiceEditor());
    await save(tester);
    expect(find.text('Hizmet adı girin.'), findsOneWidget);
    expect(find.text('5–480 dakika girin.'), findsOneWidget);
    expect(result, isNull);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '  Kesim ');
    await tester.enterText(fields.at(1), '249,99');
    await tester.enterText(fields.at(2), '45');
    await save(tester);
    expect(result,
        {'name': 'Kesim', 'price': 249.99, 'minutes': 45, 'active': true});
  });

  testWidgets('service can be paused without changing other values',
      (tester) async {
    const service = {
      'name': 'Fön',
      'price': 120,
      'minutes': 20,
      'active': true
    };
    await open(tester, const SalonServiceEditor(service: service));
    await tester.tap(find.text('Randevuya açık'));
    await tester.pumpAndSettle();
    await save(tester);
    expect(result, {...service, 'active': false});
  });

  testWidgets('hours require same day and support midnight as end',
      (tester) async {
    await open(tester, const SalonHoursEditor(day: 1));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(1), '08:59');
    await save(tester);
    expect(find.text('Açılıştan sonra olmalı.'), findsOneWidget);
    await tester.enterText(fields.at(1), '24:00');
    await save(tester);
    expect(result, {'opens': 540, 'closes': 1440});
  });

  testWidgets(
      'leave rejects negative interval and saves Istanbul midnight in UTC',
      (tester) async {
    await open(tester, const SalonLeaveEditor(staff: {'staff': 'Ece'}));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(1), '09:00');
    await save(tester);
    expect(find.text('Bitiş, başlangıçtan sonra olmalı.'), findsOneWidget);
    await tester.enterText(fields.at(0), '00:00');
    await tester.enterText(fields.at(1), '24:00');
    await save(tester);
    expect(result?['staff_id'], 'staff');
    final start = DateTime.parse(result!['starts_at']);
    final end = DateTime.parse(result!['ends_at']);
    expect(start.isUtc, isTrue);
    expect(start.hour, 21);
    expect(end.difference(start), const Duration(days: 1));
  });

  testWidgets('salon details reject blank address and preserve initial name',
      (tester) async {
    await open(tester, const SalonDetailsEditor(name: 'Ada', address: ''));
    await save(tester);
    expect(find.text('En az 5 karakter girin.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, ' Ana Cadde 10 ');
    await save(tester);
    expect(result, {'name': 'Ada', 'address': 'Ana Cadde 10'});
  });

  testWidgets(
      'only another staff member is removable, and removal requires confirmation',
      (tester) async {
    int calls = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Column(children: [
      SalonMemberTile(
          name: 'Salon', isCurrentUser: true, onRemove: () => calls++),
      const SalonMemberTile(name: 'Ada', isCurrentUser: false),
      SalonMemberTile(
          name: 'Ece', isCurrentUser: false, onRemove: () => calls++),
    ]))));
    final remove = find.byTooltip('Ekipten çıkar');
    expect(remove, findsOneWidget);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(find.text('Ece ekipten çıkarılsın mı?'), findsOneWidget);
    expect(find.textContaining('davetler geçerli kalır'), findsOneWidget);
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ekipten çıkar'));
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets(
      'Saatleri birden fazla güne kopyalar ve kapalı yap seçeneğini ayırır',
      (tester) async {
    await open(
        tester,
        const SalonHoursEditor(
            day: 7, previous: {'opens': 540, 'closes': 1140}));
    expect(find.text('Kapalı yap'), findsOneWidget);
    await tester.tap(find.text('Diğer günlere uygula'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pazartesi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pazartesi'));
    await tester.pumpAndSettle();
    expect(find.text('Kapalı yap'), findsNothing);
    await save(tester);
    expect(result, {
      'opens': 540,
      'closes': 1140,
      'days': [1, 7]
    });
  });

  testWidgets('Çalışanın tam gün izni ertesi gün için Türkiye saatinde başlar',
      (tester) async {
    await open(
        tester, const SalonLeaveEditor(staff: {'x': 'Deniz'}, employee: true));
    await tester.tap(find.text('Tüm gün'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    await save(tester);
    final from = DateTime.parse(result!['starts_at']);
    final to = DateTime.parse(result!['ends_at']);
    expect(from.isAfter(DateTime.now()), isTrue);
    expect(from.hour, 21);
    expect(to.difference(from), const Duration(days: 1));
  });
  testWidgets('Başvuruda adı ve adresi birlikte doğrular', (tester) async {
    await open(tester,
        const SalonDetailsEditor(name: '', address: '', application: true));
    await tester.tap(find.text('Başvuruyu gönder'));
    await tester.pumpAndSettle();
    expect(find.text('En az 2 karakter girin.'), findsOneWidget);
    expect(find.text('En az 5 karakter girin.'), findsOneWidget);
    expect(result, isNull);
  });
}
