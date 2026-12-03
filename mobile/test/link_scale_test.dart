import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:miqdar_mobile/app.dart';
import 'package:miqdar_mobile/app_controller.dart';
import 'package:miqdar_mobile/data/local_database.dart';
import 'package:miqdar_mobile/services/account_service.dart';
import 'package:miqdar_mobile/services/alert_service.dart';
import 'package:miqdar_mobile/services/api_service.dart';
import 'package:miqdar_mobile/services/cloud_scale.dart';
import 'package:miqdar_mobile/services/gemini_service.dart';
import 'package:miqdar_mobile/theme.dart';
import 'package:miqdar_mobile/ui/link_scale_screen.dart';

class _QuietChannel implements ScaleChannel {
  final _messages = StreamController<(String, Map<String, dynamic>)>.broadcast();
  @override
  Stream<(String, Map<String, dynamic>)> get messages => _messages.stream;
  @override
  Future<bool> open() async => true;
  @override
  Future<void> send(String event, Map<String, dynamic> payload) async {}
  @override
  Future<Uint8List> download(String path) async => Uint8List(0);
  @override
  Future<void> close() async {}
}

class _Cloud implements ScaleCloud {
  final tried = <(String, String)>[];
  String failWith = '';

  @override
  bool get available => true;
  @override
  Future<ScaleClaim?> myClaim() async => null;
  @override
  Future<ScaleClaim> claim(String scaleId, String code) async {
    tried.add((scaleId, code));
    if (failWith.isNotEmpty) throw ScaleCloudException(failWith);
    return ScaleClaim(scaleId: scaleId, session: 's1', name: 'Miqdar scale');
  }

  @override
  Future<void> release(String scaleId) async {}
  @override
  ScaleChannel channelFor(ScaleClaim claim) => _QuietChannel();
}

MiqdarController _controller(_Cloud cloud) {
  final client = MockClient((_) async => http.Response('{}', 500));
  return MiqdarController(
    localDatabase: LocalDatabase(),
    apiService: ApiService(
      baseUrl: 'http://not-used.test',
      client: client,
      gemini: GeminiNutritionService(apiKey: 'k', models: const ['m'], client: client),
    ),
    alertService: AlertService(),
    accounts: const NoAccountService(),
    scaleCloud: cloud,
  );
}

/// Opens Link a Scale from a button, so the test can see what it pops with.
Future<List<String?>> _open(WidgetTester tester, MiqdarController controller, {ScaleLinkCode? initial}) async {
  final popped = <String?>[];
  await tester.pumpWidget(MiqdarScope(
    controller: controller,
    child: MaterialApp(
      theme: miqdarTheme(),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => popped.add(await Navigator.of(context).push<String>(
            MaterialPageRoute(builder: (_) => LinkScaleScreen(useCamera: false, initial: initial)),
          )),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return popped;
}

Future<void> _type(WidgetTester tester, String scale, String code) async {
  await tester.tap(find.text('Type the Code Instead'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).at(0), scale);
  await tester.enterText(find.byType(TextField).at(1), code);
  await tester.tap(find.widgetWithText(FilledButton, 'Link'));
  await tester.pumpAndSettle();
}

void main() {
  group('ScaleLinkCode', () {
    test('reads the QR', () {
      final code = ScaleLinkCode.parse('miqdar://link?scale=miqdar-1&code=3f9a2c71b0')!;
      expect((code.scaleId, code.code), ('miqdar-1', '3f9a2c71b0'));
    });

    test('refuses anything else', () {
      for (final raw in [
        'https://example.com/?scale=miqdar-1&code=3f9a2c71b0',
        'miqdar://other?scale=miqdar-1&code=3f9a2c71b0',
        'miqdar://link?scale=Miqdar 1&code=3f9a2c71b0',
        'miqdar://link?scale=miqdar-1&code=zz',
        '5449000000996',
      ]) {
        expect(ScaleLinkCode.parse(raw), isNull, reason: raw);
      }
    });

    test('typed: the touchscreen shows the code in two groups', () {
      final code = ScaleLinkCode.typed(' Miqdar-1 ', '3F9A2 C71B0')!;
      expect((code.scaleId, code.code), ('miqdar-1', '3f9a2c71b0'));
      expect(ScaleLinkCode.typed('miqdar-1', '12'), isNull);
    });
  });

  group('Link a Scale', () {
    testWidgets('typing the code links and returns the scale\'s name', (tester) async {
      final cloud = _Cloud();
      final controller = _controller(cloud);
      final popped = await _open(tester, controller);
      await _type(tester, 'miqdar-1', '3f9a2 c71b0');
      expect(cloud.tried, [('miqdar-1', '3f9a2c71b0')]);
      expect(popped, ['Miqdar scale']);
      expect(controller.linkedScale?.scaleId, 'miqdar-1');
      controller.dispose();
    });

    testWidgets('a used or expired code says so and stays open', (tester) async {
      final cloud = _Cloud()..failWith = 'invalid_code';
      final controller = _controller(cloud);
      final popped = await _open(tester, controller);
      await _type(tester, 'miqdar-1', '3f9a2c71b0');
      expect(find.textContaining('expired or was already used'), findsOneWidget);
      expect(popped, isEmpty);
      expect(controller.linkedScale, isNull);
    });

    testWidgets('a malformed code is caught before anything is sent', (tester) async {
      final cloud = _Cloud();
      final popped = await _open(tester, _controller(cloud));
      await _type(tester, 'miqdar-1', '12');
      expect(find.textContaining('10-character code'), findsOneWidget);
      expect(cloud.tried, isEmpty);
      expect(popped, isEmpty);
    });

    testWidgets('a code from a miqdar:// link links at once', (tester) async {
      final cloud = _Cloud();
      final controller = _controller(cloud);
      final popped = await _open(tester, controller, initial: const ScaleLinkCode('miqdar-1', '3f9a2c71b0'));
      expect(cloud.tried, [('miqdar-1', '3f9a2c71b0')]);
      expect(popped, ['Miqdar scale']);
      controller.dispose();
    });

    testWidgets('no internet says so', (tester) async {
      final cloud = _Cloud()..failWith = 'network';
      await _open(tester, _controller(cloud));
      await _type(tester, 'miqdar-1', '3f9a2c71b0');
      expect(find.textContaining('internet connection'), findsOneWidget);
    });
  });
}
