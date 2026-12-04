import 'dart:math' as math;

import 'nutrition.dart';

enum BodySex { male, female }

enum ActivityLevel {
  sedentary(1.2),
  light(1.375),
  moderate(1.55),
  active(1.725),
  veryActive(1.9);

  const ActivityLevel(this.multiplier);
  final double multiplier;
}

enum WeightGoal { lose, maintain, gain }

enum BodyProfileProblem { age, height, weight, target, targetUnderweight, pace }

/// Why the app gives no calculated goal. The formula is not meant for these people.
enum GoalBlock { underAge, pregnancy }

/// Answers to the body profile. Stays on the phone and never goes to Gemini.
class BodyProfile {
  const BodyProfile({
    required this.sex,
    required this.birthYear,
    required this.heightCm,
    required this.weightKg,
    required this.activity,
    required this.goal,
    this.targetWeightKg,
    this.weeklyPaceKg,
    this.pregnantOrBreastfeeding = false,
  });

  static const minAge = 5;
  static const maxAge = 110;

  /// The fastest pace allowed for anyone, whatever their weight; heavier people may go up to
  /// [PaceGuide.max]. Kept so a pace chosen before the guide existed stays valid.
  static const maxWeeklyPaceKg = 0.5;
  static const underweightBmi = 18.5;

  /// The fastest weekly pace allowed for this weight and goal.
  static double maxPaceKg(double weightKg, WeightGoal goal) {
    final guide = PaceGuide.forWeight(weightKg, goal);
    return guide == null ? maxWeeklyPaceKg : math.max(maxWeeklyPaceKg, guide.max);
  }

  final BodySex sex;
  final int birthYear;
  final double heightCm;
  final double weightKg;
  final ActivityLevel activity;
  final WeightGoal goal;
  final double? targetWeightKg;
  final double? weeklyPaceKg;
  final bool pregnantOrBreastfeeding;

  int ageOn(DateTime now) => now.year - birthYear;

  /// The same person, once a target has been reached or no longer applies.
  BodyProfile get maintaining => BodyProfile(
        sex: sex,
        birthYear: birthYear,
        heightCm: heightCm,
        weightKg: weightKg,
        activity: activity,
        goal: WeightGoal.maintain,
        pregnantOrBreastfeeding: pregnantOrBreastfeeding,
      );

  BodyProfile withWeight(double kg) => BodyProfile(
        sex: sex,
        birthYear: birthYear,
        heightCm: heightCm,
        weightKg: kg,
        activity: activity,
        goal: goal,
        targetWeightKg: targetWeightKg,
        weeklyPaceKg: weeklyPaceKg,
        pregnantOrBreastfeeding: pregnantOrBreastfeeding,
      );

  /// What must be corrected before a goal can be calculated. Empty means valid.
  List<BodyProfileProblem> problems(DateTime now) {
    final age = ageOn(now);
    final found = <BodyProfileProblem>[
      if (age < minAge || age > maxAge) BodyProfileProblem.age,
      if (heightCm < 100 || heightCm > 250) BodyProfileProblem.height,
      if (weightKg < 20 || weightKg > 300) BodyProfileProblem.weight,
    ];
    if (goal == WeightGoal.maintain) return found;

    final target = targetWeightKg;
    final wrongWay = target == null ||
        target < 20 ||
        target > 300 ||
        (goal == WeightGoal.lose ? target >= weightKg : target <= weightKg);
    if (wrongWay) {
      found.add(BodyProfileProblem.target);
    } else if (goal == WeightGoal.lose && _bmi(target) < underweightBmi) {
      found.add(BodyProfileProblem.targetUnderweight);
    }
    final pace = weeklyPaceKg;
    if (pace == null || pace <= 0 || pace > maxPaceKg(weightKg, goal) + 0.001) found.add(BodyProfileProblem.pace);
    return found;
  }

  double _bmi(double kg) => kg / ((heightCm / 100) * (heightCm / 100));

  Map<String, Object?> toRow() => {
        'id': 1,
        'sex': sex.name,
        'birth_year': birthYear,
        'height_cm': heightCm,
        'weight_kg': weightKg,
        'activity': activity.name,
        'goal': goal.name,
        'target_weight_kg': targetWeightKg,
        'weekly_pace_kg': weeklyPaceKg,
        'pregnant_or_breastfeeding': pregnantOrBreastfeeding ? 1 : 0,
      };

