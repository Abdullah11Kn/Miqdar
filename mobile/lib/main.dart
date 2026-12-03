import 'package:flutter/material.dart';

import 'data/local_database.dart';
import 'services/account_service.dart';
import 'services/cloud_scale.dart';
import 'showcase/showcase_host.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AccountService.shared = await SupabaseAccountService.start();
  if (AccountService.shared is SupabaseAccountService) ScaleCloud.shared = SupabaseScaleCloud.start();
  final launcher = ShowcaseLauncher(LocalDatabase());
  final controller = await launcher.openAtLaunch();
  runApp(MiqdarRoot(launcher: launcher, initial: controller));
}
