import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_service.dart';
import 'supabase_session.dart';

/// Gemini through Miqdar's server (the Supabase Edge Function `gemini`, issue #45 ticket #50), so the
/// app holds no Gemini key. The app sends {"model", "request"}; the server checks the session and the
/// daily allowance, adds the key, and returns Google's answer unchanged.
abstract class GeminiRelay {
  /// Set at launch when the build has the Supabase settings; [GeminiNutritionService] then uses it.
  static GeminiRelay? shared;

  Uri get url;

  /// Headers for one request, with a fresh session. Throws when this phone cannot get a session.
  Future<Map<String, String>> headers();
}

class SupabaseGeminiRelay implements GeminiRelay {
  SupabaseGeminiRelay(this._client)
      : url = Uri.parse('${SupabaseAccountService.projectUrl}/functions/v1/gemini');

  final SupabaseClient _client;

  @override
  final Uri url;

  /// Null when Supabase was not started (a build without its settings).
  static GeminiRelay? start() {
    try {
      return SupabaseGeminiRelay(Supabase.instance.client);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Map<String, String>> headers() async {
    final session = await ensureSupabaseSession(_client);
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${session.accessToken}',
      'apikey': SupabaseAccountService.publishableKey,
    };
  }
}
