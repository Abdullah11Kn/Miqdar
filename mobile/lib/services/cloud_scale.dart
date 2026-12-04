import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'scale_transport.dart';
import 'supabase_session.dart';

/// Reaching the scale from any network, through Supabase (issue #45, #48).
///
/// The phone claims a scale with the code from its QR (one phone at a time) and gets a session.
/// Both the phone and the scale's bridge (cloud_bridge.py) join the private Realtime channel
/// `scale:<scale_id>:<session>`. The phone sends "request" messages and gets "response" messages,
/// and the bridge pushes "live" status twice a second. Photos come back as paths in the private
/// bucket; [CloudScaleLink] downloads them and puts them back as image_base64, so to the rest of
/// the app an answer looks exactly like one from the scale's own address over Wi-Fi.

/// The scale this phone holds.
class ScaleClaim {
  const ScaleClaim({required this.scaleId, required this.session, required this.name});

  final String scaleId;
  final String session;
  final String name;
}

/// Why linking failed. [code]: unavailable, invalid_code, network or failed.
class ScaleCloudException implements Exception {
  const ScaleCloudException(this.code, [this.detail]);
  final String code;
  final String? detail;

  @override
  String toString() => 'ScaleCloudException($code${detail == null ? '' : ': $detail'})';
}

/// One open channel to a linked scale. Implemented with Supabase, and with a fake in tests.
abstract class ScaleChannel {
  /// Every broadcast from the scale: (event, its payload).
  Stream<(String, Map<String, dynamic>)> get messages;

  /// Joins the channel. False if Supabase refused or did not answer.
  Future<bool> open();

  Future<void> send(String event, Map<String, dynamic> payload);

  /// A photo from the private bucket.
  Future<Uint8List> download(String path);

  Future<void> close();
}

/// Claims and releases scales, and opens their channels.
abstract class ScaleCloud {
  /// Set once at launch; used by every controller.
  static ScaleCloud shared = const NoScaleCloud();

  /// False in a build made without the Supabase settings.
  bool get available;

  /// The scale this phone holds, or null for none. Never signs in: a phone that has not linked a
  /// scale has no session. Throws [ScaleCloudException] when it cannot find out.
  Future<ScaleClaim?> myClaim();

  /// Claims a scale with the code from its QR. A newer claim by another phone takes it over.
  Future<ScaleClaim> claim(String scaleId, String code);

  Future<void> release(String scaleId);

  ScaleChannel channelFor(ScaleClaim claim);
}

class NoScaleCloud implements ScaleCloud {
  const NoScaleCloud();

  @override
  bool get available => false;

  @override
  Future<ScaleClaim?> myClaim() async => null;

  @override
  Future<ScaleClaim> claim(String scaleId, String code) async => throw const ScaleCloudException('unavailable');

  @override
  Future<void> release(String scaleId) async {}

  @override
  ScaleChannel channelFor(ScaleClaim claim) => throw const ScaleCloudException('unavailable');
}

class SupabaseScaleCloud implements ScaleCloud {
  SupabaseScaleCloud(this._client);

  final SupabaseClient _client;

  /// Needs Supabase to be started first (SupabaseAccountService.start).
  static ScaleCloud start() {
    try {
      return SupabaseScaleCloud(Supabase.instance.client);
    } catch (_) {
      return const NoScaleCloud();
    }
  }

  @override
  bool get available => true;

  /// A phone needs a session to claim a scale: the Apple account if signed in, otherwise an
  /// anonymous one, made only when the person actually links a scale.
  Future<void> _ensureSession() async {
    try {
      await ensureSupabaseSession(_client);
    } on AuthException catch (e) {
      throw ScaleCloudException('failed', e.message);
    } catch (e) {
      throw ScaleCloudException('network', '$e');
    }
  }

  @override
  Future<ScaleClaim?> myClaim() async {
    if (_client.auth.currentSession == null) return null;
    try {
      final rows = await _client.rpc('scale_my_claim').timeout(const Duration(seconds: 10)) as List<dynamic>;
      if (rows.isEmpty) return null;
      final row = rows.first as Map<String, dynamic>;
      return ScaleClaim(
        scaleId: row['scale_id'] as String,
        session: row['session'] as String,
        name: row['name'] as String? ?? 'Miqdar scale',
      );
    } catch (e) {
      // Not knowing is not the same as having no scale: the caller keeps what it has.
      throw ScaleCloudException('network', '$e');
    }
  }

