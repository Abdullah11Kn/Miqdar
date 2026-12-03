import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:miqdar_mobile/app_controller.dart';
import 'package:miqdar_mobile/data/local_database.dart';
import 'package:miqdar_mobile/services/account_service.dart';
import 'package:miqdar_mobile/services/alert_service.dart';
import 'package:miqdar_mobile/services/api_service.dart';
import 'package:miqdar_mobile/services/cloud_scale.dart';
import 'package:miqdar_mobile/services/gemini_service.dart';

final _jpeg = Uint8List.fromList([0xff, 0xd8, 1, 2, 3, 0xff, 0xd9]);

/// Stands in for Supabase and the scale's bridge: answers requests the way cloud_bridge.py does.
class FakeChannel implements ScaleChannel {
  FakeChannel({this.answer, this.dropFirst = 0});

  /// What the "scale" answers to (method, path, body); null means it never answers.
  final Map<String, dynamic>? Function(String method, String path, Map<String, dynamic>? body)? answer;
  int dropFirst;
  final _messages = StreamController<(String, Map<String, dynamic>)>.broadcast();
  final sent = <Map<String, dynamic>>[];
  int downloads = 0;
  bool joinOk = true;
  bool closed = false;

  void pushLive(Map<String, dynamic> body, {int status = 200}) =>
      _messages.add(('live', {'status': status, 'body': body}));

  @override
  Stream<(String, Map<String, dynamic>)> get messages => _messages.stream;

  @override
  Future<bool> open() async => joinOk;

  @override
  Future<void> send(String event, Map<String, dynamic> payload) async {
    sent.add(payload);
    if (dropFirst > 0) {
      dropFirst--;
      return;
    }
    final reply = answer?.call(payload['method'] as String, payload['path'] as String,
        payload['body'] as Map<String, dynamic>?);
    if (reply != null) {
      scheduleMicrotask(() => _messages.add(('response', {'id': payload['id'], ...reply})));
    }
  }

  @override
  Future<Uint8List> download(String path) async {
    downloads++;
    return _jpeg;
  }

  @override
  Future<void> close() async => closed = true;
}

Map<String, dynamic>? _bridge(String method, String path, Map<String, dynamic>? body) => switch (path) {
      '/scale/capture' => {
          'status': 200,
          'body': {'event_id': 'e1', 'weight_g': 180, 'image_path': 'sim/s1/a.jpg'},
        },
      '/scale/capture/latest' => {
          'status': 200,
          'body': {'event_id': 'e1', 'image_path': 'sim/s1/a.jpg'},
        },
      '/scale/plate/add' => {
          'status': 409,
          'body': {'error': 'EMPTY_SCALE', 'message': 'Nothing on the scale'},
        },
      '/scale/plate/photo?step=0' => {
          'status': 200,
          'body': {'image_path': 'sim/s1/b.jpg'},
        },
      '/scale/tare' => {
          'status': 200,
          'body': {'success': true},
        },
      _ => {
          'status': 200,
          'body': {'ok': true},
        },
    };

const _claim = ScaleClaim(scaleId: 'sim', session: 's1', name: 'Simulated scale');

class FakeScaleCloud implements ScaleCloud {
  FakeScaleCloud(this.channel);
  final FakeChannel channel;
  ScaleClaim? holding;
  final released = <String>[];

  @override
  bool get available => true;

  @override
  Future<ScaleClaim?> myClaim() async => holding;

  @override
  Future<ScaleClaim> claim(String scaleId, String code) async {
    if (code != 'good-code') throw const ScaleCloudException('invalid_code');
    return holding = _claim;
  }

  @override
  Future<void> release(String scaleId) async {
    released.add(scaleId);
    holding = null;
  }

  @override
  ScaleChannel channelFor(ScaleClaim claim) => channel;
}

ApiService _api() {
  final client = MockClient((_) async => http.Response('{}', 500));
  return ApiService(
    baseUrl: 'http://not-used.test',
    client: client,
    gemini: GeminiNutritionService(apiKey: 'k', models: const ['m'], client: client),
  );
}

