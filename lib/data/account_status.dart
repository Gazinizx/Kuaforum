import 'package:supabase_flutter/supabase_flutter.dart';

/// The server scopes the result to auth.uid(). No profile IDs are sent.
Future<Map<String, dynamic>?> loadAccountStatus(SupabaseClient client) async {
  final rows = await client.rpc<List>('get_my_account_status');
  if (rows.isEmpty) return null;
  final row = rows.single as Map<String, dynamic>;
  if (row['is_admin'] is! bool ||
      row['is_blocked'] is! bool ||
      row['account_type'] is! String) {
    throw const FormatException('Hesap durumu doğrulanamadı.');
  }
  return row;
}
