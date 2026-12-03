import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:miqdar_mobile/services/api_service.dart';
import 'package:miqdar_mobile/services/gemini_relay.dart';
import 'package:miqdar_mobile/services/gemini_service.dart';

/// Gemini through Miqdar's server (ticket #50), with the server replaced by a MockClient.
class FakeRelay implements GeminiRelay {
  FakeRelay({this.fail = false});
  final bool fail;

  @override
  final Uri url = Uri.parse('https://project.test/functions/v1/gemini');

  @override
  Future<Map<String, String>> headers() async {
    if (fail) throw StateError('offline');
    return {'Content-Type': 'application/json', 'Authorization': 'Bearer session-token', 'apikey': 'pk'};
  }
}

http.Response _answer(Map<String, num> per100g, {String name = 'Rice'}) => http.Response.bytes(
      utf8.encode(jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode({
                    'candidates': [
                      {
                        'name_en': name,
                        'name_ar': 'x',
                        'confidence': 0.9,
                        'edible_fraction': 1.0,
                        'per_100g_edible': {
                          'calories_kcal': 0, 'protein_g': 0, 'carbohydrate_g': 0, 'fat_g': 0,
                          'sugar_g': 0, 'fiber_g': 0, 'sodium_mg': 0, 'potassium_mg': 0,
                          ...per100g,
                        },
                      },
                    ],
                  }),
                },
              ],
            },
          },
        ],
      })),
      200,
    );

const _rice = {'calories_kcal': 130, 'protein_g': 2.7, 'carbohydrate_g': 28, 'fat_g': 0.3};

http.Response _refusal(int code, String status) =>
    http.Response(jsonEncode({'error': {'code': code, 'status': status, 'message': 'Refused: $status'}}), code);

final _photo = Uint8List.fromList([0xff, 0xd8, 1, 2, 3, 0xff, 0xd9]);

