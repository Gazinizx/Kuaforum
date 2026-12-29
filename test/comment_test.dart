import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/main.dart';
import 'package:kuaforum/data/kuaforum_feed_repository.dart';

class _Comments implements KuaforumFeedRepository {
  final sent = Completer<void>();
  int reads = 0;
  @override
  Future<List<Map<String, dynamic>>> fetchComments(String postId) async {
    if (++reads == 1) throw StateError('offline');
    return [];
  }

  @override
  Future<void> addComment(String postId, String body) => sent.future;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
      'Yorumları yeniden yükler ve gönderim sırasında yazılan yeni taslağı korur',
      (tester) async {
    final repo = _Comments();
    await tester.pumpWidget(MaterialApp(
        home:
            Scaffold(body: FeedCommentsSheet(postId: 'a', repository: repo))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yorumları yeniden yükle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'İlk yorum');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Yeni yorum');
    repo.sent.complete();
    await tester.pumpAndSettle();
    expect(find.text('Yeni yorum'), findsOneWidget);
    expect(repo.reads, 3);
  });
}
