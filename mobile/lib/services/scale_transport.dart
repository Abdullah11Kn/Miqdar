import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// One answer from the scale, whichever way it was reached.
class ScaleReply {
  const ScaleReply(this.status, this.body, {this.text = ''});

  /// Builds a reply from raw bytes: [body] is null when they are not a JSON object, such as a
  /// tunnel's error page.
  factory ScaleReply.fromBytes(int status, List<int> bytes) {
    final text = utf8.decode(bytes, allowMalformed: true);
    Map<String, dynamic>? body;
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) body = decoded;
    } catch (_) {}
    return ScaleReply(status, body, text: text);
  }

  final int status;
  final Map<String, dynamic>? body;

  /// The answer as text, for telling what went wrong when it is not JSON.
  final String text;

  bool get ok => status == 200 && body != null;
}

/// How the app reaches the scale. Two adapters: [LanScaleTransport], the scale's own address on
/// the same network, and `CloudScaleLink`, through Supabase from any network. Both answer with the
/// same paths and JSON, so nothing above this needs to know which one is in use.
abstract interface class ScaleTransport {
  /// Where the scale is reached, for messages ("Cannot connect to ...").
  String get where;

  Future<ScaleReply> get(String path, {required Duration timeout});

  Future<ScaleReply> post(String path, Map<String, dynamic> body, {required Duration timeout});

  /// The live status, as `GET /scale/live` answers it.
  Future<ScaleReply> live();
}

/// The scale's own address, on the same Wi-Fi (or through the public tunnel).
class LanScaleTransport implements ScaleTransport {
  LanScaleTransport({required this.baseUrl, required http.Client client, this.apiToken = ''}) : _client = client;

  String baseUrl;
  final String apiToken;
  final http.Client _client;

  @override
  String get where => baseUrl;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (apiToken.isNotEmpty) 'Authorization': 'Bearer $apiToken',
      };

  @override
  Future<ScaleReply> get(String path, {required Duration timeout}) async {
    final response = await _client.get(Uri.parse('$baseUrl$path'), headers: _headers).timeout(timeout);
    return ScaleReply.fromBytes(response.statusCode, response.bodyBytes);
  }

  @override
  Future<ScaleReply> post(String path, Map<String, dynamic> body, {required Duration timeout}) async {
    final response = await _client
        .post(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(body))
        .timeout(timeout);
    return ScaleReply.fromBytes(response.statusCode, response.bodyBytes);
  }

  @override
  Future<ScaleReply> live() => get('/scale/live', timeout: const Duration(seconds: 4));
}
