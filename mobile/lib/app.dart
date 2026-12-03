import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_controller.dart';
import 'theme.dart';
import 'ui/screens.dart';

/// The app's navigator and messenger, for things that arrive from outside a screen (a miqdar:// link).
final miqdarNavigatorKey = GlobalKey<NavigatorState>();
final miqdarMessengerKey = GlobalKey<ScaffoldMessengerState>();

class MiqdarScope extends InheritedNotifier<MiqdarController> {
  const MiqdarScope({
    super.key,
    required MiqdarController controller,
    required super.child,
  }) : super(notifier: controller);

  static MiqdarController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MiqdarScope>();
    if (scope == null) throw StateError('MiqdarScope is missing');
    return scope.notifier!;
  }
}

class MiqdarApp extends StatelessWidget {
  const MiqdarApp({super.key, required this.controller});
  final MiqdarController controller;

  @override
  Widget build(BuildContext context) => MiqdarScope(
        controller: controller,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final isAr = controller.isAr;
            final isDark = controller.isDark;
            return MaterialApp(
              navigatorKey: miqdarNavigatorKey,
              scaffoldMessengerKey: miqdarMessengerKey,
              title: isAr ? 'مقدار • Miqdar' : 'Miqdar • مقدار',
              debugShowCheckedModeBanner: false,
              locale: controller.locale,
              // Without these Flutter resolves every locale to English.
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              themeMode: controller.themeMode,
              theme: miqdarTheme(isDark: false),
              darkTheme: miqdarTheme(isDark: true),
              builder: (context, child) {
                // Status bar icons follow the app's theme, not the phone's. Screens that need
                // otherwise, like the always-black splash, set their own region inside this one.
                final directionalChild = AnnotatedRegion<SystemUiOverlayStyle>(
                  value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
                  child: Directionality(
                    textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
                    child: child ?? const SizedBox.shrink(),
                  ),
                );
                if (!controller.forceMobileFrameOnDesktop) {
                  return directionalChild;
                }
                return ColoredBox(
                  color: isDark ? const Color(0xFF050A08) : const Color(0xFFE2EAE5),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(32),
                          child: Material(
                            elevation: 14,
                            child: directionalChild,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
              home: const SplashScreen(),
            );
          },
        ),
      );
}
