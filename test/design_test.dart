import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:kuaforum/main.dart'
    show SharePage, LoginEntryPage, FeedCommentsSheet;
import 'package:kuaforum/agenda.dart';
import 'package:kuaforum/salon_theme.dart';
import 'package:kuaforum/management.dart';
import 'package:kuaforum/admin_directory.dart';
import 'package:kuaforum/salon_reports.dart';
import 'package:kuaforum/feed_browser.dart';
import 'package:kuaforum/customer.dart';
import 'package:kuaforum/salon_account.dart';
import 'package:kuaforum/data/kuaforum_feed_repository.dart';

class _Profile extends SalonAccount {
  const _Profile({super.owner, super.employee});
  @override
  Future<List<RowData>> load() async => [
        {'full_name': 'Derya Yıldız'},
        if (owner)
          {
            'id': 'a',
            'name': 'Atölye Işıl',
            'address': 'İzmir, Çeşme',
            'status': 'active'
          }
      ];
}

class _Admin extends AdminList {
  const _Admin(super.section);
  @override
  Future<List<RowData>> load() async => [
        {
          'id': 'a',
          'name': 'Atölye Işıl',
          'address': 'İzmir, Çeşme',
          'details': 'Yanıltıcı paylaşım',
          'feed_posts': {'caption': 'Saç bakımı'},
          'discover_paid': true
        }
      ];
}

class _Comments implements KuaforumFeedRepository {
  @override
  Future<List<RowData>> fetchComments(String id) async => [
        {
          'created_at': '2027-01-02T12:00:00Z',
          'author_name': 'Derya Yıldız',
          'body': 'Bu renk için kaç seans gerekiyor?'
        }
      ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PreviewSalon extends SalonRepository {
  final RowData salon = {
    'id': 'business',
    'name': 'Atölye Işıl',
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
        'name': 'Boya',
        'price': 1200,
        'minutes': 75,
        'active': true
      }
    ]
  };
  @override
  Future<List<RowData>> salons() async => [
        salon,
        {
          ...salon,
          'id': 'b',
          'name': 'Studio Ada',
          'address': 'İzmir, Alsancak'
        }
      ];
  @override
  Future<Set<String>> favorites() async => {'b'};
  @override
  Future<SalonInfo> details(String business) async => (
        salon: salon,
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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in ['Manrope', 'Bodoni', 'MaterialIcons']) {
      final loader = FontLoader(font)
        ..addFont(rootBundle.load(font == 'MaterialIcons'
            ? 'fonts/MaterialIcons-Regular.otf'
            : 'assets/fonts/$font.ttf'));
      await loader.load();
    }
  });
  for (final width in [390, 320]) {
    testWidgets('Ekran düzeni ve yerel yazı tipleri $width', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width.toDouble(), width == 320 ? 690 : 780);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final salon = _PreviewSalon();
      final appointment = <String, dynamic>{
        'customer_id': 'c',
        'business_id': 's',
        'business_name': 'Atölye Işıl',
        'customer_name': 'İpek',
        'service_id': 'cut',
        'service_name': 'Saç kesimi',
        'staff_id': 'd',
        'staff_name': 'Derya',
        'price': 450,
        'starts_at': '2027-01-02T12:00:00Z',
        'ends_at': '2027-01-02T12:30:00Z',
        'status': 'confirmed',
        'can_reschedule': true
      };
      final screens = <String, Widget>{
        'login': const LoginEntryPage(autoResume: false),
        'search': SalonSearch(repository: salon),
        'detail': SalonDetail(repository: salon, businessId: 'business'),
        'share': const SharePage(),
        'agenda': Agenda(
            viewerId: 'c',
            clock: () => DateTime.utc(2027, 1, 2),
            load: () async => [appointment]),
        'discover': FeedBrowser(
            following: false,
            load: (_, __) async => [],
            card: (_) => const SizedBox.shrink()),
        'notices': Notices(
            load: () async => [
                  {
                    'title': 'Randevu onaylandı',
                    'body': 'Saç kesimi • Atölye Işıl',
                    'is_read': false,
                    'created_at': '2027-01-01T11:00:00Z'
                  }
                ]),
        'admin': AdminDirectory(
            load: (_) async => {
                  'total': 5,
                  'blocked': 1,
                  'matches': 5,
                  'users': [
                    {
                      'name': 'İpek',
                      'role': 'employee',
                      'salons': 'Atölye Işıl',
                      'blocked': false
                    }
                  ]
                }),
        'reports': SalonReports(
            load: () async => [
                  {...appointment, 'status': 'completed'}
                ]),
        'service': const SalonServiceEditor(),
        'hours': const SalonHoursEditor(day: 1),
        'leave': const SalonLeaveEditor(staff: {'a': 'Derya'}),
        'application':
            const SalonDetailsEditor(name: '', address: '', application: true),
        'profile': const _Profile(),
        'owner': const _Profile(owner: true),
        'employee': const _Profile(employee: true),
        'comments': FeedCommentsSheet(postId: 'photo', repository: _Comments()),
        'following': FeedBrowser(
            following: true,
            load: (_, __) async => [],
            card: (_) => const SizedBox.shrink()),
        for (int i = 0; i < 3; i++) 'review-$i': _Admin(i),
        'register': const LoginEntryPage(autoResume: false),
      };
      for (final entry in screens.entries) {
        final key = GlobalKey();
        await t.pumpWidget(RepaintBoundary(
            key: key,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: salonTheme(),
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                supportedLocales: const [Locale('tr', 'TR')],
                home: Builder(
                    builder: (c) => MediaQuery(
                        data: MediaQuery.of(c).copyWith(
                            textScaler:
                                TextScaler.linear(width == 320 ? 1.25 : 1)),
                        child: Scaffold(body: entry.value))))));
        if (entry.key == 'search' || entry.key == 'share') {
          final context = t.element(find.byType(Scaffold).first);
          await t.runAsync(() => precacheImage(
              AssetImage(entry.key == 'search'
                  ? 'assets/editorial.png'
                  : 'assets/studio.png'),
              context));
          await t.pump();
        }
        await t.pumpAndSettle();
        if (entry.key == 'register') {
          final button = find.text('Hesabın yok mu? Kayıt ol');
          await t.ensureVisible(button);
          await t.tap(button);
          await t.pumpAndSettle();
          expect(find.text('Hesabını oluştur'), findsOneWidget);
        }
        expect(t.takeException(), isNull, reason: entry.key);
        if (const bool.fromEnvironment('CAPTURE')) {
          await t.runAsync(() async {
            final root =
                key.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final picture = await root.toImage(pixelRatio: 1);
            final png =
                await picture.toByteData(format: ui.ImageByteFormat.png);
            await File('build/${entry.key}-$width.png')
                .writeAsBytes(png!.buffer.asUint8List());
            picture.dispose();
          });
        }
      }
      await t.pumpWidget(const SizedBox());
    });
  }
}
