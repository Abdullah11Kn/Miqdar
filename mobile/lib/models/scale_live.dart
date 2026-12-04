import 'nutrition.dart';

/// The scale's live status, as `GET /scale/live` reports it (docs/API.md), read once here so the
/// rest of the app works with typed values instead of raw keys.
class ScaleLive {
  const ScaleLive({
    required this.weightG,
    this.isStable = true,
    this.simulated = false,
    this.autoCapture = false,
    this.captureState = 'idle',
    this.sensorError,
    this.bootId,
    this.plate,
    this.cancelRequest,
    this.saveRequest,
    this.latestCapture,
  });

  /// Null when the answer carried no weight, which the app treats as no reading at all.
  final double? weightG;
  final bool isStable;
  final bool simulated;
  final bool autoCapture;
  final String captureState;
  final String? sensorError;

  /// Changes each time the scale's app starts, so a restart can be told apart from a quiet moment.
  final String? bootId;
  final ScalePlate? plate;

  /// The capture the touchscreen asked to cancel, or to save, waiting for the phone's answer.
  final String? cancelRequest;
  final String? saveRequest;
  final CaptureSummary? latestCapture;

  bool get hasReading => weightG != null;

  factory ScaleLive.fromJson(Map<String, dynamic> json) {
    final plate = json['plate'];
    final capture = json['latest_capture'];
    return ScaleLive(
      weightG: (json['live_weight_g'] as num?)?.toDouble(),
      isStable: json['is_stable'] as bool? ?? true,
      simulated: json['mode'] == 'simulated',
      autoCapture: json['auto_capture'] as bool? ?? false,
      captureState: json['capture_state'] as String? ?? 'idle',
      sensorError: json['sensor_error'] as String?,
      bootId: json['boot_id'] as String?,
      plate: plate is Map<String, dynamic> ? ScalePlate.fromJson(plate) : null,
      cancelRequest: json['cancel_request'] as String?,
      saveRequest: json['save_request'] as String?,
      latestCapture: capture is Map<String, dynamic> ? CaptureSummary.fromJson(capture) : null,
    );
  }
}

/// The last capture's summary in the live status; the photo itself comes from `/scale/capture/latest`.
class CaptureSummary {
  const CaptureSummary({required this.eventId, this.ageS = 0});

  final String? eventId;

  /// How long ago it was taken, in seconds.
  final double ageS;

  factory CaptureSummary.fromJson(Map<String, dynamic> json) => CaptureSummary(
        eventId: json['event_id'] as String?,
        ageS: (json['age_s'] as num?)?.toDouble() ?? 0,
      );
}
