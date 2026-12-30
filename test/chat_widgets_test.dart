import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/chat_widgets.dart';
import 'package:kuaforum/data/kuaforum_feed_repository.dart';

void main() {
  test('Message dates use local calendar days across year boundaries', () {
    final now = DateTime(2027, 1, 1, 0, 30);
    expect(messageTime('2026-12-31T23:59:00', now: now), 'Dün');
    expect(messageTime('2027-01-01T00:05:00', now: now), '00:05');
    expect(messageTime('2026-12-30T23:59:00', now: now), '30.12.2026');
    expect(messageTime(null), '');
  });
  test('Media validation matches salon-feed storage limits', () {
    expect(mediaProblem('image.JPG', 50 * 1024 * 1024, video: false), isNull);
    expect(mediaProblem('film.mp4', 50 * 1024 * 1024 + 1, video: true),
        contains('50 MB'));
    expect(mediaProblem('image.webp', 0, video: false), isNotNull);
    expect(mediaProblem('film.mov', 120, video: false), isNotNull);
    expect(mediaProblem('image.heic', 120, video: false), isNotNull);
  });
  testWidgets('Long messages wrap on narrow screens and show time',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: ChatBubble(
                    mine: false,
                    text: 'Saç kesimi ve bakım ' * 20,
                    timestamp: '2026-02-04T10:45:00',
                    showDay: true)))));
    expect(find.text('10:45'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
