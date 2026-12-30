import 'package:supabase_flutter/supabase_flutter.dart';

class KuaforumMessagingRepository {
  KuaforumMessagingRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final id = _client.auth.currentUser?.id;
    if (id == null)
      throw const AuthException('Mesajlaşmak için giriş yapmalısın.');
    return id;
  }

  Future<String> startBusinessConversation(String businessId) async {
    final result = await _client.rpc(
      'start_business_conversation',
      params: {'p_business_id': businessId},
    );
    if (result is String && result.isNotEmpty) return result;
    throw const PostgrestException(message: 'İşletme sohbeti başlatılamadı.');
  }

  Future<List<Map<String, dynamic>>> searchBusinesses(String query) async {
    final term = query.trim();
    if (term.isEmpty) return const [];
    final rows = await _client
        .from('businesses')
        .select('id,name,address,logo_url')
        .eq('status', 'active')
        .ilike('name', '%$term%')
        .order('name')
        .limit(20);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<String> startEmployeeConversation(String employeeUserId) async {
    final result = await _client.rpc(
      'start_employee_conversation',
      params: {'p_employee_user_id': employeeUserId},
    );
    if (result is String && result.isNotEmpty) return result;
    throw const PostgrestException(message: 'Sohbet başlatılamadı.');
  }

  Future<List<Map<String, dynamic>>> fetchConversations() async {
    // Resolve the peer from conversation_participants, including direct chats.
    final result = await _client.rpc<List>('salon_inbox');
    return List<Map<String, dynamic>>.from(result);
  }

  Future<List<Map<String, dynamic>>> fetchMessages(
      String conversationId) async {
    final rows = await _client
        .from('messages')
        .select('id,conversation_id,sender_id,body,created_at')
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> sendMessage(String conversationId, String body) async {
    final text = body.trim();
    if (text.isEmpty) {
      throw const PostgrestException(message: 'Mesaj boş olamaz.');
    }
    if (text.length > 2000) {
      throw const PostgrestException(
          message: 'Mesaj en fazla 2000 karakter olabilir.');
    }
    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': _userId,
      'body': text,
    });
  }
}
