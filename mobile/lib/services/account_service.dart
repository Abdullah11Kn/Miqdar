import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Who is signed in. The diary stays on the phone; the account only says who the person is.
class CloudAccount {
  const CloudAccount({required this.userId, required this.provider, this.email, this.name});

  final String userId;

  /// 'apple' for now.
  final String provider;
  final String? email;
  final String? name;
}

/// Why signing in, out or deleting did not work. [code]: unavailable, network or failed.
class AccountException implements Exception {
  const AccountException(this.code, [this.detail]);
  final String code;
  final String? detail;

  @override
  String toString() => 'AccountException($code${detail == null ? '' : ': $detail'})';
}

/// Miqdar accounts, behind one interface so tests can use a fake.
abstract class AccountService {
  /// Set once at launch by [SupabaseAccountService.start]; used by every controller.
  static AccountService shared = const NoAccountService();

  /// False in a build made without the Supabase settings, or where Apple sign-in cannot run.
  bool get available;

  /// The signed-in account, or null. Anonymous sessions (used for linking a scale) do not count.
  CloudAccount? get current;

  /// Opens Apple's sheet. Returns null when the person cancels it.
  Future<CloudAccount?> signInWithApple();

  Future<void> signOut();

  /// Deletes the account on the server, then signs out on this phone.
  Future<void> deleteAccount();
}

class NoAccountService implements AccountService {
  const NoAccountService();

  @override
  bool get available => false;

  @override
  CloudAccount? get current => null;

  @override
  Future<CloudAccount?> signInWithApple() async => throw const AccountException('unavailable');

  @override
  Future<void> signOut() async {}

  @override
  Future<void> deleteAccount() async => throw const AccountException('unavailable');
}

class SupabaseAccountService implements AccountService {
  SupabaseAccountService._(this._client);

  final SupabaseClient _client;

  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// The project's address and public key, as built into the app.
  static String get projectUrl => _url;
  static String get publishableKey => _key;

  /// Connects to Supabase when the build carries its address and public key; otherwise, or if
  /// that fails, accounts are simply unavailable and the app works as before.
  static Future<AccountService> start() async {
    if (_url.isEmpty || _key.isEmpty) return const NoAccountService();
    try {
      await Supabase.initialize(url: _url, publishableKey: _key);
      return SupabaseAccountService._(Supabase.instance.client);
    } catch (_) {
      return const NoAccountService();
    }
  }

  @override
  bool get available => Platform.isIOS || Platform.isMacOS;

  @override
  CloudAccount? get current {
    final user = _client.auth.currentUser;
    if (user == null || user.isAnonymous) return null;
    return _accountOf(user);
  }

  CloudAccount _accountOf(User user, {String? name}) {
    final meta = user.userMetadata ?? const {};
    final saved = (meta['full_name'] ?? meta['name'])?.toString();
    return CloudAccount(
      userId: user.id,
      provider: user.appMetadata['provider']?.toString() ?? 'apple',
      email: user.email,
      name: (name != null && name.isNotEmpty) ? name : (saved != null && saved.isNotEmpty ? saved : null),
    );
  }

  @override
  Future<CloudAccount?> signInWithApple() async {
    // Apple signs a hash of a one-time value; Supabase checks it against the value itself.
    final rawNonce = _nonce();
    final AuthorizationCredentialAppleID credential;
    try {
      credential = await SignInWithApple.getAppleIDCredential(
        scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
        nonce: sha256.convert(utf8.encode(rawNonce)).toString(),
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      throw AccountException('failed', e.message);
    } on SignInWithAppleNotSupportedException {
      throw const AccountException('unavailable');
    }
    final idToken = credential.identityToken;
    if (idToken == null) throw const AccountException('failed', 'Apple gave no identity token');

    final AuthResponse response;
    try {
      response = await _client.auth
          .signInWithIdToken(provider: OAuthProvider.apple, idToken: idToken, nonce: rawNonce)
          .timeout(const Duration(seconds: 20));
    } on AuthException catch (e) {
      throw AccountException('failed', e.message);
    } on SocketException {
      throw const AccountException('network');
    } on TimeoutException {
      throw const AccountException('network');
    }
    final user = response.user;
    if (user == null) throw const AccountException('failed', 'no user');

    // Apple gives the name only the first time someone signs in to this app, so keep it.
    final name = [credential.givenName, credential.familyName]
        .whereType<String>()
        .where((p) => p.trim().isNotEmpty)
        .join(' ')
        .trim();
    if (name.isNotEmpty) {
      try {
        await _client.auth.updateUser(UserAttributes(data: {'full_name': name}));
      } catch (_) {
        // The name is a convenience; the account works without it.
      }
    }
    return _accountOf(user, name: name);
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // Signing out on this phone never needs the network to succeed.
    }
  }

  @override
  Future<void> deleteAccount() async {
    try {
      await _client.rpc('delete_my_account').timeout(const Duration(seconds: 20));
    } on PostgrestException catch (e) {
      throw AccountException('failed', e.message);
    } on SocketException {
      throw const AccountException('network');
    } on TimeoutException {
      throw const AccountException('network');
    }
    await signOut();
  }

  static String _nonce([int length = 32]) {
    const chars = '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(length, (_) => chars[random.nextInt(chars.length)]).join();
  }
}
