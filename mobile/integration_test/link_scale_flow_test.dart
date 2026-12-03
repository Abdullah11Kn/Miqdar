// End-to-end: linking from the app's own screens (ticket #49). The scale bar's Tap to connect >
// Link a Scale > Type the Code, with the code the scale's touchscreen shows, then the scale works only over the
// internet. Needs no Gemini request. Run on a throwaway simulator only (it has no camera, so this
// types the code; scanning is the same call):
//
//   ../start_scale_app.sh --headless --mock          (the scale and its cloud bridge; mac-sim in .env)
//   code=$(curl -s http://127.0.0.1:8080/scale/cloud/state | python3 -c "import sys,json; print(json.load(sys.stdin)['cloud']['code'])")
//   flutter test integration_test/link_scale_flow_test.dart -d <throwaway simulator id> \
//     --dart-define-from-file=<file with SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY> \
//     --dart-define=MIQDAR_TEST_SCALE_ID=mac-sim --dart-define=MIQDAR_TEST_PAIR_CODE=$code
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

  testWidgets('Tap to connect > Link a Scale > Type the Code links over the internet', (tester) async {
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

    Future<void> shot(String name) async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      // ignore: avoid_print
      print('SHOT $name');
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await controller.initialize();
    await controller.deleteAllData();
    await tester.pumpWidget(MiqdarApp(controller: controller));
    await pumpUntil(() => find.text('Get Started').evaluate().isNotEmpty, what: 'Welcome');
    await tester.tap(find.text('Get Started').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip').first);
    await pumpUntil(() => find.byType(MainShell).evaluate().length == 1, what: 'Home');

    // What a visitor does: tap the scale bar's "Scale not connected", which opens the Scale screen.
    await tester.tap(find.text('Tap to connect'));
    await pumpUntil(() => find.text('Link a Scale').evaluate().isNotEmpty, what: 'Scale screen with Link a Scale');
    await tester.ensureVisible(find.text('Link a Scale'));
    await tester.pump(const Duration(milliseconds: 600));
    await shot('devices_not_linked');

    await tester.tap(find.text('Link a Scale'));
    await pumpUntil(() => find.text('Type the Code Instead').evaluate().isNotEmpty, what: 'Link a Scale screen');
    await shot('link_screen');
    await tester.tap(find.text('Type the Code Instead'));
    // The simulator's camera view spins forever, so wait a moment rather than for stillness.
    await pumpUntil(() => find.byType(TextField).evaluate().length == 2, what: 'the code sheet');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(find.byType(TextField).at(0), scaleId);
    await tester.enterText(find.byType(TextField).at(1), '${code.substring(0, 5)} ${code.substring(5)}');
    await tester.pump();
    await shot('type_code');
    await tester.tap(find.widgetWithText(FilledButton, 'Link'));
    final linkedAt = DateTime.now();
    await pumpUntil(() => controller.linkedScale != null, what: 'linked');
    await pumpUntil(() => find.textContaining('Linked to').evaluate().isNotEmpty, what: 'the Linked to message');
    await pumpUntil(() => controller.scaleDevice.online, what: 'live weight over the internet');
    // ignore: avoid_print
    print('TIMING online ${DateTime.now().difference(linkedAt).inMilliseconds} ms after tapping Link');
    expect(find.text('Linked over the internet'), findsOneWidget);
    await shot('devices_linked');

    await tester.tap(find.text('Unlink'));
    await pumpUntil(() => controller.linkedScale == null, what: 'unlinked');
  });
}
