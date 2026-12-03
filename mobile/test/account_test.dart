import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:miqdar_mobile/app_controller.dart';
import 'package:miqdar_mobile/data/local_database.dart';
import 'package:miqdar_mobile/services/account_service.dart';
import 'package:miqdar_mobile/services/alert_service.dart';
import 'package:miqdar_mobile/services/api_service.dart';
import 'package:miqdar_mobile/services/gemini_service.dart';
import 'package:miqdar_mobile/theme.dart';
import 'package:miqdar_mobile/ui/widgets/account_sheet.dart';

/// Sign in with Apple, out and Delete Account, with Apple and Supabase replaced by a fake.
class FakeAccounts implements AccountService {
  CloudAccount? signedIn;
  CloudAccount? next = const CloudAccount(userId: 'u1', provider: 'apple', email: 'n@privaterelay.appleid.com', name: 'Noura');
  AccountException? failWith;
  int deletes = 0;

  @override
  bool get available => true;

  @override
  CloudAccount? get current => signedIn;

  @override
  Future<CloudAccount?> signInWithApple() async {
    if (failWith != null) throw failWith!;
    return signedIn = next;
  }

  @override
  Future<void> signOut() async => signedIn = null;

  @override
  Future<void> deleteAccount() async {
    if (failWith != null) throw failWith!;
    deletes++;
    signedIn = null;
  }
}

MiqdarController _controller(FakeAccounts accounts) {
  final client = MockClient((_) async => http.Response('{}', 404));
  return MiqdarController(
    localDatabase: LocalDatabase(),
    apiService: ApiService(
      baseUrl: 'http://scale.test',
      client: client,
      gemini: GeminiNutritionService(apiKey: 'k', models: const ['m'], client: client),
    ),
    alertService: AlertService(),
    accounts: accounts,
  );
}

Future<void> _pumpSheet(
  WidgetTester tester, {
  required Future<bool> Function() onApple,
  bool appleAvailable = true,
  VoidCallback? onSignedIn,
  VoidCallback? onWithout,
  Locale locale = const Locale('en'),
}) async {
  await tester.pumpWidget(MaterialApp(
    theme: miqdarTheme(isDark: true),
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(
      body: AccountSheet(
        signUp: true,
        appleAvailable: appleAvailable,
        onApple: onApple,
        onSignedIn: onSignedIn ?? () {},
        onContinueWithoutAccount: onWithout ?? () {},
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  group('controller', () {
    test('Sign in with Apple starts the app with the name Apple gave', () async {
      final accounts = FakeAccounts();
      final controller = _controller(accounts);
      final result = await controller.signInWithApple();
      expect(result?.userId, 'u1');
      expect(controller.cloudAccount?.email, 'n@privaterelay.appleid.com');
      expect(controller.account.displayName, 'Noura');
      expect(controller.onboarded, isTrue);
    });

    test('cancelling Apple\'s sheet changes nothing', () async {
      final accounts = FakeAccounts()..next = null;
      final controller = _controller(accounts);
      expect(await controller.signInWithApple(), isNull);
      expect(controller.cloudAccount, isNull);
      expect(controller.onboarded, isFalse);
    });

    test('sign out and delete account clear the account and keep the diary state', () async {
      final accounts = FakeAccounts();
      final controller = _controller(accounts);
      await controller.signInWithApple();
      await controller.signOutOfAccount();
      expect(controller.cloudAccount, isNull);
      expect(controller.onboarded, isTrue);

      await controller.signInWithApple();
      await controller.deleteCloudAccount();
      expect(accounts.deletes, 1);
      expect(controller.cloudAccount, isNull);
    });

    test('a failed delete keeps the person signed in', () async {
      final accounts = FakeAccounts();
      final controller = _controller(accounts);
      await controller.signInWithApple();
      accounts.failWith = const AccountException('network');
      await expectLater(controller.deleteCloudAccount(), throwsA(isA<AccountException>()));
      expect(controller.cloudAccount, isNotNull);
    });
  });

  group('sheet', () {
    testWidgets('Apple signs in and moves on', (tester) async {
      var moved = false;
      await _pumpSheet(tester, onApple: () async => true, onSignedIn: () => moved = true);
      expect(find.text('Create your account'), findsOneWidget);
      await tester.tap(find.text('Continue with Apple'));
      await tester.pumpAndSettle();
      expect(moved, isTrue);
    });

    testWidgets('a cancelled Apple sheet stays, with no error', (tester) async {
      var moved = false;
      await _pumpSheet(tester, onApple: () async => false, onSignedIn: () => moved = true);
      await tester.tap(find.text('Continue with Apple'));
      await tester.pumpAndSettle();
      expect(moved, isFalse);
      expect(find.textContaining('did not finish'), findsNothing);
    });

    testWidgets('a failure says so in plain words', (tester) async {
      await _pumpSheet(tester, onApple: () async => throw const AccountException('network'));
      await tester.tap(find.text('Continue with Apple'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Check the internet connection'), findsOneWidget);
    });

    testWidgets('a build without accounts says Apple is not available', (tester) async {
      var called = false;
      await _pumpSheet(tester, appleAvailable: false, onApple: () async => called = true);
      await tester.tap(find.text('Continue with Apple'));
      await tester.pumpAndSettle();
      expect(called, isFalse);
      expect(find.textContaining('not available in this build'), findsOneWidget);
    });

    testWidgets('Google says it is coming and offers the ways that work', (tester) async {
      var without = false;
      await _pumpSheet(tester, onApple: () async => true, onWithout: () => without = true);
      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();
      expect(find.text('Google sign-in is coming'), findsOneWidget);
      expect(find.text('TestFlight beta'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Continue with Apple'), findsOneWidget);
      await tester.tap(find.text('Continue without an account'));
      expect(without, isTrue);
    });

    testWidgets('Arabic', (tester) async {
      await _pumpSheet(tester, onApple: () async => true, locale: const Locale('ar'));
      expect(find.text('المتابعة باستخدام Apple'), findsOneWidget);
      expect(find.text('المتابعة باستخدام Google'), findsOneWidget);
    });
  });
}
