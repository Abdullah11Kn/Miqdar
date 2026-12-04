import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:miqdar_mobile/app.dart';
import 'package:miqdar_mobile/app_controller.dart';
import 'package:miqdar_mobile/data/local_database.dart';
import 'package:miqdar_mobile/models/body_profile.dart';
import 'package:miqdar_mobile/services/account_service.dart';
import 'package:miqdar_mobile/services/alert_service.dart';
import 'package:miqdar_mobile/services/api_service.dart';
import 'package:miqdar_mobile/services/gemini_service.dart';
import 'package:miqdar_mobile/services/health_sync.dart';
import 'package:miqdar_mobile/theme.dart';
import 'package:miqdar_mobile/ui/getting_started/pickers.dart';
import 'package:miqdar_mobile/ui/screens.dart';

import 'health_sync_test.dart' show FakeHealth;

Future<MiqdarController> _controller(WidgetTester tester, {HealthSync? health}) async {
  final client = MockClient((_) async => http.Response('{}', 500));
  final database = LocalDatabase();
  await tester.runAsync(database.initialize);
  return MiqdarController(
    localDatabase: database,
    apiService: ApiService(
      baseUrl: 'http://not-used.test',
      client: client,
      gemini: GeminiNutritionService(apiKey: 'k', models: const ['m'], client: client),
    ),
    alertService: AlertService(),
    accounts: const NoAccountService(),
    healthSync: health,
  )..signIn(email: '');
}

