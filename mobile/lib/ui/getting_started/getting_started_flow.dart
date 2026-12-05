import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../app.dart';
import '../../app_controller.dart';
import '../../l10n/strings.dart';
import '../../models/body_profile.dart';
import '../../models/diabetes.dart';
import '../../models/nutrition.dart';
import '../../services/reminder_service.dart';
import '../../theme.dart';
import '../diabetes_widgets.dart';
import '../link_scale_screen.dart';
import '../screens.dart';
import '../widgets/charts_and_gauges.dart';
import '../widgets/rolling_number.dart';
import 'pickers.dart';

/// The pages of Getting Started, in order. Some only appear when an earlier answer needs them.
enum GettingStartedStep {
  intro,
  sex,
  pregnancy,
  age,
  height,
  weight,
  activity,
  goal,
  target,
  pace,
  diabetes,
  diabetesDetails,
  result,
  carbs,
  scale,
  reminders,
}

/// The answers so far. Kept for the session, so "Set your daily goal" on Home carries on where
/// Skip left off.
class GettingStartedDraft {
  BodySex? sex;
  bool? pregnant;
  int age = TypicalBody.ageYears;
  double? heightCm;
  double? weightKg;
  ActivityLevel? activity;
  WeightGoal? goal;
  double? targetKg;
  double? paceKg;
  GettingStartedStep at = GettingStartedStep.intro;

  /// Values Apple Health filled in; their pages say so until the user moves on.
  final fromHealth = <GettingStartedStep>{};

  bool get changingWeight => goal == WeightGoal.lose || goal == WeightGoal.gain;

  BodyProfile? profile(DateTime now) {
    final s = sex, h = heightCm, w = weightKg, a = activity, g = goal;
    if (s == null || h == null || w == null || a == null || g == null) return null;
    return BodyProfile(
      sex: s,
      birthYear: now.year - age,
      heightCm: h,
      weightKg: w,
      activity: a,
      goal: g,
      targetWeightKg: changingWeight ? targetKg : null,
      weeklyPaceKg: changingWeight ? paceKg : null,
      pregnantOrBreastfeeding: s == BodySex.female && pregnant == true,
    );
  }

  /// The lowest target the app offers: below it the weight would be under the healthy range
  /// for this height. Rounded up to the ruler's 0.1 kg.
  double lowestTarget() {
    final m = (heightCm ?? 170) / 100;
    return math.max(20, (BodyProfile.underweightBmi * m * m * 10).ceil() / 10);
  }
}

/// The widest Getting Started gets, so on an iPad it reads like a phone page in the middle.
const double _maxWidth = 560;

/// Getting Started: one question a page, ending in the daily goal, the scale and reminders.
/// Shown the first time the app needs a body profile; Profile keeps the one-page form for edits.
class GettingStartedFlow extends StatefulWidget {
  const GettingStartedFlow({super.key, this.firstRun = false, this.fromHome = false});

  /// A brand new user has no goals of their own to keep.
  final bool firstRun;

  /// Opened from Home's "Set your daily goal": it closes back to Home.
  final bool fromHome;

  /// The answers of this session, so coming back from Home does not start again.
  @visibleForTesting
  static GettingStartedDraft? kept;

  @override
  State<GettingStartedFlow> createState() => _GettingStartedFlowState();
}

class _GettingStartedFlowState extends State<GettingStartedFlow> {
  late final GettingStartedDraft d = GettingStartedFlow.kept ??= GettingStartedDraft();
  bool _forward = true;
  bool _busy = false;
  bool _saved = false;
  String? _healthNote;
  Timer? _advance;

  BodyProfile? _profile;
  GoalSuggestion? _suggestion;

  GettingStartedStep get _step => d.at;

  @override
  void dispose() {
    _advance?.cancel();
    super.dispose();
  }

  List<GettingStartedStep> _steps(MiqdarController controller) => [
        GettingStartedStep.intro,
        GettingStartedStep.sex,
        if (d.sex == BodySex.female) GettingStartedStep.pregnancy,
        GettingStartedStep.age,
        GettingStartedStep.height,
        GettingStartedStep.weight,
        GettingStartedStep.activity,
        GettingStartedStep.goal,
        if (d.changingWeight) ...[GettingStartedStep.target, GettingStartedStep.pace],
        GettingStartedStep.diabetes,
        if (controller.diabetes.hasDiabetes) GettingStartedStep.diabetesDetails,
        GettingStartedStep.result,
        if (controller.diabetes.hasDiabetes) GettingStartedStep.carbs,
        GettingStartedStep.scale,
        GettingStartedStep.reminders,
      ];

  void _go(int by) {
    final controller = MiqdarScope.of(context);
    final steps = _steps(controller);
    final i = steps.indexOf(_step);
    final next = i + by;
    if (next < 0) return;
    if (next >= steps.length) {
      _leave();
      return;
    }
    _advance?.cancel();
    setState(() {
      _forward = by > 0;
      _healthNote = null;
      d.at = steps[next];
      _prepare(d.at, controller);
    });
  }

  /// Starting values for a page the first time it opens: typical ones, close to most answers.
  void _prepare(GettingStartedStep step, MiqdarController controller) {
    switch (step) {
      case GettingStartedStep.height:
        d.heightCm ??= TypicalBody.heightCm(d.sex);
      case GettingStartedStep.weight:
        d.weightKg ??= TypicalBody.weightKg(d.sex);
      case GettingStartedStep.target:
        final w = d.weightKg!;
        final lowest = d.lowestTarget();
        if (d.targetKg == null ||
            (d.goal == WeightGoal.lose && (d.targetKg! >= w || d.targetKg! < lowest)) ||
            (d.goal == WeightGoal.gain && d.targetKg! <= w)) {
          d.targetKg = d.goal == WeightGoal.lose ? _tenth(math.max(lowest, w - 5)) : _tenth(math.min(300, w + 3));
        }
      case GettingStartedStep.pace:
        final guide = PaceGuide.forWeight(d.weightKg!, d.goal!)!;
        if (d.paceKg == null || d.paceKg! < guide.min || d.paceKg! > guide.max) d.paceKg = guide.start;
      case GettingStartedStep.result:
        final now = DateTime.now();
        _profile = d.profile(now);
        _suggestion = _profile == null ? null : suggestGoals(_profile!, controller.goals, now);
      default:
        break;
    }
  }

  double _tenth(double v) => (v * 10).round() / 10;

  /// A choice moves on by itself, after a moment to see it was taken.
  void _choose(VoidCallback set) {
    setState(set);
    _advance?.cancel();
    _advance = Timer(const Duration(milliseconds: 280), () {
      if (mounted) _go(1);
    });
  }