  @override
  Future<ScaleClaim> claim(String scaleId, String code) async {
    await _ensureSession();
    try {
      final rows = await _client
          .rpc('scale_claim', params: {'p_scale_id': scaleId, 'p_code': code})
          .timeout(const Duration(seconds: 15)) as List<dynamic>;
      final row = rows.first as Map<String, dynamic>;
      return ScaleClaim(
        scaleId: row['scale_id'] as String,
        session: row['session'] as String,
        name: row['name'] as String? ?? 'Miqdar scale',
      );
    } on PostgrestException catch (e) {
      final invalid = e.hint == 'PAIR_CODE_INVALID' || e.message.contains('code not valid');
      throw ScaleCloudException(invalid ? 'invalid_code' : 'failed', e.message);
    } on TimeoutException {
      throw const ScaleCloudException('network');
    } catch (e) {
      if (e is ScaleCloudException) rethrow;
      throw ScaleCloudException('network', '$e');
    }
  }

  @override
  Future<void> release(String scaleId) async {
    if (_client.auth.currentSession == null) return;
    try {
      await _client.rpc('scale_release', params: {'p_scale_id': scaleId}).timeout(const Duration(seconds: 10));
    } catch (_) {
      // Releasing is a courtesy: the next phone's claim takes over anyway.
    }
  }

  @override
  ScaleChannel channelFor(ScaleClaim claim) =>
      _SupabaseScaleChannel(_client, 'scale:${claim.scaleId}:${claim.session}');
}

class _SupabaseScaleChannel implements ScaleChannel {
  _SupabaseScaleChannel(this._client, this._topic);

  final SupabaseClient _client;
  final String _topic;
  final _messages = StreamController<(String, Map<String, dynamic>)>.broadcast();
  RealtimeChannel? _channel;

  @override
  Stream<(String, Map<String, dynamic>)> get messages => _messages.stream;

  @override
  Future<bool> open() async {
    final joined = Completer<bool>();
    final channel = _client.channel(_topic, opts: const RealtimeChannelConfig(private: true));
    // The Dart client hands over the whole broadcast; the bridge puts its data under "payload".
    void forward(String event, Map<String, dynamic> message) {
      final inner = message['payload'];
      if (inner is Map) _messages.add((event, Map<String, dynamic>.from(inner)));
    }

    channel
      ..onBroadcast(event: 'live', callback: (m) => forward('live', m))
      ..onBroadcast(event: 'response', callback: (m) => forward('response', m))
      ..subscribe((status, error) {
        if (joined.isCompleted) return;
        if (status == RealtimeSubscribeStatus.subscribed) joined.complete(true);
        if (status == RealtimeSubscribeStatus.channelError || status == RealtimeSubscribeStatus.timedOut) {
          joined.complete(false);
        }
      });
    _channel = channel;
    final ok = await joined.future.timeout(const Duration(seconds: 15), onTimeout: () => false);
    if (!ok) {
      await _client.removeChannel(channel);
      _channel = null;
    }
    return ok;
  }

  @override
  Future<void> send(String event, Map<String, dynamic> payload) async {
    final channel = _channel;
    if (channel == null) throw const ScaleCloudException('network', 'channel closed');
    // Wrapped so the bridge finds it under "payload", as with every other Realtime client.
    await channel.sendBroadcastMessage(event: event, payload: {'payload': payload});
  }

  @override
  Future<Uint8List> download(String path) =>
      _client.storage.from('scale-photos').download(path).timeout(const Duration(seconds: 30));

  @override
  Future<void> close() async {
    final channel = _channel;
    _channel = null;
    if (channel != null) await _client.removeChannel(channel);
    await _messages.close();
  }
}

