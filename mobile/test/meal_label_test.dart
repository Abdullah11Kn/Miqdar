import 'package:flutter_test/flutter_test.dart';
import 'package:miqdar_mobile/data/local_database.dart';
import 'package:miqdar_mobile/models/nutrition.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A meal's values label ("Gemini estimate", "entered by you", "barcode") must read the same after
/// the app restarts as it did when the meal was saved. These tests save to a real database file,
/// close it, and open it again, as a restart does.

const _fileName = 'meal_label_test.db';

NutritionValues _values(double calories) => NutritionValues.fromJson({
      'calories_kcal': calories,
      'protein_g': 5.0,
      'carbohydrate_g': 20.0,
      'fat_g': 3.0,
      'sugar_g': 1.0,
      'fiber_g': 1.0,
      'sodium_mg': 50.0,
      'potassium_mg': 50.0,
    });

MealItemEntry _item(String id, String foodId, String status, double grams) => MealItemEntry(
      id: id,
      foodId: foodId,
      nameEn: id,
      nameAr: id,
      weightG: grams,
      nutrients: _values(grams),
      verificationStatus: status,
    );

RecognitionResult _single({required String foodId, required String status}) => RecognitionResult(
      eventId: 'event-$foodId',
      foodId: foodId,
      nameEn: 'Food',
      nameAr: 'طعام',
      weightG: 100,
      confidence: 0.9,
      verificationStatus: status,
      nutrients: _values(150),
      alertEvaluationMs: 0,
      alertSloMet: true,
      isMock: false,
      provider: 'test',
    );

Future<LocalDatabase> _open() async {
  final database = LocalDatabase(fileName: _fileName);
  await database.initialize();
  return database;
}

/// Closes the file and opens it again, as a restart of the app does.
Future<MealEntry> _reloaded(LocalDatabase database) async {
  await database.close();
  final fresh = await _open();
  final meals = await fresh.loadMeals();
  await fresh.close();
  return meals.single;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUp(() async {
    await databaseFactory.deleteDatabase(p.join(await getDatabasesPath(), _fileName));
  });

  test('a plate whose first food is from the food list and second is a Gemini estimate stays an estimate', () async {
    final database = await _open();
    final plate = RecognitionResult.forPlate(
      eventId: 'plate-1',
      items: [
        _item('rice', 'food_rice_white_cooked', 'reference_seed', 200),
        _item('chicken', '${aiFoodIdPrefix}chicken', aiEstimateStatus, 120),
      ],
      nameEn: 'Rice with chicken',
      nameAr: 'رز مع دجاج',
      confidence: 0.8,
      provider: 'test',
    );
    final saved = await database.saveRecognition(plate);
    expect(saved.verificationStatus, aiEstimateStatus);

    final reloaded = await _reloaded(database);
    expect(reloaded.verificationStatus, aiEstimateStatus);
    expect(reloaded.items.map((item) => item.verificationStatus), ['reference_seed', aiEstimateStatus]);
  });

  test('a food entered by hand is still "entered by you" after a restart', () async {
    final database = await _open();
    await database.saveRecognition(_single(foodId: 'custom_123', status: 'user_entered'));
    expect((await _reloaded(database)).verificationStatus, 'user_entered');
  });

  test('a plate food renamed by hand keeps its label after a restart', () async {
    final database = await _open();
    final plate = RecognitionResult.forPlate(
      eventId: 'plate-2',
      items: [
        _item('a', 'custom-a', 'user_entered', 150),
        _item('b', 'food_dates_medjool', 'verified_official_record', 40),
      ],
      nameEn: 'Plate',
      nameAr: 'طبق',
      confidence: 1,
      provider: 'test',
    );
    await database.saveRecognition(plate);
    expect((await _reloaded(database)).verificationStatus, 'user_entered');
  });

  test('barcode and Gemini single foods keep their labels', () async {
    var database = await _open();
    await database.saveRecognition(_single(foodId: '${barcodeFoodIdPrefix}5449000000996', status: barcodeStatus));
    expect((await _reloaded(database)).verificationStatus, barcodeStatus);

    await databaseFactory.deleteDatabase(p.join(await getDatabasesPath(), _fileName));
    database = await _open();
    await database.saveRecognition(_single(foodId: '${aiFoodIdPrefix}kabsa', status: aiEstimateStatus));
    expect((await _reloaded(database)).verificationStatus, aiEstimateStatus);
  });

  test('meals saved before the label was stored get the label they were saved with', () async {
    final database = await _open();
    await database.saveRecognition(RecognitionResult.forPlate(
      eventId: 'old-plate',
      items: [
        _item('rice', 'food_rice_white_cooked', 'reference_seed', 200),
        _item('chicken', '${aiFoodIdPrefix}chicken', aiEstimateStatus, 120),
      ],
      nameEn: 'Rice with chicken',
      nameAr: 'رز مع دجاج',
      confidence: 0.8,
      provider: 'test',
    ));
    await database.saveRecognition(
        _single(foodId: 'custom_1', status: 'user_entered'),
        eatenAt: DateTime.now().subtract(const Duration(minutes: 5)));
    await database.saveRecognition(
        _single(foodId: 'food_rice_white_cooked', status: 'reference_seed'),
        eatenAt: DateTime.now().subtract(const Duration(minutes: 10)));
    await database.close();

    // Turn the file back into what version 12 of the app left: no label column.
    final path = p.join(await getDatabasesPath(), _fileName);
    final raw = await openDatabase(path);
    await raw.execute('ALTER TABLE meals DROP COLUMN verification_status');
    await raw.setVersion(12);
    await raw.close();

    final upgraded = await _open();
    final meals = await upgraded.loadMeals();
    await upgraded.close();
    expect(meals, hasLength(3));
    final plate = meals.firstWhere((meal) => meal.items.length == 2);
    expect(plate.verificationStatus, aiEstimateStatus);
    expect(meals.firstWhere((meal) => meal.foodId == 'custom_1').verificationStatus, 'user_entered');
    expect(
      meals.firstWhere((meal) => meal.foodId == 'food_rice_white_cooked' && meal.items.isEmpty).verificationStatus,
      'reference_seed',
    );
  });

  test('editing a meal keeps its label', () async {
    final database = await _open();
    final saved = await database.saveRecognition(_single(foodId: 'custom_9', status: 'user_entered'));
    await database.updateMeal(saved.copyWith(notes: 'lunch at work', favourite: true));
    final reloaded = await _reloaded(database);
    expect(reloaded.notes, 'lunch at work');
    expect(reloaded.verificationStatus, 'user_entered');
  });
}
