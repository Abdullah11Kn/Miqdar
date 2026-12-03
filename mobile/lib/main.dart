import 'package:flutter/material.dart';

import 'data/local_database.dart';
import 'services/account_service.dart';
import 'showcase/showcase_host.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AccountService.shared = await SupabaseAccountService.start();
  final launcher = ShowcaseLauncher(LocalDatabase());
  final controller = await launcher.openAtLaunch();
  runApp(MiqdarRoot(launcher: launcher, initial: controller));
}
