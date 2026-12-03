// End-to-end: the app reaches the scale ONLY through Supabase (issue #45, ticket #48). The app's
// own scale address points at nothing, so every reading and command crosses the internet. Needs no
// Gemini request. Run on a throwaway simulator only, never on Abdullah's own:
//
//   ../start_scale_app.sh --headless --mock          (starts the scale and its cloud bridge; mac-sim in .env)
//   code=$(cd .. && .venv/bin/python supabase/pair_code.py)
//   flutter test integration_test/cloud_scale_flow_test.dart -d <throwaway simulator id> \
//     --dart-define-from-file=<file with SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY> \
//     --dart-define=MIQDAR_TEST_SCALE_ID=mac-sim --dart-define=MIQDAR_TEST_PAIR_CODE=$code
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:miqdar_mobile/app.dart';
import 'package:miqdar_mobile/app_controller.dart';
import 'package:miqdar_mobile/data/local_database.dart';
import 'package:miqdar_mobile/services/account_service.dart';
import 'package:miqdar_mobile/services/alert_service.dart';
import 'package:miqdar_mobile/services/api_service.dart';
import 'package:miqdar_mobile/services/cloud_scale.dart';
import 'package:miqdar_mobile/ui/screens.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('live weight, Zero, automatic detection, plate photos and Capture, all over the internet',
      (tester) async {
    const scaleId = String.fromEnvironment('MIQDAR_TEST_SCALE_ID');
    const code = String.fromEnvironment('MIQDAR_TEST_PAIR_CODE');
    expect(code, isNotEmpty, reason: 'pass --dart-define=MIQDAR_TEST_PAIR_CODE');

    AccountService.shared = await SupabaseAccountService.start();
    ScaleCloud.shared = SupabaseScaleCloud.start();
    final controller = MiqdarController(
      localDatabase: LocalDatabase(),
      apiService: ApiService(baseUrl: 'http://127.0.0.1:9'), // nothing there: only the internet path works
      alertService: AlertService(),
    );

    Future<void> pumpUntil(bool Function() done, {int seconds = 30, String what = ''}) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (!done()) {
        if (DateTime.now().isAfter(end)) fail('Timed out after $seconds s waiting for $what');
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> hold(int seconds) async {
      for (var i = 0; i < seconds * 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> shot(String name) async {
      await hold(1);
      // ignore: avoid_print
      print('SHOT $name');
      await hold(3);
    }

    Future<void> placeFood(double grams) async {
      final reply = await controller.apiService.cloudScale!
          .request('POST', '/scale/simulate', body: {'weight_g': grams}, timeout: const Duration(seconds: 10));
      expect(reply.statusCode, 200, reason: 'simulate $grams g');
    }

    bool near(double grams) => (controller.scaleDevice.liveWeightG - grams).abs() < 3;

    await controller.initialize();
    await controller.deleteAllData();
    final linkedAt = DateTime.now();
    final claim = await controller.linkScale(scaleId, code);
    expect(controller.apiService.linkedThroughCloud, isTrue);
    // ignore: avoid_print
    print('linked to ${claim.name}');

    await tester.pumpWidget(MiqdarApp(controller: controller));
    await pumpUntil(() => find.text('Get Started').evaluate().isNotEmpty, what: 'Welcome');
    await tester.tap(find.text('Get Started').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip').first);
    await pumpUntil(() => find.byType(MainShell).evaluate().length == 1, what: 'Home');

    await pumpUntil(() => controller.scaleDevice.online, what: 'live status over the internet');
    // ignore: avoid_print
    print('TIMING first live weight ${DateTime.now().difference(linkedAt).inMilliseconds} ms after linking');

    await placeFood(0);
    expect(await controller.tareScale(), isTrue, reason: 'Zero over the internet');
    await pumpUntil(() => near(0), what: '0 g');

    await tester.tap(find.byKey(const ValueKey('addMealButton')));
    await hold(1);
    expect(controller.autoAddOn, isTrue);

    final placed = DateTime.now();
    await placeFood(200);
    await pumpUntil(() => near(200), what: '200 g live');
    // ignore: avoid_print
    print('TIMING 200 g shown ${DateTime.now().difference(placed).inMilliseconds} ms after placing it');
    await pumpUntil(() => controller.scalePlate?.steps.length == 1, seconds: 25, what: 'first food recorded');
    await placeFood(232);
    await pumpUntil(() => controller.scalePlate?.steps.length == 2, seconds: 25, what: 'second food recorded');
    final steps = controller.scalePlate!.steps;
    expect(steps[0].grams, closeTo(200, 3));
    expect(steps[1].grams, closeTo(32, 3));
    await pumpUntil(() => steps.every((s) => controller.platePhoto(s) != null), what: 'plate photos');
    await shot('cloud_add_meal');

    await controller.plateAction('cancel');
    expect(controller.scalePlate?.isOpen ?? false, isFalse);

    final event = await controller.apiService.captureFromScale();
    final photo = base64Decode(event['image_base64'] as String);
    expect(photo.sublist(0, 2), [0xff, 0xd8], reason: 'a JPEG photo came back');
    // ignore: avoid_print
    print('capture ${event['event_id']}: ${photo.length ~/ 1024} KB photo');

    await controller.unlinkScale();
    expect(controller.linkedScale, isNull);
  });
}