  void _leave() {
    GettingStartedFlow.kept = null;
    if (widget.fromHome) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: MiqdarMotion.page,
      pageBuilder: (_, __, ___) => const MainShell(),
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: CurvedAnimation(parent: animation, curve: MiqdarMotion.settle), child: child),
    ));
  }

  /// Skip: straight to the app. Before the goal is saved, Home offers to finish later.
  void _skip() {
    final controller = MiqdarScope.of(context);
    if (!_saved) {
      controller.skipBodyProfile();
      if (widget.fromHome) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const MainShell()));
      }
      return;
    }
    _leave();
  }

  /// [goals] null keeps the goals the user already has.
  Future<void> _save(MiqdarController controller, NutritionGoals? goals) async {
    setState(() => _busy = true);
    await controller.saveBodyProfile(_profile!);
    if (goals != null) {
      await controller.updateGoals(goals);
      await controller.rememberGoalWeight(_profile!.weightKg);
    }
    _saved = true;
    if (!mounted) return;
    setState(() => _busy = false);
    _go(1);
  }

  Future<void> _fillFromHealth(MiqdarController controller, S s) async {
    setState(() {
      _busy = true;
      _healthNote = null;
    });
    final basics = await controller.fillFromHealth();
    if (!mounted) return;
    setState(() => _busy = false);
    if (basics == null || basics.isEmpty) {
      setState(() => _healthNote = basics == null
          ? s.tr('Apple Health did not share anything. Answer the questions instead; it takes about a minute.',
              'لم تشارك صحة Apple أي بيانات. أجب عن الأسئلة بدلاً من ذلك، تستغرق دقيقة تقريباً.')
          : s.tr('Apple Health has none of these yet. Answer the questions instead; it takes about a minute.',
              'لا تحتوي صحة Apple على هذه البيانات بعد. أجب عن الأسئلة بدلاً من ذلك، تستغرق دقيقة تقريباً.'));
      return;
    }
    final now = DateTime.now();
    if (basics.sex != null) {
      d.sex = basics.sex;
      d.fromHealth.add(GettingStartedStep.sex);
    }
    if (basics.birthYear != null) {
      d.age = (now.year - basics.birthYear!).clamp(BodyProfile.minAge, BodyProfile.maxAge);
      d.fromHealth.add(GettingStartedStep.age);
    }
    if (basics.heightCm != null) {
      d.heightCm = basics.heightCm!.roundToDouble();
      d.fromHealth.add(GettingStartedStep.height);
    }
    if (basics.weightKg != null) {
      d.weightKg = _tenth(basics.weightKg!);
      d.fromHealth.add(GettingStartedStep.weight);
    }
    _go(1);
  }

  @override
  Widget build(BuildContext context) {
    final controller = MiqdarScope.of(context);
    final s = S.of(context);
    final c = context.mq;
    final steps = _steps(controller);
    final index = math.max(0, steps.indexOf(_step));
    final reduced = MiqdarMotion.reduced(context);
    final rtl = Directionality.of(context) == ui.TextDirection.rtl;
    final canSkip = _step != GettingStartedStep.result;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && index > 0) _go(-1);
      },
      child: Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          child: GestureDetector(
            // A swipe towards the reading start goes back a page.
            onHorizontalDragEnd: (details) {
              final v = details.primaryVelocity ?? 0;
              if (index > 0 && (rtl ? v < -400 : v > 400)) _go(-1);
            },
            // On an iPad the questions keep a phone's reading width, centred, instead of
            // stretching buttons and rulers across the whole screen. Phones are narrower than this.
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxWidth),
                child: Column(children: [
                  _TopBar(
                    progress: steps.length <= 1 ? 0 : index / (steps.length - 1),
                    onBack: index > 0 ? () => _go(-1) : null,
                    onSkip: canSkip ? _skip : null,
                    skipLabel: s.tr('Skip', 'تخطي'),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: reduced ? const Duration(milliseconds: 150) : MiqdarMotion.page,
                      switchInCurve: MiqdarMotion.travel,
                      switchOutCurve: MiqdarMotion.travel.flipped,
                      layoutBuilder: (current, previous) => Stack(
                        fit: StackFit.expand,
                        children: [...previous, if (current != null) current],
                      ),
                      transitionBuilder: (child, animation) {
                        if (reduced) return FadeTransition(opacity: animation, child: child);
                        final incoming = child.key == ValueKey(_step);
                        final towardsEnd = (_forward ? 1.0 : -1.0) * (rtl ? -1.0 : 1.0);
                        final from = Offset((incoming ? 0.18 : -0.18) * towardsEnd, 0);
                        // Material's shared axis: the old page is gone in the first third and the new
                        // one fades in after it, both sliding the same way, so two pages never overlap.
                        return FadeTransition(
                          opacity: CurvedAnimation(
                            parent: animation,
                            curve: incoming ? const Interval(0.3, 1) : const Interval(0.7, 1),
                          ),
                          child: SlideTransition(
                            position: Tween(begin: from, end: Offset.zero).animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: KeyedSubtree(key: ValueKey(_step), child: _page(controller, s)),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _page(MiqdarController controller, S s) {
    final fromHealth = d.fromHealth.contains(_step);
    switch (_step) {
      case GettingStartedStep.intro:
        return _intro(controller, s);
      case GettingStartedStep.sex:
        return _Page(
          title: s.tr('What is your sex?', 'ما جنسك؟'),
          note: s.tr('Bodies use energy differently, so the calculation needs it.',
              'تختلف حاجة الجسم للطاقة، لذا يحتاجه الحساب.'),
          fromHealth: fromHealth,
          action: _continue(s, enabled: d.sex != null),
          child: _cards<BodySex>(
            values: BodySex.values,
            selected: d.sex,
            title: (v) => v == BodySex.male ? s.tr('Male', 'ذكر') : s.tr('Female', 'أنثى'),
            icon: (v) => v == BodySex.male ? MiqdarIcons.male : MiqdarIcons.female,
            onTap: (v) => _choose(() {
              if (d.sex != v) {
                // A typical starting value for the other sex fits better, unless it came from Health.
                if (!d.fromHealth.contains(GettingStartedStep.height)) d.heightCm = null;
                if (!d.fromHealth.contains(GettingStartedStep.weight)) d.weightKg = null;
              }
              d.sex = v;
              if (v == BodySex.male) d.pregnant = null;
            }),
          ),
        );
      case GettingStartedStep.pregnancy:
        return _Page(
          title: s.tr('Are you pregnant or breastfeeding?', 'هل أنتِ حامل أو مرضع؟'),
          note: s.tr(
            'The calculation does not fit pregnancy or breastfeeding. If you are, the app will not suggest a calorie goal.',
            'لا يناسب الحساب الحمل أو الرضاعة. إن كنتِ كذلك فلن يقترح التطبيق هدفاً للسعرات.',
          ),
          action: _continue(s, enabled: d.pregnant != null),
          child: _cards<bool>(
            values: const [false, true],
            selected: d.pregnant,
            title: (v) => v ? s.tr('Yes', 'نعم') : s.tr('No', 'لا'),
            onTap: (v) => _choose(() => d.pregnant = v),
          ),
        );
      case GettingStartedStep.age:
        return _Page(
          title: s.tr('How old are you?', 'كم عمرك؟'),
          fromHealth: fromHealth,
          action: _continue(s),
          child: Center(
            child: SizedBox(
              height: 320,
              child: Row(children: [
                const Spacer(),
                SizedBox(
                  width: 180,
                  child: NumberWheel(
                    min: BodyProfile.minAge,
                    max: BodyProfile.maxAge,
                    value: d.age,
                    semanticLabel: s.tr('Age', 'العمر'),
                    format: (v) => s.tr('$v years', '$v سنة'),
                    onChanged: (v) => setState(() {
                      d.age = v;
                      d.fromHealth.remove(GettingStartedStep.age);
                    }),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4),
                    child: Text(s.tr('years', 'سنة'), style: MiqdarType.titleCard.copyWith(color: context.mq.inkMuted)),
                  ),
                ),
              ]),
            ),
          ),
        );
      case GettingStartedStep.height:
        final h = d.heightCm ?? TypicalBody.heightCm(d.sex);
        return _Page(
          title: s.tr('How tall are you?', 'كم طولك؟'),
          fromHealth: fromHealth,
          action: _continue(s),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Center(child: _BigValue(value: h.toStringAsFixed(0), unit: s.tr('cm', 'سم'))),
            ),
            SizedBox(
              width: 150,
              child: MeasureRuler(
                axis: Axis.vertical,
                min: 100,
                max: 250,
                step: 1,
                spacing: 12,
                majorEvery: 5,
                labelEvery: 10,
                value: h,
                semanticLabel: s.tr('Height', 'الطول'),
                format: (v) => s.tr('${v.toStringAsFixed(0)} cm', '${v.toStringAsFixed(0)} سم'),
                onChanged: (v) => setState(() {
                  d.heightCm = v;
                  d.fromHealth.remove(GettingStartedStep.height);
                }),
              ),
            ),
          ]),
        );
      case GettingStartedStep.weight:
        final w = d.weightKg ?? TypicalBody.weightKg(d.sex);
        return _Page(
          title: s.tr('How much do you weigh?', 'كم وزنك؟'),
          fromHealth: fromHealth,
          action: _continue(s),
          child: _rulerLayout(
            big: _BigValue(value: w.toStringAsFixed(1), unit: s.tr('kg', 'كغ')),
            ruler: _weightRuler(
              s,
              value: w,
              min: 20,
              max: 300,
              label: s.tr('Weight', 'الوزن'),
              onChanged: (v) => setState(() {
                d.weightKg = v;
                d.fromHealth.remove(GettingStartedStep.weight);
              }),
            ),
          ),
        );
      case GettingStartedStep.activity:
        return _Page(
          title: s.tr('How active are you?', 'ما مستوى نشاطك؟'),
          note: s.tr('Think of a usual week.', 'فكّر في أسبوع معتاد.'),
          action: _continue(s, enabled: d.activity != null),
          child: _cards<ActivityLevel>(
            values: ActivityLevel.values,
            selected: d.activity,
            title: (v) => switch (v) {
              ActivityLevel.sedentary => s.tr('Mostly sitting', 'جلوس معظم الوقت'),
              ActivityLevel.light => s.tr('Lightly active', 'نشاط خفيف'),
              ActivityLevel.moderate => s.tr('Moderately active', 'نشاط متوسط'),
              ActivityLevel.active => s.tr('Active', 'نشيط'),
              ActivityLevel.veryActive => s.tr('Very active', 'نشيط جداً'),
            },
            subtitle: (v) => switch (v) {
              ActivityLevel.sedentary => s.tr('Desk job, little exercise', 'عمل مكتبي ورياضة قليلة'),
              ActivityLevel.light => s.tr('Exercise 1 to 3 days a week', 'رياضة من 1 إلى 3 أيام أسبوعياً'),
              ActivityLevel.moderate => s.tr('Exercise 3 to 5 days a week', 'رياضة من 3 إلى 5 أيام أسبوعياً'),
              ActivityLevel.active => s.tr('Exercise 6 to 7 days a week', 'رياضة من 6 إلى 7 أيام أسبوعياً'),
              ActivityLevel.veryActive => s.tr('Hard training or a physical job', 'تدريب شاق أو عمل بدني'),
            },
            icon: (v) => switch (v) {
              ActivityLevel.sedentary => MiqdarIcons.chair,
              ActivityLevel.light => MiqdarIcons.directionsWalk,
              ActivityLevel.moderate => MiqdarIcons.directionsRun,
              ActivityLevel.active => MiqdarIcons.fitnessCenter,
              ActivityLevel.veryActive => MiqdarIcons.construction,
            },
            onTap: (v) => _choose(() => d.activity = v),
          ),
        );
      case GettingStartedStep.goal:
        return _Page(
          title: s.tr('What is your goal?', 'ما هدفك؟'),
          action: _continue(s, enabled: d.goal != null),
          child: _cards<WeightGoal>(
            values: const [WeightGoal.lose, WeightGoal.maintain, WeightGoal.gain],
            selected: d.goal,
            title: (v) => switch (v) {
              WeightGoal.lose => s.tr('Lose weight', 'خسارة الوزن'),
              WeightGoal.maintain => s.tr('Keep my weight', 'الحفاظ على وزني'),
              WeightGoal.gain => s.tr('Gain weight', 'زيادة الوزن'),
            },
            icon: (v) => switch (v) {
              WeightGoal.lose => MiqdarIcons.trendingDown,
              WeightGoal.maintain => MiqdarIcons.trendingFlat,
              WeightGoal.gain => MiqdarIcons.trendingUp,
            },
            onTap: (v) => _choose(() => d.goal = v),
          ),
        );
      case GettingStartedStep.target:
        return _target(s);
      case GettingStartedStep.pace:
        return _pace(s);
      case GettingStartedStep.diabetes:
        final diabetes = controller.diabetes;
        return _Page(
          title: s.tr('Do you have diabetes?', 'هل لديك سكري؟'),
          note: s.tr(
            'If you do, carbs come first on your meals, and warnings follow your carb limits.',
            'إن كان لديك، تظهر الكربوهيدرات أولاً في وجباتك، وتتبع التنبيهات حدود الكربوهيدرات.',
          ),
          action: _continue(s),
          child: _cards<bool>(
            values: const [false, true],
            selected: diabetes.hasDiabetes,
            title: (v) => v ? s.tr('Yes', 'نعم') : s.tr('No', 'لا'),
            onTap: (v) => _choose(() {
              // Saved in the background; the answer is in place at once.
              unawaited(controller.updateDiabetes(diabetes.copyWith(hasDiabetes: v)));
            }),
          ),
        );
      case GettingStartedStep.diabetesDetails:
        return _diabetesDetails(controller, s);
      case GettingStartedStep.result:
        return _result(controller, s);
      case GettingStartedStep.carbs:
        return _Page(
          title: s.tr('Your carbs per meal', 'كربوهيدرات وجباتك'),
          note: s.tr('You can change this any time in Food Preferences.', 'يمكنك تغيير هذا متى شئت من تفضيلات الطعام.'),
          action: _continue(s),
          child: ListView(padding: EdgeInsets.zero, children: [CarbPlanCard(controller: controller)]),
        );
      case GettingStartedStep.scale:
        return _scale(controller, s);
      case GettingStartedStep.reminders:
        return _reminders(controller, s);
    }
  }

  Widget _intro(MiqdarController controller, S s) {
    final c = context.mq;
    final health = controller.canFillFromHealth && Theme.of(context).platform == TargetPlatform.iOS;
    Widget part(IconData icon, String title, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
              child: Icon(icon, size: 22, color: c.ink),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: MiqdarType.titleCard.copyWith(color: c.ink)),
                Text(text, style: MiqdarType.body.copyWith(color: c.inkMuted, fontSize: 14)),
              ]),
            ),
          ]),
        );

    return _Page(
      title: s.tr("Let's work out your daily goal", 'لنحسب هدفك اليومي'),
      note: s.tr(
        'A few quick questions, about a minute. Your answers stay on this phone and are not sent to Gemini.',
        'بضعة أسئلة سريعة، نحو دقيقة. تبقى إجاباتك على هذا الهاتف ولا تُرسل إلى Gemini.',
      ),
      action: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_healthNote != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_healthNote!, style: MiqdarType.body.copyWith(color: c.accentInk)),
          ),
        if (health) ...[
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: _busy ? null : () => _fillFromHealth(controller, s),
            icon: _busy
                ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.ink))
                : Icon(MiqdarIcons.favorite, size: 20, color: c.danger),
            label: Text(s.tr('Fill In from Apple Health', 'التعبئة من صحة Apple')),
          ),
          const SizedBox(height: 10),
        ],
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: _busy ? null : () => _go(1),
          child: Text(s.tr('Start', 'ابدأ')),
        ),
      ]),
      child: ListView(padding: const EdgeInsets.only(top: 8), children: [
        part(MiqdarIcons.person, s.tr('About you', 'عنك'),
            s.tr('Sex, age, height and weight', 'الجنس والعمر والطول والوزن')),
        part(MiqdarIcons.directionsWalk, s.tr('Your week', 'أسبوعك'),
            s.tr('How active you usually are', 'مستوى نشاطك المعتاد')),
        part(MiqdarIcons.trackChanges, s.tr('Your goal', 'هدفك'),
            s.tr('Lose, keep or gain, and how fast', 'الخسارة أو الحفاظ أو الزيادة، وبأي سرعة')),
        part(
            MiqdarIcons.localFireDepartment,
            s.tr('Your daily goal', 'هدفك اليومي'),
            s.tr('Calories, protein, carbs and fat, and how they were worked out',
                'السعرات والبروتين والكربوهيدرات والدهون، وكيف حُسبت')),
      ]),
    );
  }

  Widget _target(S s) {
    final c = context.mq;
    final w = d.weightKg!;
    final losing = d.goal == WeightGoal.lose;
    final lowest = d.lowestTarget();
    // The ruler ends at the current weight, marked Now, so the way to go is plain.
    final min = losing ? lowest : w;
    final max = losing ? w : 300.0;
    if (losing && min >= max) {
      return _Page(
        title: s.tr('What weight are you aiming for?', 'ما الوزن الذي تسعى إليه؟'),
        action: FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: () => _go(-1),
          child: Text(s.tr('Choose Another Goal', 'اختر هدفاً آخر')),
        ),
        child: Text(
          s.tr(
            'Your weight is already at the lowest healthy weight for your height, so the app does not offer a lower target.',
            'وزنك عند أدنى وزن صحي لطولك، لذا لا يقترح التطبيق هدفاً أقل.',
          ),
          style: MiqdarType.reading.copyWith(color: c.ink),
        ),
      );
    }
    final target = (d.targetKg ?? w).clamp(min, max);
    final diff = (w - target).abs();
    final moved = diff >= 0.05;
    return _Page(
      title: s.tr('What weight are you aiming for?', 'ما الوزن الذي تسعى إليه؟'),
      action: _continue(s, enabled: moved),
      child: _rulerLayout(
        big: _BigValue(value: target.toStringAsFixed(1), unit: s.tr('kg', 'كغ')),
        under: Text(
          !moved
              ? s.tr('Move the ruler to your target', 'حرّك المسطرة إلى هدفك')
              : losing
                  ? s.tr('${diff.toStringAsFixed(1)} kg to lose', '${diff.toStringAsFixed(1)} كغ للخسارة')
                  : s.tr('${diff.toStringAsFixed(1)} kg to gain', '${diff.toStringAsFixed(1)} كغ للزيادة'),
          style: MiqdarType.bodyStrong.copyWith(color: c.inkMuted),
        ),
        ruler: _weightRuler(
          s,
          value: target,
          min: min,
          max: max,
          label: s.tr('Target weight', 'الوزن المستهدف'),
          marker: w,
          markerLabel: s.tr('Now', 'الآن'),
          onChanged: (v) => setState(() => d.targetKg = v),
        ),
        footer: losing && (target - lowest).abs() < 0.05
            ? Text(
                s.tr('This is the lowest healthy weight for your height.', 'هذا أدنى وزن صحي لطولك.'),
                textAlign: TextAlign.center,
                style: MiqdarType.body.copyWith(color: c.accentInk),
              )
            : null,
      ),
    );
  }

  Widget _pace(S s) {
    final c = context.mq;
    final guide = PaceGuide.forWeight(d.weightKg!, d.goal!)!;
    final pace = (d.paceKg ?? guide.start).clamp(guide.min, guide.max);
    final losing = d.goal == WeightGoal.lose;
    final recommended = guide.isRecommended(pace);
    final when = reachDate(weightKg: d.weightKg!, targetKg: d.targetKg!, paceKg: pace, now: DateTime.now());
    String kg(double v) => v.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');

    return _Page(
      title: losing
          ? s.tr('How fast do you want to lose it?', 'بأي سرعة تريد أن تخسره؟')
          : s.tr('How fast do you want to gain it?', 'بأي سرعة تريد أن تكسبه؟'),
      action: _continue(s),
      child: Column(children: [
        const Spacer(),
        _BigValue(value: kg(pace), unit: s.tr('kg a week', 'كغ في الأسبوع')),
        const SizedBox(height: 28),
        PaceSlider(
          min: guide.min,
          max: guide.max,
          step: PaceGuide.step,
          recommendedLow: guide.recommendedLow,
          recommendedHigh: guide.recommendedHigh,
          value: pace,
          semanticLabel: s.tr('Weekly pace', 'المعدل الأسبوعي'),
          format: (v) => s.tr('${kg(v)} kg a week', '${kg(v)} كغ في الأسبوع'),
          onChanged: (v) => setState(() => d.paceKg = v),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: Row(children: [
            Text(s.tr('Slower', 'أبطأ'), style: MiqdarType.caption.copyWith(color: c.inkMuted)),
            const Spacer(),
            Text(s.tr('Faster', 'أسرع'), style: MiqdarType.caption.copyWith(color: c.inkMuted)),
          ]),
        ),
        const SizedBox(height: 20),
        AnimatedSwitcher(
          duration: MiqdarMotion.quick,
          child: Row(
            key: ValueKey(recommended),
            mainAxisSize: MainAxisSize.min,
            children: [
              NutrientDot(color: recommended ? c.primary : c.border, size: 10),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  recommended
                      ? (losing
                          ? s.tr('Recommended: helps you keep your muscle', 'موصى به: يساعدك على الحفاظ على عضلاتك')
                          : s.tr('Recommended: less of it turns to fat', 'موصى به: يتحول القليل منه إلى دهون'))
                      : s.tr('Gentle: slower, and easy to keep up', 'هادئ: أبطأ وأسهل في الالتزام'),
                  style: MiqdarType.bodyStrong.copyWith(color: c.ink),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (when != null)
          Text(
            s.tr(
              'You would reach ${d.targetKg!.toStringAsFixed(1)} kg around ${s.date(when, 'MMMM y')}',
              'ستصل إلى ${d.targetKg!.toStringAsFixed(1)} كغ نحو ${s.date(when, 'MMMM y')}',
            ),
            textAlign: TextAlign.center,
            style: MiqdarType.body.copyWith(color: c.inkMuted),
          ),
        TextButton(onPressed: () => _whyPace(s, losing), child: Text(s.tr('Why This Range?', 'لماذا هذا المدى؟'))),
        const Spacer(),
      ]),
    );
  }

  void _whyPace(S s, bool losing) {
    final c = context.mq;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.tr('Why this range', 'لماذا هذا المدى'), style: MiqdarType.titleSection.copyWith(color: c.ink)),
            const SizedBox(height: 12),
            Text(
              losing
                  ? s.tr(
                      'Losing weight slowly, with enough protein, helps the body keep its muscle and lose mostly fat. '
                          'The green stretch is a common guide used in sports nutrition. Faster plans are not offered, '
                          'and your goal never goes below a safe minimum. Miqdar sets your protein at 1.6 g for each kg you weigh for the same reason.',
                      'خسارة الوزن ببطء، مع كفاية البروتين، تساعد الجسم على الحفاظ على عضلاته وخسارة الدهون في الغالب. '
                          'الجزء الأخضر دليل شائع في تغذية الرياضيين. لا يقدّم التطبيق خططاً أسرع، '
                          'ولا ينزل هدفك تحت حد أدنى آمن. ولهذا أيضاً يضبط مقدار البروتين على 1.6 غ لكل كيلوغرام من وزنك.',
                    )
                  : s.tr(
                      'Gaining slowly gives the body time to build muscle, so less of the new weight is fat. '
                          'The green stretch is a common guide used in sports nutrition.',
                      'الزيادة البطيئة تمنح الجسم وقتاً لبناء العضلات، فيكون القليل من الوزن الجديد دهوناً. '
                          'الجزء الأخضر دليل شائع في تغذية الرياضيين.',
                    ),
              style: MiqdarType.reading.copyWith(color: c.ink),
            ),
            const SizedBox(height: 12),
            Text(
              s.tr('General guidance, not medical advice.', 'إرشاد عام وليس نصيحة طبية.'),
              style: MiqdarType.caption.copyWith(color: c.inkMuted),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _diabetesDetails(MiqdarController controller, S s) {
    final c = context.mq;
    final d = controller.diabetes;
    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 10),
          child: Text(text, style: MiqdarType.titleCard.copyWith(color: c.ink)),
        );
    return _Page(
      title: s.tr('About your diabetes', 'عن السكري لديك'),
      note: s.tr('These answers decide whether the app suggests a carb number or leaves it to your care team.',
          'تحدد هذه الإجابات هل يقترح التطبيق رقماً للكربوهيدرات أم يتركه لفريقك الطبي.'),
      action: _continue(s),
      child: ListView(padding: EdgeInsets.zero, children: [
        label(s.tr('Which type?', 'أي نوع؟')),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.6,
          children: [
            for (final (type, text) in [
              (DiabetesType.type1, s.tr('Type 1', 'النوع الأول')),
              (DiabetesType.type2, s.tr('Type 2', 'النوع الثاني')),
              (DiabetesType.other, s.tr('Other', 'نوع آخر')),
              (DiabetesType.notSure, s.tr('Not sure', 'لست متأكداً')),
            ])
              OptionCard(
                title: text,
                selected: d.type == type,
                onTap: () => controller.updateDiabetes(d.copyWith(type: type)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        label(s.tr('Do you take insulin?', 'هل تستخدم الإنسولين؟')),
        Row(children: [
          for (final v in [false, true]) ...[
            Expanded(
              child: OptionCard(
                title: v ? s.tr('Yes', 'نعم') : s.tr('No', 'لا'),
                selected: d.usesInsulin == v,
                onTap: () => controller.updateDiabetes(d.copyWith(usesInsulin: v)),
              ),
            ),
            if (!v) const SizedBox(width: 10),
          ],
        ]),
      ]),
    );
  }

  Widget _result(MiqdarController controller, S s) {
    final c = context.mq;
    final suggestion = _suggestion;
    final profile = _profile;
    if (suggestion == null || profile == null) {
      // Should not happen: every earlier page has an answer. Go back rather than guess.
      return _Page(
        title: s.tr('Your daily goal', 'هدفك اليومي'),
        action: FilledButton(onPressed: () => _go(-1), child: Text(s.tr('Back', 'رجوع'))),
        child: const SizedBox.shrink(),
      );
    }
    final goals = suggestion.goals;
    if (goals == null) {
      return _Page(
        title: s.tr('Ask a doctor or dietitian', 'استشر طبيباً أو أخصائي تغذية'),
        action: FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: _busy
              ? null
              // A new user has no goals yet, so the default target must not stand in for one.
              : () => _save(controller, widget.firstRun ? controller.goals.copyWith(trackingOnly: true) : null),
          child: Text(s.tr('Continue', 'متابعة')),
        ),
        child: Text(
          [
            suggestion.block == GoalBlock.underAge
                ? s.tr('The calculation is meant for adults, so the app does not suggest a calorie goal under 18.',
                    'الحساب مخصص للبالغين، لذا لا يقترح التطبيق هدفاً للسعرات لمن هم دون 18 عاماً.')
                : s.tr(
                    'The calculation does not fit pregnancy or breastfeeding, so the app does not suggest a calorie goal.',
                    'لا يناسب الحساب الحمل أو الرضاعة، لذا لا يقترح التطبيق هدفاً للسعرات.'),
            s.tr('You can still record your meals, and set goals by hand in Daily Goals if you are given any.',
                'لا يزال بإمكانك تسجيل وجباتك، وتحديد الأهداف يدوياً من الأهداف اليومية إن أُعطيت لك.'),
          ].join(' '),
          style: MiqdarType.reading.copyWith(color: c.ink),
        ),
      );
    }
    final breakdown = goalBreakdown(profile, DateTime.now())!;
    return _Page(
      title: s.tr('Your daily goal', 'هدفك اليومي'),
      action: Column(mainAxisSize: MainAxisSize.min, children: [
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: _busy ? null : () => _save(controller, goals),
          child: Text(s.tr('Use These Goals', 'استخدم هذه الأهداف')),
        ),
        if (!widget.firstRun)
          TextButton(
            onPressed: _busy ? null : () => _save(controller, null),
            child: Text(s.tr(
              'Keep My Current Goals (${controller.goals.calories.toStringAsFixed(0)} kcal)',
              'أبقِ أهدافي الحالية (${controller.goals.calories.toStringAsFixed(0)} سعرة)',
            )),
          ),
      ]),
      child: _GoalReveal(goals: goals, breakdown: breakdown, profile: profile),
    );
  }

  Widget _scale(MiqdarController controller, S s) {
    final c = context.mq;
    final linked = controller.linkedScale != null;
    final connected = controller.scaleDevice.visualState == ScaleVisualState.connected;
    return _Page(
      title: s.tr('Connect your Miqdar scale', 'اربط ميزان مقدار'),
      note: s.tr(
        'Put food on the scale, and its weight and photo arrive on this phone. You can also do this later in Profile, Devices.',
        'ضع الطعام على الميزان، فيصل وزنه وصورته إلى هذا الهاتف. يمكنك فعل ذلك لاحقاً من حسابي، الأجهزة.',
      ),
      action: Column(mainAxisSize: MainAxisSize.min, children: [
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: linked || connected
              ? () => _go(1)
              : () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LinkScaleScreen()));
                  if (mounted) setState(() {});
                },
          child: Text(linked || connected ? s.tr('Continue', 'متابعة') : s.tr('Link a Scale', 'ربط ميزان')),
        ),
        if (!linked && !connected) TextButton(onPressed: () => _go(1), child: Text(s.tr('Later', 'لاحقاً'))),
      ]),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 132,
            height: 132,
            decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
            child: Icon(MiqdarIcons.scale, size: 60, color: c.ink),
          ),
          const SizedBox(height: 20),
          if (linked)
            MiqdarPill(text: s.tr('Linked over the internet', 'مرتبط عبر الإنترنت'), tone: PillTone.live)
          else
            ScaleStatusLabel(state: controller.scaleDevice.visualState),
        ]),
      ),
    );
  }

  Widget _reminders(MiqdarController controller, S s) {
    final c = context.mq;
    final today = DateTime.now();
    Widget preview(int hour, String body) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(10)),
              child: Icon(MiqdarIcons.restaurant, size: 20, color: c.bg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('Miqdar', style: MiqdarType.label.copyWith(color: c.ink)),
                  const Spacer(),
                  Text(s.date(DateTime(today.year, today.month, today.day, hour), 'h:mm a'),
                      style: MiqdarType.caption.copyWith(color: c.inkMuted)),
                ]),
                const SizedBox(height: 2),
                Text(body, style: MiqdarType.body.copyWith(color: c.ink)),
              ]),
            ),
          ]),
        );
    return _Page(
      title: s.tr('Remind me to log meals', 'ذكّرني بتسجيل الوجبات'),
      note: s.tr(
        'One reminder at lunch and one at dinner, only when you have not logged that meal yet. Change the times in Profile.',
        'تذكير عند الغداء وآخر عند العشاء، فقط إن لم تسجّل تلك الوجبة بعد. غيّر الأوقات من حسابي.',
      ),
      action: Column(mainAxisSize: MainAxisSize.min, children: [
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  await controller.updateReminders(ReminderSettings.gettingStarted);
                  if (mounted) _leave();
                },
          child: Text(s.tr('Turn On Reminders', 'تفعيل التذكيرات')),
        ),
        TextButton(onPressed: _busy ? null : _leave, child: Text(s.tr('Not Now', 'ليس الآن'))),
      ]),
      child: ListView(padding: const EdgeInsets.only(top: 8), children: [
        preview(14, s.tr('Time to log your lunch', 'حان وقت تسجيل غدائك')),
        preview(22, s.tr('Time to log your dinner', 'حان وقت تسجيل عشائك')),
      ]),
    );
  }

  // Building blocks.

  Widget _continue(S s, {bool enabled = true}) => FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        onPressed: enabled ? () => _go(1) : null,
        child: Text(s.tr('Continue', 'متابعة')),
      );

  Widget _cards<T>({
    required List<T> values,
    required T? selected,
    required String Function(T) title,
    String Function(T)? subtitle,
    IconData Function(T)? icon,
    required ValueChanged<T> onTap,
  }) =>
      ListView.separated(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        itemCount: values.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, i) => OptionCard(
          title: title(values[i]),
          subtitle: subtitle?.call(values[i]),
          icon: icon?.call(values[i]),
          selected: selected == values[i],
          onTap: () => onTap(values[i]),
        ),
      );

  Widget _rulerLayout({required Widget big, required Widget ruler, Widget? under, Widget? footer}) => Column(children: [
        const Spacer(flex: 2),
        big,
        if (under != null) ...[const SizedBox(height: 6), under],
        const SizedBox(height: 36),
        // The tape runs to the screen's edges, past the page margins.
        SizedBox(
            height: 120,
            child: OverflowBox(maxWidth: math.min(MediaQuery.sizeOf(context).width, _maxWidth), child: ruler)),
        if (footer != null) ...[const SizedBox(height: 12), footer],
        const Spacer(flex: 3),
      ]);

  Widget _weightRuler(
    S s, {
    required double value,
    required double min,
    required double max,
    required String label,
    required ValueChanged<double> onChanged,
    double? marker,
    String? markerLabel,
  }) =>
      MeasureRuler(
        // A new ruler when its range changes, so it starts where it should.
        key: ValueKey('$label $min $max'),
        min: min,
        max: max,
        step: 0.1,
        spacing: 9,
        majorEvery: 10,
        labelEvery: 10,
        value: value,
        marker: marker,
        markerLabel: markerLabel,
        semanticLabel: label,
        format: (v) => s.tr('${v.toStringAsFixed(1)} kg', '${v.toStringAsFixed(1)} كغ'),
        onChanged: onChanged,
      );
}

