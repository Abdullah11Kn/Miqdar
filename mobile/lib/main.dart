import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'data/local_database.dart';
import 'l10n/strings.dart';
import 'services/account_service.dart';
import 'services/cloud_scale.dart';
import 'services/gemini_relay.dart';
import 'showcase/showcase_host.dart';
import 'ui/link_scale_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AccountService.shared = await SupabaseAccountService.start();
  if (AccountService.shared is SupabaseAccountService) {
    ScaleCloud.shared = SupabaseScaleCloud.start();
    // Gemini through Miqdar's server, which holds the key: the app carries none.
    GeminiRelay.shared = SupabaseGeminiRelay.start();
  }
  final launcher = ShowcaseLauncher(LocalDatabase());
  final controller = await launcher.openAtLaunch();
  runApp(MiqdarRoot(launcher: launcher, initial: controller));
  if (ScaleCloud.shared.available) _openScaleLinks();
}

/// The QR on the scale holds a miqdar://link address, so the iPhone Camera app can open Miqdar
/// with it: this opens Link a Scale with that code, which links at once.
void _openScaleLinks() {
  final launchedAt = DateTime.now();
  String? lastLink;
  var lastAt = DateTime(2000);

  Future<void> open(Uri uri) async {
    final code = ScaleLinkCode.parse(uri.toString());
    if (code == null) return;
    // The launch link can arrive twice (as the first link and on the stream).
    if (uri.toString() == lastLink && DateTime.now().difference(lastAt) < const Duration(seconds: 10)) return;
    lastLink = uri.toString();
    lastAt = DateTime.now();
    // At launch the splash plays first and then replaces itself; open after it.
    final wait = const Duration(seconds: 4) - DateTime.now().difference(launchedAt);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    final navigator = miqdarNavigatorKey.currentState;
    if (navigator == null || !navigator.mounted) return;
    final s = S.of(navigator.context);
    final name = await navigator.push<String>(MaterialPageRoute(builder: (_) => LinkScaleScreen(initial: code)));
    final messenger = miqdarMessengerKey.currentState;
    if (name != null && messenger != null) {
      messenger.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(s.tr('Linked to $name', 'تم الربط مع $name')),
      ));
    }
  }

  final links = AppLinks();
  links.uriLinkStream.listen(open, onError: (Object _) {});
  links.getInitialLink().then((uri) {
    if (uri != null) open(uri);
  }).catchError((Object _) {});
}
