import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/customer.dart';
import 'package:kuaforum/data/kuaforum_feed_repository.dart';

const _salon = <String, dynamic>{
  'id': 'business',
  'name': 'Işıl',
  'address': 'İzmir, Çeşme',
  'salon_hours': [
    {'weekday': 1, 'opens': 600, 'closes': 1080}
  ],
  'salon_services': [
    {
      'id': 'cut',
      'name': 'Saç kesimi',
      'price': 450,
      'minutes': 30,
      'active': true
    },
    {
      'id': 'color',
      'staff_ids': ['other'],
      'name': 'Boya',
      'price': 1200,
      'minutes': 75,
      'active': true
    },
    {
      'id': 'style',
      'name': 'Topuz',
      'price': 200,
      'minutes': 10,
      'active': false
    }
  ]
};

class _TestRepository extends SalonRepository {
  final saved = <String>{};
  final bookings = <(String, String, String, DateTime)>[];
  int slotCalls = 0;
  String? portfolioStaff;

  @override
  Future<List<KuaforumFeedPost>> portfolio(
      String business, String? staff) async {
    portfolioStaff = staff;
    if (fail) throw Exception('network');
    if (staff == null) return [];
    return [
      KuaforumFeedPost(
          id: '1',
          businessId: business,
          authorUserId: staff,
          authorName: 'Derya',
          businessName: 'Işıl',
          businessOwnerId: 'owner',
          isEmployeePost: true,
          isOwnPost: false,
          caption: 'Küt kesim',
          mediaUrl: 'local',
          mediaType: 'video',
          createdAt: DateTime.utc(2026),
          likeCount: 1,
          isLikedByMe: false)
    ];
  }

  bool closed = false;
  bool fail = false;

  @override
  Future<List<Map<String, dynamic>>> salons() async => [_salon];

  @override
  Future<Set<String>> favorites() async => {...saved};

  @override
  Future<void> setFavorite(String business, bool enabled) async {
    if (enabled) {
      saved.add(business);
    } else {
      saved.remove(business);
    }
  }

  @override
  Future<SalonInfo> details(String business) async => (
        salon: {..._salon, 'is_temporarily_closed': closed},
        staff: [
          {'id': 'staff', 'name': 'Derya'}
        ],
        reviews: [
          {
            'rating': 5,
            'comment': 'Çok memnun kaldım',
            'service_name': 'Kesim',
            'staff_name': 'Derya'
          }
        ]
      );

  @override
  Future<List<DateTime>> slots(
      String business, String service, String staff, DateTime day) async {
    slotCalls++;
    return [DateTime.utc(day.year, day.month, day.day, 9, 15)];
  }

  @override
  Future<void> book(String business, String service, String staff,
      DateTime start, num price, int minutes, String name) async {
    if (fail) throw Exception('occupied');
    bookings.add((business, service, staff, start));
  }
}

class _Shops extends _TestRepository {
  @override
  Future<List<Map<String, dynamic>>> salons() async => [
        {..._salon, 'salon_hours': []},
        {
          ..._salon,
          'id': 'second',
          'name': 'Zümrüt',
          'salon_hours': [
            for (int i = 1; i <= 7; i++)
              {'weekday': i, 'opens': 0, 'closes': 1440}
          ],
          'salon_services': [
            {'name': 'Boya', 'price': 750, 'active': true}
          ]
        }
      ];
}