/// A linked scale, answering like the scale's own address does: same paths, same JSON, photos
/// included. [ApiService] uses it in place of HTTP while the phone holds a scale.
class CloudScaleLink implements ScaleTransport {
  CloudScaleLink(
    this.claim,
    this._channel, {
    this.liveMaxAge = const Duration(seconds: 3),
    this.resendAfter = const [Duration(seconds: 3), Duration(seconds: 8)],
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final ScaleClaim claim;
  final ScaleChannel _channel;

  /// Live status older than this means the scale is not online.
  final Duration liveMaxAge;

  /// A request not answered yet is sent again (same id, so the scale runs it only once).
  final List<Duration> resendAfter;
  final DateTime Function() _now;

  StreamSubscription<(String, Map<String, dynamic>)>? _sub;
  final _waiting = <String, Completer<Map<String, dynamic>>>{};
  final _photos = <String, String>{};
  Map<String, dynamic>? _live;
  DateTime? _liveAt;
  final _random = Random.secure();
  bool _closed = false;

  /// Joins the scale's channel. False if it could not.
  Future<bool> open() async {
    _sub = _channel.messages.listen(_onMessage);
    return _channel.open();
  }

  bool get online => _liveAt != null && _now().difference(_liveAt!) <= liveMaxAge && _live?['status'] == 200;

  void _onMessage((String, Map<String, dynamic>) message) {
    final (event, payload) = message;
    if (event == 'live') {
      _live = payload;
      _liveAt = _now();
    } else if (event == 'response') {
      final waiter = _waiting.remove(payload['id']);
      if (waiter != null && !waiter.isCompleted) waiter.complete(payload);
    }
  }

  @override
  String get where => 'the scale over the internet';

  /// The latest live status the scale pushed, as /scale/live would answer.
  @override
  Future<ScaleReply> live() async => liveNow();

  ScaleReply liveNow() {
    if (_liveAt == null || _now().difference(_liveAt!) > liveMaxAge) {
      return _json(503, {'error': 'SCALE_OFFLINE'});
    }
    final live = _live!;
    return _json(live['status'] as int? ?? 502, live['body'] ?? const {});
  }

  @override
  Future<ScaleReply> get(String path, {required Duration timeout}) => request('GET', path, timeout: timeout);

  @override
  Future<ScaleReply> post(String path, Map<String, dynamic> body, {required Duration timeout}) =>
      request('POST', path, body: body, timeout: timeout);

  /// Sends one request to the scale and waits for its answer, photos put back in place.
  Future<ScaleReply> request(String method, String path, {Map<String, dynamic>? body, required Duration timeout}) async {
    if (_closed) throw const ScaleCloudException('network', 'link closed');
    final id = List.generate(16, (_) => _random.nextInt(16).toRadixString(16)).join();
    final waiter = Completer<Map<String, dynamic>>();
    _waiting[id] = waiter;
    final message = {'id': id, 'method': method, 'path': path, if (body != null) 'body': body};
    final resends = [
      for (final after in resendAfter)
        if (after < timeout) Timer(after, () => unawaited(_channel.send('request', message).catchError((Object _) {}))),
    ];
    try {
      await _channel.send('request', message);
      final answer = await waiter.future.timeout(timeout);
      final status = answer['status'] as int? ?? 502;
      final restored = await _restorePhotos(answer['body']);
      return _json(status, restored ?? const {});
    } finally {
      for (final t in resends) {
        t.cancel();
      }
      _waiting.remove(id);
    }
  }

  /// Every "image_path" becomes "image_base64" again, as the scale's own address answers.
  Future<dynamic> _restorePhotos(dynamic value) async {
    if (value is List) return [for (final v in value) await _restorePhotos(v)];
    if (value is! Map) return value;
    final out = <String, dynamic>{};
    for (final entry in value.entries) {
      if (entry.key == 'image_path' && entry.value is String) {
        out['image_base64'] = await _photo(entry.value as String);
      } else {
        out[entry.key as String] = await _restorePhotos(entry.value);
      }
    }
    return out;
  }

  Future<String> _photo(String path) async {
    final cached = _photos[path];
    if (cached != null) return cached;
    final encoded = base64Encode(await _channel.download(path));
    if (_photos.length >= 8) _photos.remove(_photos.keys.first);
    _photos[path] = encoded;
    return encoded;
  }

  static ScaleReply _json(int status, Object body) =>
      ScaleReply(status, body is Map ? Map<String, dynamic>.from(body) : null, text: jsonEncode(body));

  Future<void> close() async {
    _closed = true;
    await _sub?.cancel();
    for (final w in _waiting.values) {
      if (!w.isCompleted) w.completeError(const ScaleCloudException('network', 'link closed'));
    }
    _waiting.clear();
    await _channel.close();
  }
}

/// What the QR on the scale's touchscreen holds: `miqdar://link?scale=<id>&code=<code>`. The same
/// two values can be typed by hand when the camera cannot be used.
class ScaleLinkCode {
  const ScaleLinkCode(this.scaleId, this.code);

  final String scaleId;
  final String code;

  static final _scaleId = RegExp(r'^[a-z0-9-]{3,40}$');
  static final _code = RegExp(r'^[0-9a-f]{6,32}$');

  /// The QR's text, or null if it is not a Miqdar scale's code.
  static ScaleLinkCode? parse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'miqdar' || uri.host != 'link') return null;
    return typed(uri.queryParameters['scale'] ?? '', uri.queryParameters['code'] ?? '');
  }

  /// Values typed from the touchscreen, which shows the code in two groups; null if malformed.
  static ScaleLinkCode? typed(String scaleId, String code) {
    final id = scaleId.trim().toLowerCase();
    final clean = code.replaceAll(RegExp(r'\s'), '').toLowerCase();
    if (!_scaleId.hasMatch(id) || !_code.hasMatch(clean)) return null;
    return ScaleLinkCode(id, clean);
  }
}
