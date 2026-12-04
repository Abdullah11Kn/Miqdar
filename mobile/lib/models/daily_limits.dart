import '../services/alert_service.dart';
import 'body_profile.dart';
import 'diabetes.dart';
import 'nutrition.dart';

/// Which limits apply to this person today. The one answer the carb card, Home's bars, the red
/// warning before Save, the bell and the weekly summary all ask, so they cannot disagree.
///
/// Pure: built from the person's settings, with no app state, so a test can build any case.
class DailyLimits {
  DailyLimits._({
    required this.goals,
    required this.diabetes,
    required this.weightGoal,
    required this.carbBlock,
    required this.fasting,
    required this.sugarLimitG,
  });

  factory DailyLimits.of({
    required NutritionGoals goals,
    required DiabetesSettings diabetes,
    BodyProfile? profile,
    bool kidneyDisease = false,
    bool ramadanMode = false,
    DateTime? now,
  }) {
    final block = carbAdviceBlock(
      diabetes,
      profile: profile,
      kidneyDisease: kidneyDisease,
      fasting: ramadanMode,
      now: now,
    );
    return DailyLimits._(
      goals: goals,
      diabetes: diabetes,
      weightGoal: profile?.goal,
      carbBlock: block,
      fasting: ramadanMode,
      sugarLimitG: _sugarLimit(goals, diabetes),
    );
  }

  /// The goals the person set or accepted.
  final NutritionGoals goals;
  final DiabetesSettings diabetes;
  final WeightGoal? weightGoal;

  /// Why no carb number is suggested to this person, or null when one can be.
  final CarbAdviceBlock? carbBlock;

  /// Ramadan mode: two main meals, iftar and suhoor.
  final bool fasting;

  /// The daily free-sugar limit in use: in diabetes mode Miqdar's stricter number or the person's
  /// own, once chosen; otherwise the sugar goal.
  final double sugarLimitG;

  static double _sugarLimit(NutritionGoals goals, DiabetesSettings diabetes) {
    if (!diabetes.hasDiabetes) return goals.sugar;
    return switch (diabetes.sugarSource) {
      SugarLimitSource.recommended => freeSugarLimitG(goals.calories, diabetes: true),
      SugarLimitSource.own => diabetes.ownSugarLimitG ?? goals.sugar,
      SugarLimitSource.general => goals.sugar,
    };
  }

  /// The goals the red warnings and bars check against.
  NutritionGoals get limitGoals => goals.copyWith(sugar: sugarLimitG);

  /// Whether the carb numbers apply. Miqdar's suggestion stops applying once it would no longer be
  /// offered (Ramadan, insulin, a kidney diet...); numbers from a doctor, or Miqdar's taken anyway
  /// after the stronger notice, always apply.
  bool get carbPlanApplies =>
      diabetes.hasPlan && !(diabetes.source == CarbPlanSource.suggested && carbBlock != null);

  /// The planned carbs for one meal of [mealType], or null when no plan applies.
  double? mealCarbsFor(String mealType) => carbPlanApplies ? diabetes.carbTargetFor(mealType) : null;

  /// The day's carb limit, or null when no plan applies.
  double? get dayCarbsG => carbPlanApplies ? diabetes.dayCarbLimit(mainMeals: fasting ? 2 : 3) : null;

  /// What the alert check needs about the person, for a meal of [mealType], or the whole day when null.
  AlertContext contextFor(String? mealType) => AlertContext(
        hasDiabetes: diabetes.hasDiabetes,
        weightGoal: weightGoal,
        mealCarbLimitG: mealType == null ? null : mealCarbsFor(mealType),
        dayCarbLimitG: dayCarbsG,
      );
}
