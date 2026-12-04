import 'package:flutter_test/flutter_test.dart';
import 'package:miqdar_mobile/models/daily_limits.dart';
import 'package:miqdar_mobile/models/diabetes.dart';
import 'package:miqdar_mobile/models/nutrition.dart';

const _goals = NutritionGoals(
  calories: 2000,
  sugar: 50,
  sodium: 2300,
  potassium: 3500,
  carbohydrates: 250,
  protein: 90,
);

const _type2 = DiabetesSettings(hasDiabetes: true, type: DiabetesType.type2);
final _suggested = _type2.copyWith(mealCarbsG: 45, snackCarbsG: 15, source: CarbPlanSource.suggested);

void main() {
  test('without diabetes: the sugar goal, no carb numbers', () {
    final limits = DailyLimits.of(goals: _goals, diabetes: const DiabetesSettings());
    expect(limits.limitGoals.sugar, 50);
    expect(limits.mealCarbsFor('Lunch'), isNull);
    expect(limits.contextFor('Lunch').hasDiabetes, isFalse);
    expect(limits.contextFor(null).dayCarbLimitG, isNull);
  });

  test("a suggested number applies to the screen and the warning alike, and stops for both", () {
    final applies = DailyLimits.of(goals: _goals, diabetes: _suggested);
    expect(applies.mealCarbsFor('Lunch'), 45);
    expect(applies.contextFor('Lunch').mealCarbLimitG, 45);
    expect(applies.contextFor(null).dayCarbLimitG, 45 * 3 + 15);

    for (final stopped in [
      DailyLimits.of(goals: _goals, diabetes: _suggested, kidneyDisease: true),
      DailyLimits.of(goals: _goals, diabetes: _suggested, ramadanMode: true),
      DailyLimits.of(goals: _goals, diabetes: _suggested.copyWith(usesInsulin: true)),
    ]) {
      expect(stopped.carbBlock, isNotNull);
      expect(stopped.mealCarbsFor('Lunch'), isNull);
      expect(stopped.contextFor('Lunch').mealCarbLimitG, isNull);
      expect(stopped.contextFor(null).dayCarbLimitG, isNull);
    }
  });

  test("a doctor's number, or Miqdar's taken anyway, always applies", () {
    final doctor = DailyLimits.of(
      goals: _goals,
      diabetes: _type2.copyWith(mealCarbsG: 50, snackCarbsG: 20, source: CarbPlanSource.doctor),
      ramadanMode: true,
    );
    expect(doctor.contextFor('Iftar').mealCarbLimitG, 50);
    expect(doctor.contextFor('Snack').mealCarbLimitG, 20);
    // Ramadan has two main meals.
    expect(doctor.dayCarbsG, 50 * 2 + 20);

    final anyway = DailyLimits.of(
      goals: _goals,
      diabetes: const DiabetesSettings(hasDiabetes: true, type: DiabetesType.type1)
          .copyWith(mealCarbsG: 45, snackCarbsG: 15, source: CarbPlanSource.chosenAnyway),
    );
    expect(anyway.carbBlock, CarbAdviceBlock.type1);
    expect(anyway.mealCarbsFor('Dinner'), 45);
  });

  test("the sugar limit: general until chosen, then Miqdar's 5% or the person's own", () {
    expect(DailyLimits.of(goals: _goals, diabetes: _type2).sugarLimitG, 50);
    expect(
      DailyLimits.of(goals: _goals, diabetes: _type2.copyWith(sugarSource: SugarLimitSource.recommended)).sugarLimitG,
      25,
    );
    final own = DailyLimits.of(
      goals: _goals,
      diabetes: _type2.copyWith(sugarSource: SugarLimitSource.own, ownSugarLimitG: 30),
    );
    expect(own.sugarLimitG, 30);
    expect(own.limitGoals.sugar, 30);
    expect(own.limitGoals.calories, 2000);
  });
}