void main() {
  test(
      'Türkiye saatinde açılış dahil, kapanış hariç ve geçici kapanış öncelikli',
      () {
    expect(salonOpenAt(_salon, DateTime.utc(2026, 3, 2, 6, 59)), isFalse);
    expect(salonOpenAt(_salon, DateTime.utc(2026, 3, 2, 7)), isTrue);
    expect(salonOpenAt(_salon, DateTime.utc(2026, 3, 2, 15)), isFalse);
    expect(salonOpenAt(_salon, DateTime.utc(2026, 3, 3, 7)), isFalse);
    expect(
        salonOpenAt({..._salon, 'is_temporarily_closed': true},
            DateTime.utc(2026, 3, 2, 7)),
        isFalse);
    expect(matchesSalon(_salon, 'İzmi̇r  IŞIL ÇESME'), isTrue);
  });

  testWidgets(
      'Dar ekranda hizmete göre fiyat sırası, açık salonlar ve temizleme',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: SalonSearch(repository: _Shops()))));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Boya');
    await tester.pumpAndSettle();
    Future<void> tap(String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await tap('Sırala');
    await tap('Fiyat artan');
    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(y('Zümrüt'), lessThan(y('Işıl')));
    expect(find.textContaining('₺1200'), findsOneWidget);
    expect(find.textContaining('₺450'), findsNothing);
    await tap('Fiyat artan');
    await tap('Fiyat azalan');
    expect(y('Zümrüt'), greaterThan(y('Işıl')));
    await tap('Şu an açık');
    expect(find.text('Işıl'), findsNothing);
    expect(find.text('Zümrüt'), findsOneWidget);
    await tap('Filtreleri temizle');
    expect(find.text('Işıl'), findsOneWidget);
    expect(find.textContaining('₺450'), findsOneWidget);
    expect(find.text('Boya'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Hizmeti vermeyen uzmana saat sunulmaz', (tester) async {
    final repo = _TestRepository();
    await tester.pumpWidget(MaterialApp(
        home: SalonDetail(
            businessId: 'business', staffId: 'staff', repository: repo)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Boya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Boya'));
    await tester.pumpAndSettle();
    expect(repo.slotCalls, 0);
    expect(find.text('Bu hizmet için şu an uygun uzman yok.'), findsOneWidget);
  });
  testWidgets('Portfolyo hatasından sonra yeniden deneme ve uzman filtresi',
      (tester) async {
    final repo = _TestRepository()..fail = true;
    await tester.pumpWidget(MaterialApp(
        home: SalonDetail(
            businessId: 'business', staffId: 'staff', repository: repo)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Portfolyoyu incele'));
    await tester.pumpAndSettle();
    expect(repo.portfolioStaff, 'staff');
    repo.fail = false;
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();
    expect(find.text('Küt kesim'), findsOneWidget);
    await tester.tap(find.text('Tüm salon'));
    await tester.pumpAndSettle();
    expect(repo.portfolioStaff, isNull);
    expect(find.text('Henüz paylaşım yok.'), findsOneWidget);
  });

  test('Arama aynı hizmete bütçe ve Türkçe karakterli arama uygular', () {
    expect(matchesSalon(_salon, 'isil CESME saç', maxPrice: 450), isTrue);
    expect(matchesSalon(_salon, 'izmir boya', maxPrice: 450), isFalse);
    expect(matchesSalon(_salon, 'topuz'), isFalse);
    expect(matchesSalon(_salon, '', maxPrice: 250), isFalse);
  });

  test('Türkiye saati cihazın saat diliminden bağımsızdır', () {
    expect(salonSlotLabel(DateTime.parse('2026-03-01T21:45:00Z')), '00:45');
    expect(
        salonSlotLabel(DateTime.parse('2026-03-02T00:45:00+03:00')), '00:45');
  });

  testWidgets('Favori kaydı ve filtresi birlikte güncellenir', (tester) async {
    final repo = _TestRepository();
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: SalonSearch(repository: repo))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Favorilere ekle'));
    await tester.pumpAndSettle();
    expect(repo.saved, {'business'});
    await tester.tap(find.text('Favorilerim'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Favorilerden çıkar'));
    await tester.pumpAndSettle();
    expect(repo.saved, isEmpty);
    expect(find.text('Eşleşen salon yok'), findsOneWidget);
  });

  testWidgets('Kapalı salonun yorumları görünür, rezervasyon kapalıdır',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: SalonDetail(
            businessId: 'business',
            repository: _TestRepository()..closed = true)));
    await tester.pumpAndSettle();
    expect(find.text('Salon geçici olarak kapalı.'), findsOneWidget);
    expect(find.text('Çok memnun kaldım'), findsOneWidget);
    expect(find.text('Hizmet seç'), findsNothing);
  });

  testWidgets('Gönderiden seçilen uzmanla saat onayı, çakışma ve tekrar deneme',
      (tester) async {
    final repo = _TestRepository();
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => SalonDetail(
                                businessId: 'business',
                                staffId: 'staff',
                                repository: repo))),
                    child: const Text('Salonu aç'))))));
    await tester.tap(find.text('Salonu aç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saç kesimi'));
    await tester.pumpAndSettle();
    expect(repo.slotCalls, 1);
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pumpAndSettle();
    Future<void> choose(String action) async {
      await tester.tap(find.text('12:15'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    await choose('Vazgeç');
    expect(repo.bookings, isEmpty);
    repo.fail = true;
    await choose('Talep gönder');
    expect(repo.bookings, isEmpty);
    expect(repo.slotCalls, 2);
    repo.fail = false;
    await choose('Talep gönder');
    expect(repo.bookings.single.$1, 'business');
    expect(repo.bookings.single.$2, 'cut');
    expect(repo.bookings.single.$3, 'staff');
    expect(repo.bookings.single.$4.hour, 9);
    expect(find.text('Salonu aç'), findsOneWidget);
  });
}