  factory BodyProfile.fromRow(Map<String, Object?> row) => BodyProfile(
        sex: BodySex.values.byName(row['sex'] as String),
        birthYear: row['birth_year'] as int,
        heightCm: (row['height_cm'] as num).toDouble(),
        weightKg: (row['weight_kg'] as num).toDouble(),
        activity: ActivityLevel.values.byName(row['activity'] as String),
        goal: WeightGoal.values.byName(row['goal'] as String),
        targetWeightKg: (row['target_weight_kg'] as num?)?.toDouble(),
        weeklyPaceKg: (row['weekly_pace_kg'] as num?)?.toDouble(),
        pregnantOrBreastfeeding: row['pregnant_or_breastfeeding'] == 1,
      );
}

class GoalSuggestion {
  const GoalSuggestion({this.goals, this.block, this.limitedToMinimum = false});

  /// Null when [block] says no goal can be calculated.
  final NutritionGoals? goals;
  final GoalBlock? block;

  /// The plan asked for fewer calories than the safe minimum, so the minimum is used.
  final bool limitedToMinimum;
}

/// Every step from the answers to the daily goal, with the user's own numbers, so the app can
/// show how it worked the goal out. [suggestGoals] uses exactly these numbers.
class GoalBreakdown {
  const GoalBreakdown({
    required this.age,
    required this.restingKcal,
    required this.activityMultiplier,
    required this.maintenanceKcal,
    required this.changeKcal,
    required this.plannedKcal,
    required this.minimumKcal,
    required this.calories,
    required this.protein,
    required this.fat,
    required this.carbohydrates,
  });

  final int age;

  /// Mifflin-St Jeor: the energy the body uses at rest.
  final double restingKcal;
  final double activityMultiplier;

  /// Resting energy times the activity factor: what keeps the weight steady.
  final double maintenanceKcal;

  /// Taken away to lose, added to gain; 0 to keep the weight.
  final double changeKcal;
  final double plannedKcal;

  /// The safe minimum the goal never goes below.
  final double minimumKcal;

  /// The goal, rounded to 50 kcal and kept within the safe range.
  final double calories;
  final double protein;
  final double fat;
  final double carbohydrates;

  bool get limitedToMinimum => plannedKcal < minimumKcal;
}

/// Null when the formula is not meant for this person (see [GoalSuggestion.block]).
GoalBreakdown? goalBreakdown(BodyProfile profile, DateTime now) {
  final age = profile.ageOn(now);
  final isFemale = profile.sex == BodySex.female;
  if (age < 18 || (isFemale && profile.pregnantOrBreastfeeding)) return null;

  final restingKcal = 10 * profile.weightKg + 6.25 * profile.heightCm - 5 * age + (isFemale ? -161 : 5);
  final pace = (profile.weeklyPaceKg ?? 0).clamp(0.0, BodyProfile.maxPaceKg(profile.weightKg, profile.goal));
  const kcalPerDayPerKgPerWeek = 7700 / 7;
  final change = switch (profile.goal) {
    WeightGoal.lose => -pace * kcalPerDayPerKgPerWeek,
    WeightGoal.gain => pace * kcalPerDayPerKgPerWeek,
    WeightGoal.maintain => 0.0,
  };
  final maintenance = restingKcal * profile.activity.multiplier;
  final planned = maintenance + change;

  final minimum = isFemale ? 1200.0 : 1500.0;
  final calories = _roundTo(planned.clamp(minimum, 4500.0), 50);
  final protein = _roundTo((1.6 * profile.weightKg).clamp(20.0, 300.0), 5);
  final fat = _roundTo((calories * 0.3 / 9).clamp(20.0, 200.0), 5);
  final carbs = _roundTo(((calories - protein * 4 - fat * 9) / 4).clamp(30.0, 500.0), 10);
  return GoalBreakdown(
    age: age,
    restingKcal: restingKcal,
    activityMultiplier: profile.activity.multiplier,
    maintenanceKcal: maintenance,
    changeKcal: change,
    plannedKcal: planned,
    minimumKcal: minimum,
    calories: calories,
    protein: protein,
    fat: fat,
    carbohydrates: carbs,
  );
}