void main() {
  test('through the server: no key in the app, the session sent, the request wrapped with its model', () async {
    final requests = <http.Request>[];
    final service = GeminiNutritionService(
      apiKey: '',
      models: const ['model-a', 'model-b'],
      relay: FakeRelay(),
      client: MockClient((r) async {
        requests.add(r);
        return _answer(_rice);
      }),
    );
    expect(service.configured, isTrue);
    expect(service.throughServer, isTrue);
    final result = await service.analyze(imageBytes: _photo, weightG: 200);
    expect(result.nameEn, 'Rice');
    expect(requests, hasLength(1));
    final sent = requests.single;
    expect(sent.url.toString(), 'https://project.test/functions/v1/gemini');
    expect(sent.headers['Authorization'], 'Bearer session-token');
    expect(sent.headers.containsKey('x-goog-api-key'), isFalse);
    final body = jsonDecode(sent.body) as Map<String, dynamic>;
    expect(body['model'], 'model-a');
    final request = body['request'] as Map<String, dynamic>;
    expect(request['generationConfig']['thinkingConfig'], {'thinkingLevel': 'low'});
    expect(jsonEncode(request['contents']), contains(base64Encode(_photo)));
  });

  test('the model order still holds: an overloaded model is skipped for the next', () async {
    final models = <String>[];
    final service = GeminiNutritionService(
      apiKey: '',
      models: const ['model-a', 'model-b'],
      relay: FakeRelay(),
      client: MockClient((r) async {
        final model = (jsonDecode(r.body) as Map<String, dynamic>)['model'] as String;
        models.add(model);
        return model == 'model-a' ? http.Response('{"error":{"code":503,"status":"UNAVAILABLE"}}', 503) : _answer(_rice);
      }),
    );
    final result = await service.analyze(imageBytes: _photo, weightG: 200);
    expect(models, ['model-a', 'model-b']);
    expect(result.model, 'model-b');
  });

  test('a model that refuses thinking is asked again without it, through the server', () async {
    final bodies = <Map<String, dynamic>>[];
    final service = GeminiNutritionService(
      apiKey: '',
      models: const ['model-a'],
      relay: FakeRelay(),
      client: MockClient((r) async {
        final body = jsonDecode(r.body) as Map<String, dynamic>;
        bodies.add(body);
        final thinking = (body['request']['generationConfig'] as Map).containsKey('thinkingConfig');
        return thinking ? http.Response('{"error":{"message":"thinking is not supported"}}', 400) : _answer(_rice);
      }),
    );
    await service.analyze(imageBytes: _photo, weightG: 200);
    expect(bodies, hasLength(2));
    expect((bodies.last['request']['generationConfig'] as Map).containsKey('thinkingConfig'), isFalse);
  });

  test("the daily limit stops at once, with the server's message, without trying other models", () async {
    var calls = 0;
    final service = GeminiNutritionService(
      apiKey: '',
      models: const ['model-a', 'model-b', 'model-c'],
      relay: FakeRelay(),
      client: MockClient((_) async {
        calls++;
        return _refusal(429, 'MIQDAR_DAILY_LIMIT');
      }),
    );
    await expectLater(
      service.analyze(imageBytes: _photo, weightG: 200),
      throwsA(isA<RecognitionException>()
          .having((e) => e.code, 'code', 'AI_QUOTA_EXCEEDED')
          .having((e) => e.message, 'message', 'Refused: MIQDAR_DAILY_LIMIT')),
    );
    expect(calls, 1);
  });

  test('a server without a key says so', () async {
    final service = GeminiNutritionService(
      apiKey: '',
      models: const ['model-a', 'model-b'],
      relay: FakeRelay(),
      client: MockClient((_) async => _refusal(503, 'MIQDAR_NO_KEY')),
    );
    await expectLater(service.analyze(imageBytes: _photo, weightG: 200),
        throwsA(isA<RecognitionException>().having((e) => e.code, 'code', 'AI_KEY_MISSING')));
  });

  test('no session (offline) says the server could not be reached', () async {
    var calls = 0;
    final service = GeminiNutritionService(
      apiKey: '',
      models: const ['model-a'],
      relay: FakeRelay(fail: true),
      client: MockClient((_) async {
        calls++;
        return _answer(_rice);
      }),
    );
    await expectLater(service.analyze(imageBytes: _photo, weightG: 200),
        throwsA(isA<RecognitionException>().having((e) => e.message, 'message', contains("Miqdar's server"))));
    expect(calls, 0);
  });

  test('the warm-up wakes the server function, asking nothing', () async {
    final hits = <http.Request>[];
    final service = GeminiNutritionService(
      apiKey: '',
      models: const ['m'],
      relay: FakeRelay(),
      client: MockClient((r) async {
        hits.add(r);
        return http.Response('{"ok":true}', 200);
      }),
    );
    service.warmUp();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(hits.single.method, 'GET');
    expect(hits.single.url.path, '/functions/v1/gemini');
  });

  group('zero-calorie food', () {
    GeminiNutritionService serviceAnswering(Map<String, num> per100g, String name) => GeminiNutritionService(
          apiKey: 'k',
          models: const ['m'],
          client: MockClient((_) async => _answer(per100g, name: name)),
        );

    test('water is accepted at 0 kcal', () async {
      final result = await serviceAnswering(const {}, 'Water').analyze(imageBytes: _photo, weightG: 330);
      expect(result.nameEn, 'Water');
      expect(result.nutrients.calories, 0);
    });

    test('0 kcal with real carbs is still impossible', () async {
      await expectLater(
        serviceAnswering(const {'carbohydrate_g': 10}, 'Juice').analyze(imageBytes: _photo, weightG: 250),
        throwsA(isA<RecognitionException>().having((e) => e.message, 'message', contains('cannot be right'))),
      );
    });

    test('black coffee on a mixed plate is a food, not unidentified', () async {
      final service = GeminiNutritionService(
        apiKey: 'k',
        models: const ['m'],
        client: MockClient((_) async => http.Response.bytes(
              utf8.encode(jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [
                        {
                          'text': jsonEncode({
                            'meal_name_en': 'Dates and coffee',
                            'meal_name_ar': 'تمر وقهوة',
                            'foods': [
                              for (final (name, kcal, carbs) in [('Dates', 280, 75), ('Black Coffee', 0, 0)])
                                {
                                  'name_en': name,
                                  'name_ar': name,
                                  'confidence': 0.9,
                                  'edible_fraction': 1,
                                  'per_100g_edible': {
                                    'calories_kcal': kcal, 'protein_g': kcal > 0 ? 2.5 : 0, 'carbohydrate_g': carbs,
                                    'fat_g': 0, 'sugar_g': carbs, 'fiber_g': 0, 'sodium_mg': 0, 'potassium_mg': 0,
                                  },
                                },
                            ],
                          }),
                        },
                      ],
                    },
                  },
                ],
              })),
              200,
            )),
      );
      final result = await service.analyzePlate(
        steps: [PlatePhoto(photo: _photo, grams: 30), PlatePhoto(photo: _photo, grams: 120)],
        eventId: 'e1',
      );
      expect(result.plateItems.map((i) => i.isUnidentified), [false, false]);
      expect(result.plateItems.last.nameEn, 'Black Coffee');
    });
  });
}