/// Back, progress and Skip, above every page.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.progress, required this.onBack, required this.onSkip, required this.skipLabel});

  final double progress;
  final VoidCallback? onBack;
  final VoidCallback? onSkip;
  final String skipLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.mq;
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(children: [
        SizedBox(
          width: 48,
          height: 48,
          child: AnimatedOpacity(
            opacity: onBack == null ? 0 : 1,
            duration: MiqdarMotion.quick,
            child: IconButton(
              tooltip: s.tr('Back', 'رجوع'),
              onPressed: onBack,
              icon: Icon(MiqdarIcons.chevronLeft, color: c.ink),
            ),
          ),
        ),
        Expanded(
          child: Semantics(
            label: s.tr('Progress', 'التقدم'),
            value: '${(progress * 100).round()}%',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 6,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: progress),
                  duration: MiqdarMotion.page,
                  curve: MiqdarMotion.settle,
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: value,
                    minHeight: 6,
                    backgroundColor: c.surfaceSunken,
                    color: c.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          width: 72,
          child: onSkip == null
              ? null
              : TextButton(
                  onPressed: onSkip,
                  child: Text(skipLabel, style: MiqdarType.button.copyWith(color: c.inkMuted)),
                ),
        ),
      ]),
    );
  }
}

/// One question: a title, an optional line under it, the answer area and the main action.
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.child, required this.action, this.note, this.fromHealth = false});

  final String title;
  final String? note;
  final bool fromHealth;
  final Widget child;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final c = context.mq;
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: Text(title, style: MiqdarType.titleScreen.copyWith(color: c.ink))),
        if (note != null) ...[
          const SizedBox(height: 8),
          Text(note!, style: MiqdarType.body.copyWith(color: c.inkMuted)),
        ],
        if (fromHealth) ...[
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(MiqdarIcons.favorite, size: 14, color: c.danger, fill: 1),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(s.tr('From Apple Health. Check it is right.', 'من صحة Apple. تأكد من صحته.'),
                      style: MiqdarType.label.copyWith(color: c.ink)),
                ),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 24),
        Expanded(child: child),
        const SizedBox(height: 12),
        action,
      ]),
    );
  }
}