/// Mifflin-St Jeor, adjusted for the weekly pace. Expects a profile with no [BodyProfile.problems].
/// Nutrients the profile says nothing about (sugar, sodium and so on) keep their values from [base].
GoalSuggestion suggestGoals(BodyProfile profile, NutritionGoals base, DateTime now) {
  if (profile.ageOn(now) < 18) return const GoalSuggestion(block: GoalBlock.underAge);
  if (profile.sex == BodySex.female && profile.pregnantOrBreastfeeding) {
    return const GoalSuggestion(block: GoalBlock.pregnancy);
  }
  final b = goalBreakdown(profile, now)!;
  return GoalSuggestion(
    goals: base.copyWith(
      calories: b.calories,
      protein: b.protein,
      fat: b.fat,
      carbohydrates: b.carbohydrates,
      sugar: freeSugarLimitG(b.calories),
      trackingOnly: false,
    ),
    limitedToMinimum: b.limitedToMinimum,
  );
}

/// The weekly pace a person can choose, in kg, worked out from their weight. Losing about 0.5 to 1%
/// of body weight a week, with enough protein, helps keep muscle; gaining about 0.25 to 0.5% a week
/// adds less fat. The screen shows only kilograms, never the percentages.
class PaceGuide {
  const PaceGuide({
    required this.min,
    required this.max,
    required this.recommendedLow,
    required this.recommendedHigh,
    required this.start,
  });

  final double min;
  final double max;
  final double recommendedLow;
  final double recommendedHigh;

  /// Where the slider starts: the middle of the recommended range.
  final double start;

  static const step = 0.05;

  /// Null when the goal is to keep the weight.
  static PaceGuide? forWeight(double weightKg, WeightGoal goal) {
    double kg(double percent) => math.max(step, _roundStep(weightKg * percent / 100));
    return switch (goal) {
      WeightGoal.maintain => null,
      WeightGoal.lose => PaceGuide(
          min: kg(0.25),
          max: kg(1.0),
          recommendedLow: kg(0.5),
          recommendedHigh: kg(1.0),
          start: kg(0.75),
        ),
      WeightGoal.gain => PaceGuide(
          min: kg(0.1),
          max: kg(0.5),
          recommendedLow: kg(0.25),
          recommendedHigh: kg(0.5),
          start: kg(0.375),
        ),
    };
  }

  bool isRecommended(double pace) => pace >= recommendedLow - 0.001 && pace <= recommendedHigh + 0.001;

  static double _roundStep(double value) => double.parse(((value / step).round() * step).toStringAsFixed(2));
}

/// When the target is reached at this pace, or null if it cannot be worked out.
DateTime? reachDate({required double weightKg, required double targetKg, required double paceKg, required DateTime now}) {
  if (paceKg <= 0) return null;
  final weeks = (weightKg - targetKg).abs() / paceKg;
  if (weeks.isNaN || weeks > 520) return null;
  return now.add(Duration(days: (weeks * 7 - 1e-6).ceil()));
}

/// Where the rulers start before anyone touches them: values typical for adults in Saudi Arabia,
/// so most people only need a small turn. They are starting points, never saved on their own.
abstract final class TypicalBody {
  static const ageYears = 25;
  static double heightCm(BodySex? sex) => sex == BodySex.female ? 157 : 170;
  static double weightKg(BodySex? sex) => sex == BodySex.female ? 68 : 80;
}

double _roundTo(double value, int step) => (value / step).round() * step.toDouble();

/// A body weight the user typed in. The kitchen scale cannot weigh a person.
class BodyWeightEntry {
  const BodyWeightEntry({required this.id, required this.measuredOn, required this.weightKg});

  final String id;
  final DateTime measuredOn;
  final double weightKg;

  Map<String, Object?> toRow() => {
        'id': id,
        'measured_on': measuredOn.toIso8601String(),
        'weight_kg': weightKg,
      };

  factory BodyWeightEntry.fromRow(Map<String, Object?> row) => BodyWeightEntry(
        id: row['id'] as String,
        measuredOn: DateTime.parse(row['measured_on'] as String),
        weightKg: (row['weight_kg'] as num).toDouble(),
      );
}
