import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuaforum/data/account_status.dart';
import 'package:kuaforum/data/kuaforum_messaging_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late HttpServer server;
  late SupabaseClient client;
  late List<Map<String, dynamic>> response;
  final paths = <String>[];
  const account = {
    'account_type': 'customer',
    'is_admin': false,
    'is_blocked': false
  };

  setUp(() async {
    paths.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    client = SupabaseClient('http://127.0.0.1:${server.port}', 'local-test');
    server.listen((request) async {
      paths.add(request.uri.toString());
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });
  });

  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  test('Only the current account RPC is used, including for administrators',
      () async {
    for (final row in [
      account,
      {...account, 'is_admin': true},
      {...account, 'is_blocked': true},
      {...account, 'account_type': 'business_owner'}
    ]) {
      response = [row];
      expect(await loadAccountStatus(client), row);
    }
    expect(paths, List.filled(4, '/rest/v1/rpc/get_my_account_status'));
  });
  test('Missing or ambiguous account is never treated as a valid role',
      () async {
    response = [];
    expect(await loadAccountStatus(client), isNull);
    response = [account, account];
    await expectLater(loadAccountStatus(client), throwsStateError);
    response = [
      {'account_type': 'customer'}
    ];
    await expectLater(loadAccountStatus(client), throwsFormatException);
  });

  test('Direct chats load without a customer or employee relation', () async {
    response = [
      {'id': 'direct', 'employee_id': null, 'business_id': null}
    ];
    final repo = KuaforumMessagingRepository(client: client);
    expect(await repo.fetchConversations(), response);
    expect(paths, ['/rest/v1/rpc/salon_inbox']);
  });
}