void main() {
  group('CloudScaleLink', () {
    test('live status: offline until the scale sends some, then fresh, then stale', () async {
      var now = DateTime(2026, 12, 3, 12);
      final channel = FakeChannel();
      final link = CloudScaleLink(_claim, channel, clock: () => now);
      await link.open();
      expect(link.live().statusCode, 503);
      expect(link.live().body, contains('SCALE_OFFLINE'));
      channel.pushLive({'live_weight_g': 180.0, 'is_stable': true});
      await Future<void>.delayed(Duration.zero);
      expect(link.online, isTrue);
      expect(jsonDecode(link.live().body)['live_weight_g'], 180.0);
      now = now.add(const Duration(seconds: 4));
      expect(link.online, isFalse);
      expect(link.live().statusCode, 503);
    });

    test('an answer comes back with its photo put back in place, downloaded once', () async {
      final channel = FakeChannel(answer: _bridge);
      final link = CloudScaleLink(_claim, channel);
      await link.open();
      final first = await link.request('POST', '/scale/capture', body: {'save': false}, timeout: const Duration(seconds: 2));
      final body = jsonDecode(utf8.decode(first.bodyBytes)) as Map<String, dynamic>;
      expect(first.statusCode, 200);
      expect(base64Decode(body['image_base64'] as String), _jpeg);
      expect(body.containsKey('image_path'), isFalse);
      await link.request('GET', '/scale/capture/latest', timeout: const Duration(seconds: 2));
      expect(channel.downloads, 1);
    });

    test('a lost request is sent again with the same id', () async {
      final channel = FakeChannel(answer: _bridge, dropFirst: 1);
      final link = CloudScaleLink(_claim, channel, resendAfter: const [Duration(milliseconds: 50)]);
      await link.open();
      final reply = await link.request('POST', '/scale/tare', body: {}, timeout: const Duration(seconds: 2));
      expect(reply.statusCode, 200);
      expect(channel.sent.length, 2);
      expect(channel.sent[0]['id'], channel.sent[1]['id']);
    });

    test('no answer times out', () async {
      final link = CloudScaleLink(_claim, FakeChannel(), resendAfter: const []);
      await link.open();
      expect(
        link.request('POST', '/scale/tare', body: {}, timeout: const Duration(milliseconds: 100)),
        throwsA(isA<TimeoutException>()),
      );
    });
  });

  group('ApiService through the link', () {
    late ApiService api;
    late FakeChannel channel;

    setUp(() async {
      api = _api();
      channel = FakeChannel(answer: _bridge);
      api.cloudScale = CloudScaleLink(_claim, channel);
      await api.cloudScale!.open();
    });

    test('Capture gives the same event as over Wi-Fi, photo included', () async {
      final event = await api.captureFromScale();
      expect(event['event_id'], 'e1');
      expect(base64Decode(event['image_base64'] as String), _jpeg);
    });

    test('scale errors keep their meaning', () async {
      await expectLater(
        api.plateAction('add'),
        throwsA(isA<RecognitionException>().having((e) => e.code, 'code', 'EMPTY_SCALE')),
      );
    });

    test('a plate photo comes back as bytes', () async {
      expect(await api.getPlatePhoto(0), _jpeg);
    });

    test('Zero works', () async {
      expect(await api.remoteScaleTare(), isTrue);
    });

    test('an offline scale says so plainly', () async {
      await expectLater(
        api.getScaleLive(),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('not online'))),
      );
    });
  });

  group('controller', () {
    late FakeChannel channel;
    late FakeScaleCloud cloud;
    late MiqdarController controller;

    setUp(() {
      channel = FakeChannel(answer: _bridge);
      cloud = FakeScaleCloud(channel);
      controller = MiqdarController(
        localDatabase: LocalDatabase(),
        apiService: _api(),
        alertService: AlertService(),
        accounts: const NoAccountService(),
        scaleCloud: cloud,
      );
    });

    test('linking with the QR code uses the scale over the internet', () async {
      await controller.linkScale('sim', 'good-code');
      expect(controller.linkedScale?.scaleId, 'sim');
      expect(controller.apiService.linkedThroughCloud, isTrue);
      channel.pushLive({'live_weight_g': 42.0, 'is_stable': true, 'mode': 'simulated'});
      await Future<void>.delayed(Duration.zero);
      await controller.syncScaleLive();
      expect(controller.scaleDevice.online, isTrue);
      expect(controller.scaleDevice.liveWeightG, 42.0);
    });

    test('a wrong code is refused and nothing changes', () async {
      await expectLater(controller.linkScale('sim', 'old-code'), throwsA(isA<ScaleCloudException>()));
      expect(controller.linkedScale, isNull);
    });

    test('a channel that cannot be joined is not kept', () async {
      channel.joinOk = false;
      await expectLater(controller.linkScale('sim', 'good-code'), throwsA(isA<ScaleCloudException>()));
      expect(controller.linkedScale, isNull);
    });

    test('unlinking releases the scale and goes back to the address', () async {
      await controller.linkScale('sim', 'good-code');
      await controller.unlinkScale();
      expect(controller.linkedScale, isNull);
      expect(cloud.released, ['sim']);
      expect(channel.closed, isTrue);
    });

    test('when another phone takes the scale, this phone lets go and says so', () async {
      await controller.linkScale('sim', 'good-code');
      cloud.holding = null; // another phone's claim replaced this one
      for (var i = 0; i < 6; i++) {
        await controller.syncScaleLive(); // no live status arrives any more
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(controller.linkedScale, isNull);
      expect(controller.scaleTakenByAnotherPhone, isTrue);
      expect(controller.scaleConnectionIssue, contains('no longer linked'));
    });

    test('a scale that is just off stays linked', () async {
      await controller.linkScale('sim', 'good-code');
      for (var i = 0; i < 6; i++) {
        await controller.syncScaleLive();
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(controller.linkedScale, isNotNull);
      expect(controller.scaleConnectionIssue, contains('not online'));
    });
  });
}