/// A big number with its unit, steady in width while it changes.
class _BigValue extends StatelessWidget {
  const _BigValue({required this.value, required this.unit});

  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final c = context.mq;
    return Semantics(
      liveRegion: true,
      label: '$value $unit',
      child: ExcludeSemantics(
        // Shrinks rather than overflows on a narrow phone or with a long unit.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            // The rolling digits have no text baseline, so the unit sits at their foot by hand.
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              RollingNumber(value, style: MiqdarType.weightLive.copyWith(color: c.ink)),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(unit, style: MiqdarType.titleCard.copyWith(color: c.inkMuted)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The payoff: the calories count up inside their ring, the three macros fill, and the working
/// is one tap away. The calculation is instant, so nothing pretends to be thinking.
class _GoalReveal extends StatefulWidget {
  const _GoalReveal({required this.goals, required this.breakdown, required this.profile});

  final NutritionGoals goals;
  final GoalBreakdown breakdown;
  final BodyProfile profile;

  @override
  State<_GoalReveal> createState() => _GoalRevealState();
}

class _GoalRevealState extends State<_GoalReveal> with SingleTickerProviderStateMixin {
  late final AnimationController _reveal =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  bool _showWorking = false;

  /// The calories start as zeros, then every column rolls to its digit.
  bool _rolled = false;
  Timer? _roll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reveal.isAnimating || _reveal.isCompleted) return;
    if (MiqdarMotion.reduced(context)) {
      _reveal.value = 1;
      _rolled = true;
    } else {
      _roll = Timer(const Duration(milliseconds: 120), () {
        if (mounted) setState(() => _rolled = true);
      });
      _reveal.forward().whenComplete(() {
        if (mounted) HapticFeedback.mediumImpact();
      });
    }
  }

  @override
  void dispose() {
    _roll?.cancel();
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mq;
    final s = S.of(context);
    final g = widget.goals;
    final number = NumberFormat('#,##0', 'en');
    final ring = CurvedAnimation(parent: _reveal, curve: const Interval(0, 0.7, curve: MiqdarMotion.settle));
    Animation<double> bar(int i) =>
        CurvedAnimation(parent: _reveal, curve: Interval(0.35 + i * 0.12, 0.75 + i * 0.08, curve: MiqdarMotion.settle));

    final macros = [
      (s.tr('Protein', 'البروتين'), g.protein, c.nProtein, g.protein * 4),
      (s.tr('Carbs', 'الكربوهيدرات'), g.carbohydrates, c.nCarbs, g.carbohydrates * 4),
      (s.tr('Fat', 'الدهون'), g.fat, c.nFat, g.fat * 9),
    ];

    return ListView(padding: EdgeInsets.zero, children: [
      Center(
        child: AnimatedBuilder(
          animation: ring,
          builder: (context, _) => SizedBox(
            width: 220,
            height: 220,
            child: CustomPaint(
              painter:
                  _RingPainter(progress: ring.value, track: c.surfaceSunken, color: c.nCalories, clockwise: !s.isAr),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(s.tr('Eat about', 'تناول حوالي'), style: MiqdarType.body.copyWith(color: c.inkMuted)),
                  RollingNumber(
                    _rolled
                        ? number.format(g.calories.round())
                        : number.format(g.calories.round()).replaceAll(RegExp('[0-9]'), '0'),
                    stagger: const Duration(milliseconds: 90),
                    style: MiqdarType.numberXl.copyWith(color: c.ink, fontSize: 52),
                  ),
                  Text(s.tr('kcal a day', 'سعرة في اليوم'), style: MiqdarType.label.copyWith(color: c.inkMuted)),
                ]),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Center(child: MiqdarPill(text: s.tr('Estimate', 'تقدير'), tone: PillTone.accent)),
      const SizedBox(height: 24),
      Row(children: [
        for (var i = 0; i < macros.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(
            child: AnimatedBuilder(
              animation: bar(i),
              builder: (context, _) {
                final (name, grams, color, kcal) = macros[i];
                final share = g.calories <= 0 ? 0.0 : (kcal / g.calories).clamp(0.0, 1.0);
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    NutrientDot(color: color),
                    const SizedBox(width: 6),
                    Flexible(
                        child: Text(name,
                            style: MiqdarType.label.copyWith(color: c.inkMuted), overflow: TextOverflow.ellipsis)),
                  ]),
                  const SizedBox(height: 4),
                  Text('${(grams * bar(i).value).round()} ${s.unitG}',
                      textDirection: ui.TextDirection.ltr, style: MiqdarType.titleCard.copyWith(color: c.ink)),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: share * bar(i).value,
                      minHeight: 6,
                      backgroundColor: c.surfaceSunken,
                      color: color,
                    ),
                  ),
                ]);
              },
            ),
          ),
        ],
      ]),
      if (widget.breakdown.limitedToMinimum) ...[
        const SizedBox(height: 16),
        Text(
          s.tr(
              'Your plan would go below the safe minimum, so the goal is set at the minimum. A slower pace may suit you better.',
              'خطتك ستنزل تحت الحد الأدنى الآمن، لذا ضُبط الهدف عند الحد الأدنى. قد يناسبك معدل أبطأ.'),
          style: MiqdarType.body.copyWith(color: c.accentInk),
        ),
      ],
      const SizedBox(height: 20),
      SurfaceCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          InkWell(
            onTap: () => setState(() => _showWorking = !_showWorking),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Icon(MiqdarIcons.science, size: 20, color: c.ink),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(s.tr('How we worked this out', 'كيف حسبناه'),
                        style: MiqdarType.titleCard.copyWith(color: c.ink))),
                AnimatedRotation(
                  turns: _showWorking ? 0.25 : 0,
                  duration: MiqdarMotion.quick,
                  child: Icon(MiqdarIcons.chevronRight, color: c.inkMuted),
                ),
              ]),
            ),
          ),
          AnimatedSize(
            duration: MiqdarMotion.quick,
            curve: MiqdarMotion.settle,
            alignment: Alignment.topCenter,
            child: _showWorking
                ? _Working(breakdown: widget.breakdown, profile: widget.profile)
                : const SizedBox(width: double.infinity),
          ),
        ]),
      ),
      const SizedBox(height: 8),
    ]);
  }
}

