import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/feed_browser.dart';
import 'package:kuaforum/data/kuaforum_feed_repository.dart';

KuaforumFeedPost post(int i) => KuaforumFeedPost(
    id: '$i',
    businessId: 'a',
    authorUserId: 'b',
    authorName: 'İpek Işık',
    businessName: 'Çınar',
    businessOwnerId: 'c',
    isEmployeePost: true,
    isOwnPost: false,
    caption: 'Gönderi $i',
    mediaUrl: '',
    mediaType: i.isEven ? 'video' : 'image',
    createdAt: DateTime.utc(2026),
    likeCount: 0,
    isLikedByMe: false);

Widget screen(Future<List<KuaforumFeedPost>> Function(int, int) load) =>
    MaterialApp(
        home: Scaffold(
            body: FeedBrowser(
                following: false, load: load, card: (p) => Text(p.caption))));

void main() {
  testWidgets('Türkçe çok sözcüklü arama ve medya filtresi birlikte çalışır',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(screen((_, __) async => [post(1), post(2)]));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'cinar isik IPEK');
    await tester.pumpAndSettle();
    expect(find.text('Gönderi 1'), findsOneWidget);
    await tester.tap(find.text('Video'));
    await tester.pumpAndSettle();
    expect(find.text('Gönderi 1'), findsNothing);
    expect(find.text('Gönderi 2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'yok');
    await tester.pumpAndSettle();
    expect(find.text('Eşleşen gönderi bulunamadı.'), findsOneWidget);
    await tester.tap(find.byTooltip('Aramayı temizle'));
    await tester.pumpAndSettle();
    expect(find.text('Gönderi 2'), findsOneWidget);
  });
  testWidgets(
      'İkinci sayfa hatasında ilk gönderileri korur ve tekrarları ayıklar',
      (tester) async {
    final offsets = <int>[];
    await tester.pumpWidget(screen((offset, limit) async {
      offsets.add(offset);
      if (offset == 0) return List.generate(limit, post);
      if (offsets.length == 2) throw StateError('offline');
      return [post(limit - 1), post(limit)];
    }));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daha fazla göster'));
    await tester.pumpAndSettle();
    expect(find.text('Gönderi 0'), findsOneWidget);
    await tester.tap(find.text('Yeniden dene'));
    await tester.pumpAndSettle();
    expect(offsets, [0, 12, 12]);
    expect(find.text('Gönderi 11'), findsOneWidget);
    expect(find.text('Gönderi 12'), findsOneWidget);
    expect(find.text('Daha fazla göster'), findsNothing);
  });
}