/// Opens Getting Started the way Home's card does, so leaving it returns here.
Future<void> _open(WidgetTester tester, MiqdarController controller) async {
  tester.view.physicalSize = const Size(1179, 2556);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  GettingStartedFlow.kept = null;
  await tester.pumpWidget(MiqdarScope(
    controller: controller,
    child: MaterialApp(
      theme: miqdarTheme().copyWith(platform: TargetPlatform.iOS),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const GettingStartedFlow(firstRun: true, fromHome: true)),
          ),
          child: const Text('home'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('home'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('walking through with the starting values saves the profile and the calculated goal', (tester) async {
    final controller = await _controller(tester);
    await _open(tester, controller);

    await _tap(tester, 'Start');
    expect(find.text('What is your sex?'), findsOneWidget);
    await _tap(tester, 'Male'); // a choice moves on by itself
    expect(find.text('How old are you?'), findsOneWidget);
    await _tap(tester, 'Continue');
    expect(find.text('How tall are you?'), findsOneWidget);
    await _tap(tester, 'Continue');
    expect(find.text('How much do you weigh?'), findsOneWidget);
    await _tap(tester, 'Continue');
    await _tap(tester, 'Moderately active');
    await _tap(tester, 'Lose weight');
    expect(find.text('What weight are you aiming for?'), findsOneWidget);
    expect(find.text('5.0 kg to lose'), findsOneWidget);
    await _tap(tester, 'Continue');
    expect(find.text('How fast do you want to lose it?'), findsOneWidget);
    expect(find.text('Recommended: helps you keep your muscle'), findsOneWidget);
    await _tap(tester, 'Continue');
    await _tap(tester, 'No');
    expect(find.text('Your daily goal'), findsOneWidget);

    await _tap(tester, 'How we worked this out');
    expect(find.text('The Mifflin-St Jeor equation.'), findsOneWidget);
    await _tap(tester, 'Use These Goals');

    final profile = controller.bodyProfile!;
    expect(profile.sex, BodySex.male);
    expect(profile.ageOn(DateTime.now()), TypicalBody.ageYears);
    expect((profile.heightCm, profile.weightKg), (170.0, 80.0));
    expect((profile.goal, profile.targetWeightKg, profile.weeklyPaceKg), (WeightGoal.lose, 75.0, 0.6));
    expect(
        controller.goals.calories, suggestGoals(profile, LocalDatabase.defaultGoals, DateTime.now()).goals!.calories);
    expect(controller.goals.trackingOnly, isFalse);

    expect(find.text('Connect your Miqdar scale'), findsOneWidget);
    await _tap(tester, 'Later');
    expect(find.text('Remind me to log meals'), findsOneWidget);
    await _tap(tester, 'Not Now');
    expect(find.text('home'), findsOneWidget);
    expect(controller.offersGettingStarted, isFalse);
  });

  testWidgets('Skip goes straight to the app, and Home offers the goal later', (tester) async {
    final controller = await _controller(tester);
    await _open(tester, controller);
    await _tap(tester, 'Skip');
    expect(find.text('home'), findsOneWidget);
    expect(controller.bodyProfile, isNull);
    expect(controller.offersGettingStarted, isTrue);
  });

  testWidgets('a target on the wrong side cannot be chosen: the ruler ends at the current weight', (tester) async {
    final controller = await _controller(tester);
    await _open(tester, controller);
    GettingStartedFlow.kept!
      ..sex = BodySex.female
      ..pregnant = false
      ..heightCm = 160
      ..weightKg = 60
      ..activity = ActivityLevel.light
      ..goal = WeightGoal.lose;
    await _tap(tester, 'Start');
    // Jump to the goal page by choosing through it.
    for (final page in ['Female', 'No', 'Continue', 'Continue', 'Continue', 'Lightly active', 'Lose weight']) {
      await _tap(tester, page);
    }
    final ruler = tester.widget<MeasureRuler>(find.byType(MeasureRuler));
    expect(ruler.max, 60);
    // The lowest healthy weight for 160 cm, rounded up to the ruler's 0.1 kg.
    expect(ruler.min, 47.4);
    expect(ruler.marker, 60);
  });

  testWidgets('Apple Health fills in the values, and each page still waits for the user', (tester) async {
    final health = FakeHealth()
      ..basics =
          HealthBodyBasics(sex: BodySex.female, birthYear: DateTime.now().year - 34, heightCm: 162.4, weightKg: 63.27);
    final controller = await _controller(tester, health: health);
    await _open(tester, controller);

    await _tap(tester, 'Fill In from Apple Health');
    expect(controller.healthSyncOn, isTrue);
    expect(find.text('What is your sex?'), findsOneWidget);
    expect(find.text('From Apple Health. Check it is right.'), findsOneWidget);
    await _tap(tester, 'Continue');
    // Female, so the next question is about pregnancy.
    expect(find.text('Are you pregnant or breastfeeding?'), findsOneWidget);
    await _tap(tester, 'No');
    await _tap(tester, 'Continue');
    await _tap(tester, 'Continue');
    expect(find.text('How much do you weigh?'), findsOneWidget);
    expect(find.text('From Apple Health. Check it is right.'), findsOneWidget);

    final d = GettingStartedFlow.kept!;
    expect((d.age, d.heightCm, d.weightKg), (34, 162.0, 63.3));
  });

  testWidgets('when Apple Health is refused, the questions carry on as normal', (tester) async {
    final controller = await _controller(tester, health: FakeHealth()..allow = false);
    await _open(tester, controller);
    await _tap(tester, 'Fill In from Apple Health');
    expect(find.textContaining('Apple Health did not share anything'), findsOneWidget);
    await _tap(tester, 'Start');
    expect(find.text('What is your sex?'), findsOneWidget);
    expect(find.text('From Apple Health. Check it is right.'), findsNothing);
  });

  testWidgets('from Welcome, saving the goal still leads on to the scale and reminder pages', (tester) async {
    final controller = await _controller(tester);
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // Answers so far, as if the user had reached the diabetes question.
    GettingStartedFlow.kept = GettingStartedDraft()
      ..sex = BodySex.male
      ..heightCm = 175
      ..weightKg = 78
      ..activity = ActivityLevel.moderate
      ..goal = WeightGoal.maintain
      ..at = GettingStartedStep.diabetes;
    // Like the real app: the whole app rebuilds whenever the controller changes.
    await tester.pumpWidget(MiqdarScope(
      controller: controller,
      child: ListenableBuilder(
        listenable: controller,
        builder: (_, __) => MaterialApp(theme: miqdarTheme(isDark: controller.isDark), home: const WelcomeScreen()),
      ),
    ));
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.text('Get Started').last);
    await tester.pumpAndSettle();
    await _tap(tester, 'No');
    await _tap(tester, 'Use These Goals');
    expect(controller.bodyProfile, isNotNull);
    expect(find.text('Connect your Miqdar scale'), findsOneWidget);
  });
}