/// The calculation step by step, with the person's own numbers.
class _Working extends StatelessWidget {
  const _Working({required this.breakdown, required this.profile});

  final GoalBreakdown breakdown;
  final BodyProfile profile;

  @override
  Widget build(BuildContext context) {
    final c = context.mq;
    final s = S.of(context);
    final b = breakdown;
    final n = NumberFormat('#,##0', 'en');
    String kg(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);
    final female = profile.sex == BodySex.female;
    final pace = (b.changeKcal.abs() / (7700 / 7));

    // Each step: its name, the sum with the person's numbers (always left to right), and a note.
    final cm = s.tr('cm', 'سم'), kgU = s.tr('kg', 'كغ'), yrs = s.tr('years', 'سنة'), kcal = s.unitKcal;
    final paceText = pace.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
    final steps = <(String, String, String?)>[
      (
        s.tr('Energy at rest', 'الطاقة وقت الراحة'),
        '10 × ${kg(profile.weightKg)} $kgU + 6.25 × ${kg(profile.heightCm)} $cm − 5 × ${b.age} $yrs ${female ? '− 161' : '+ 5'} = ${n.format(b.restingKcal)} $kcal',
        s.tr('The Mifflin-St Jeor equation.', 'معادلة ميفلين-سانت جيور.'),
      ),
      (
        s.tr('Your activity', 'نشاطك'),
        '${n.format(b.restingKcal)} × ${b.activityMultiplier} = ${n.format(b.maintenanceKcal)} $kcal',
        s.tr('What keeps your weight steady.', 'ما يحافظ على وزنك ثابتاً.'),
      ),
      if (b.changeKcal != 0)
        (
          b.changeKcal < 0 ? s.tr('To lose', 'للخسارة') : s.tr('To gain', 'للزيادة'),
          '$paceText $kgU × 7,700 ÷ 7 = ${b.changeKcal < 0 ? '−' : '+'} ${n.format(b.changeKcal.abs())} $kcal',
          s.tr('A day, for $paceText kg a week; 1 kg of body weight is about 7,700 kcal.',
              'يومياً، لـ $paceText كغ أسبوعياً؛ 1 كغ من وزن الجسم نحو 7,700 سعرة.'),
        ),
      (
        s.tr('Your goal', 'هدفك'),
        b.limitedToMinimum
            ? '${n.format(b.plannedKcal)} → ${n.format(b.minimumKcal)} $kcal'
            : '${n.format(b.plannedKcal)} ≈ ${n.format(b.calories)} $kcal',
        b.limitedToMinimum
            ? s.tr('Raised to the safe minimum.', 'رُفع إلى الحد الأدنى الآمن.')
            : s.tr('Rounded to the nearest 50.', 'مقرّب لأقرب 50.'),
      ),
      (
        s.tr('Protein, fat, carbs', 'البروتين والدهون والكربوهيدرات'),
        '1.6 × ${kg(profile.weightKg)} = ${n.format(b.protein)} ${s.unitG}',
        s.tr('Protein 1.6 g for each kg you weigh, to protect muscle; fat 30% of calories; carbs the rest.',
            'البروتين 1.6 غ لكل كيلوغرام من وزنك لحماية العضلات، والدهون 30% من السعرات، والكربوهيدرات الباقي.'),
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(children: [
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.surfaceSunken, shape: BoxShape.circle),
                child: Text('${i + 1}', style: MiqdarType.caption.copyWith(color: c.ink)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(steps[i].$1, style: MiqdarType.bodyStrong.copyWith(color: c.ink)),
                  const SizedBox(height: 2),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(steps[i].$2,
                        textDirection: ui.TextDirection.ltr,
                        style: MiqdarType.body.copyWith(color: c.ink, fontSize: 14)),
                  ),
                  if (steps[i].$3 != null)
                    Text(steps[i].$3!, style: MiqdarType.body.copyWith(color: c.inkMuted, fontSize: 14)),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.progress, required this.track, required this.color, required this.clockwise});

  final double progress;
  final Color track;
  final Color color;
  final bool clockwise;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - stroke / 2;
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = track
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke);
    if (progress <= 0.001) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * progress * (clockwise ? 1 : -1),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color || old.track != track;
}
