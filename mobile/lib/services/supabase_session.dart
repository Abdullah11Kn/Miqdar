import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// This phone's Supabase session: the Apple account when signed in, otherwise an anonymous one,
/// made the first time something needs it (linking a scale, asking Gemini). Throws on failure.
Future<Session> ensureSupabaseSession(SupabaseClient client) async {
  var session = client.auth.currentSession;
  if (session == null) {
    await client.auth.signInAnonymously().timeout(const Duration(seconds: 15));
    session = client.auth.currentSession;
  } else if (session.isExpired) {
    await client.auth.refreshSession().timeout(const Duration(seconds: 15));
    session = client.auth.currentSession;
  }
  if (session == null) throw StateError('no Supabase session');
  return session;
}
