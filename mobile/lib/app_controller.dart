import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback, rootBundle;
import 'package:image_picker/image_picker.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'data/food_catalog.dart';
import 'data/local_database.dart';
import 'l10n/strings.dart';
import 'models/body_profile.dart';
import 'models/adaptive_goal.dart';
import 'models/diabetes.dart';
import 'models/glucose.dart';
import 'models/water.dart';
import 'models/weekly_summary.dart';
import 'models/doctor_report.dart';
import 'models/nutrition.dart';
import 'models/ramadan.dart';
import 'services/account_service.dart';
import 'services/alert_service.dart';
import 'services/barcode_reader.dart';
import 'services/cloud_scale.dart';
import 'services/health_sync.dart';
import 'services/open_food_facts.dart';
import 'services/api_service.dart';
import 'services/gemini_service.dart';
import 'services/reminder_service.dart';
import 'showcase/showcase.dart';

/// A capture the scale could not finish, with the photo when one was taken.
class ScaleCaptureFailure {
  const ScaleCaptureFailure({required this.error, this.imageBytes, this.weightG = 0, this.event, this.plate});

  final RecognitionException error;
  final Uint8List? imageBytes;
  final double weightG;
  final Map<String, dynamic>? event;

  /// Set when a whole mixed plate failed. Its photos and grams are kept here.
  final TakenPlate? plate;

  /// A photo that reached the app can go back to Gemini without capturing again.
  bool get canRetry => plate != null || (imageBytes != null && event?['status'] == 'photo');
}

/// A finished plate the phone has taken from the scale.
class TakenPlate {
  const TakenPlate({required this.plateId, required this.steps, this.note = ''});

  final String plateId;
  final List<PlatePhoto> steps;
  final String note;

  double get totalG => steps.fold(0.0, (sum, step) => sum + step.grams);
}

/// A scale photo Gemini is still analyzing, shown to the user right away.
class PendingScaleCapture {
  const PendingScaleCapture({required this.imageBytes, required this.weightG});

  final Uint8List imageBytes;
  final double weightG;
}

class MiqdarController extends ChangeNotifier {
  MiqdarController({
    required this.localDatabase,
    required this.apiService,
    required this.alertService,
    ReminderScheduler? reminderScheduler,
    BarcodeReader? barcodeReader,
    HealthSync? healthSync,
    AccountService? accounts,
    ScaleCloud? scaleCloud,
  })  : accounts = accounts ?? AccountService.shared,
        scaleCloud = scaleCloud ?? ScaleCloud.shared,
        reminderScheduler = reminderScheduler ?? LocalNotificationReminders(),
        barcodeReader = barcodeReader ?? PhotoBarcodeReader(),
        healthSync = healthSync ?? PlatformHealthSync() {
    addListener(_refreshRemindersOnChange);
  }

  /// Miqdar accounts (Sign in with Apple through Supabase). The diary stays on the phone.
  final AccountService accounts;

  /// Linking a scale over the internet, through Supabase (issue #45).
  final ScaleCloud scaleCloud;

  /// The scale this phone holds over the internet, or null when it uses the scale's address.
  ScaleClaim? get linkedScale => apiService.cloudScale?.claim;

  /// Set when another phone linked to the scale this phone held; cleared on the next link.
  bool scaleTakenByAnotherPhone = false;

  bool _checkingLink = false;

  /// Links this phone to a scale with the code from its QR, from any network. Throws
  /// [ScaleCloudException]: invalid_code, network, failed or unavailable.
  Future<ScaleClaim> linkScale(String scaleId, String code) async {
    final claim = await scaleCloud.claim(scaleId.trim(), code.trim());
    await _openLink(claim);
    return claim;
  }

  Future<void> _openLink(ScaleClaim claim) async {
    final link = CloudScaleLink(claim, scaleCloud.channelFor(claim));
    if (!await link.open()) {
      await link.close();
      throw const ScaleCloudException('network', 'could not join the scale channel');
    }
    await apiService.cloudScale?.close();
    apiService.cloudScale = link;
    scaleTakenByAnotherPhone = false;
    _scaleFailures = 0;
    scaleConnectionIssue = null;
    scaleDevice = scaleDevice.copyWith(online: false);
    notifyListeners();
  }

  /// Stops using the scale over the internet and lets another phone link to it.
  Future<void> unlinkScale() async {
    final link = apiService.cloudScale;
    if (link == null) return;
    apiService.cloudScale = null;
    await link.close();
    await scaleCloud.release(link.claim.scaleId);
    scaleDevice = scaleDevice.copyWith(online: false);
    notifyListeners();
    unawaited(checkServer());
  }

  /// At launch: reopens the scale this phone still holds.
  Future<void> _restoreLinkedScale() async {
    if (!scaleCloud.available || account.isDemo) return;
    try {
      final claim = await scaleCloud.myClaim();
      if (claim != null && apiService.cloudScale == null) await _openLink(claim);
    } catch (_) {
      // Offline at launch: the scale's address still works on the same Wi-Fi.
    }
  }

  /// The linked scale has gone quiet: either it is off, or another phone took it over.
  Future<void> _checkStillLinked() async {
    final link = apiService.cloudScale;
    if (link == null || _checkingLink) return;
    _checkingLink = true;
    try {
      final claim = await scaleCloud.myClaim();
      if (apiService.cloudScale != link) return;
      if (claim == null || claim.session != link.claim.session) {
        apiService.cloudScale = null;
        await link.close();
        scaleTakenByAnotherPhone = claim == null;
        scaleConnectionIssue = 'This phone is no longer linked to the scale. Scan its code to link again.';
        if (claim != null) await _openLink(claim);
        notifyListeners();
      }
    } catch (_) {
      // Could not find out; the scale may just be off. Ask again later.
    } finally {
      _checkingLink = false;
    }
  }

  /// The signed-in account, or null when the person uses Miqdar without one.
  CloudAccount? cloudAccount;

  /// Signs in with Apple and starts the app with the name Apple gave. Null when cancelled;
  /// throws [AccountException] when it fails.
  Future<CloudAccount?> signInWithApple() async {
    final signedIn = await accounts.signInWithApple();
    if (signedIn == null) return null;
    cloudAccount = signedIn;
    signIn(email: signedIn.email ?? '', displayName: signedIn.name);
    return signedIn;
  }

  /// Signs out of the account on this phone. The diary stays.
  Future<void> signOutOfAccount() async {
    await accounts.signOut();
    cloudAccount = null;
    notifyListeners();
  }

  /// Deletes the account on the server. The diary on this phone stays until Delete All My Data.
  Future<void> deleteCloudAccount() async {
    await accounts.deleteAccount();
    cloudAccount = null;
    notifyListeners();
  }

  /// Apple Health (Health Connect on Android); used only while [healthSyncOn].
  final HealthSync healthSync;

  /// Looks for a product barcode in each scale photo before asking Gemini.
  final BarcodeReader barcodeReader;

  final ReminderScheduler reminderScheduler;
  final LocalDatabase localDatabase;
  final ApiService apiService;
  final AlertService alertService;

  // Localization & Appearance
  Locale locale = const Locale('en');
  ThemeMode themeMode = ThemeMode.light;
  bool forceMobileFrameOnDesktop = false;

  bool get isAr => locale.languageCode == 'ar';
  bool get isDark => themeMode == ThemeMode.dark;

  void toggleLocale() {
    locale = isAr ? const Locale('en') : const Locale('ar');
    apiService.gemini.noteInArabic = isAr;
    _remember('locale', locale.languageCode);
    notifyListeners();
    unawaited(refreshRecommendations());
  }

  void setLocale(Locale value) {
    if (locale == value) return;
    locale = value;
    apiService.gemini.noteInArabic = isAr;
    _remember('locale', locale.languageCode);
    if (reminderSettings.enabled) unawaited(_applyReminders().catchError((Object _) {}));
    notifyListeners();
    unawaited(refreshRecommendations());
  }

  void toggleThemeMode() {
    themeMode = isDark ? ThemeMode.light : ThemeMode.dark;
    _remember('theme', isDark ? 'dark' : 'light');
    notifyListeners();
  }

  void toggleViewportFrame() {
    forceMobileFrameOnDesktop = !forceMobileFrameOnDesktop;
    notifyListeners();
  }

  // Showcase scenarios
  /// The scenario this app was started in, or null for the real diary. A scenario keeps its own
  /// database file; the app host (main.dart) sets this and [switchShowcase].
  Showcase? showcase;

  /// Starts the app again from the splash in [Showcase], or in the real diary for null.
  Future<void> Function(Showcase? showcase)? switchShowcase;

  bool get inShowcase => showcase != null;

  /// What a new scenario keeps from this app: language, look and the scale.
  ShowcaseCarryOver get showcaseCarryOver => ShowcaseCarryOver(
        locale: locale.languageCode,
        dark: isDark,
        apiBaseUrl: apiService.baseUrl,
        lastCaptureEvent: _lastSeenCaptureEventId,
      );

  /// Stops polling the scale before this app's database is closed for another.
  void suspend() => _liveScaleTimer?.cancel();

  // Account & Session
  UserAccount account = const UserAccount();

  /// True once the user has been through the welcome screen, so it only appears once.
  bool onboarded = false;

  /// The answers behind the calculated goal. Stays on this phone and never goes to Gemini.
  BodyProfile? bodyProfile;

  /// The user tapped Skip in Getting Started. Home then offers to set the goal later.
  bool bodyProfileSkipped = false;

  /// Home shows "Set your daily goal" until the profile is done.
  bool get offersGettingStarted => !account.isDemo && bodyProfile == null && bodyProfileSkipped;

  /// Apple Health can fill in Getting Started: not in the demo or a Showcase Scenario.
  bool get canFillFromHealth => !account.isDemo && !inShowcase;

  /// Turns Apple Health on and reads what it knows about the person. Null if they refused.
  Future<HealthBodyBasics?> fillFromHealth() async {
    if (!canFillFromHealth || !await setHealthSync(true)) return null;
    return healthSync.readBodyBasics();
  }

  /// A brand new user with no goals of their own to keep, even if they left and came back.
  bool bodyProfileIsFirstRun = false;

  bool get needsBodyProfile => !account.isDemo && bodyProfile == null && !bodyProfileSkipped;

  /// Saves the answers only. Goals change separately, when the user accepts them.
  Future<void> saveBodyProfile(BodyProfile value) async {
    if (account.isDemo) return;
    bodyProfile = value;
    bodyProfileIsFirstRun = false;
    _remember('body_profile_first_run', '0');
    await localDatabase.saveBodyProfile(value);
    // The log's newest entry is the current weight, so a change here belongs in it too.
    if (weightEntries.isNotEmpty && weightEntries.last.weightKg != value.weightKg) {
      await saveWeightEntry(measuredOn: DateTime.now(), weightKg: value.weightKg);
    }
    notifyListeners();
  }

  void skipBodyProfile() {
    bodyProfileSkipped = true;
    _remember('body_profile_skipped', '1');
    notifyListeners();
  }

  void _remember(String key, String value) {
    unawaited(localDatabase.saveSetting(key, value).catchError((Object _) {}));
  }

  void signIn({required String email, String? displayName, bool isDemo = false}) {
    final cleanEmail = email.trim();
    final name = (displayName != null && displayName.trim().isNotEmpty)
        ? displayName.trim()
        : account.displayName;
    account = account.copyWith(
      email: cleanEmail,
      displayName: name,
      displayNameAr: isDemo ? 'حساب تجريبي' : account.displayNameAr,
      isDemo: isDemo,
      authenticated: true,
    );
    if (isDemo) {
      // Sample meals stay in memory and never mix with a real diary.
      meals = localDatabase.demoHistory();
      weightEntries = localDatabase.demoWeights();
      unawaited(_loadDemoPhotos());
    } else {
      if (!onboarded) {
        bodyProfileIsFirstRun = true;
        _remember('body_profile_first_run', '1');
      }
      onboarded = true;
      _remember('onboarded', '1');
      _rememberAccount();
    }
    notifyListeners();
  }

  void updateAccountProfile({
    String? displayName,
    String? displayNameAr,
    String? email,
  }) {
    account = account.copyWith(
      displayName: displayName,
      displayNameAr: displayNameAr,
      email: email,
    );
    if (!account.isDemo) _rememberAccount();
    notifyListeners();
  }

  /// Leaves the sample workspace and drops everything done inside it.
  Future<void> exitDemo() async {
    lastRecognition = null;
    projectedAlerts = [];
    _sessionPhotos.clear();
    _photoCache.clear();
    account = const UserAccount();
    goals = await localDatabase.loadGoals();
    await _reloadMeals();
    notifyListeners();
  }

  /// Deletes everything stored on this phone and returns the app to its first launch.
  Future<void> deleteAllData() async {
    await localDatabase.deleteAllData();
    lastRecognition = null;
    projectedAlerts = [];
    _lastDeletedMeal = null;
    _lastDeletedPhoto = null;
    _sessionPhotos.clear();
    _photoCache.clear();
    account = const UserAccount();
    onboarded = false;
    bodyProfile = null;
    bodyProfileSkipped = false;
    bodyProfileIsFirstRun = false;
    weightEntries = [];
    waterEntries = [];
    waterGoalSetMl = null;
    adaptiveAnsweredAt = null;
    healthSyncOn = false;
    glucoseReadings = [];
    glucoseUnit = GlucoseUnit.mgdl;
    goalBasisWeightKg = null;
    if (reminderSettings.enabled) {
      reminderSettings = const ReminderSettings();
      unawaited(_applyReminders().catchError((Object _) {}));
    }
    reminderSettings = const ReminderSettings();
    diabetes = const DiabetesSettings();
    ramadanPeriods = [];
    answeredRamadanPrompts = {};
    selectedDate = today;
    meals = [];
    alerts = [];
    goals = await localDatabase.loadGoals();
    healthProfile = await localDatabase.loadHealthProfile();
    notifyListeners();
    unawaited(refreshRecommendations());
  }

  void _rememberAccount() {
    _remember('account_name', account.displayName);
    _remember('account_name_ar', account.displayNameAr);
    _remember('account_email', account.email);
  }

  Future<void> _reloadMeals() async {
    try {
      meals = await localDatabase.loadMeals(days: _diaryDays);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> restorePreferences() async {
    if (await localDatabase.getSetting('locale') == 'ar') locale = const Locale('ar');
    apiService.gemini.noteInArabic = isAr;
    if (await localDatabase.getSetting('theme') == 'dark') themeMode = ThemeMode.dark;
    onboarded = await localDatabase.getSetting('onboarded') == '1';
    bodyProfileSkipped = await localDatabase.getSetting('body_profile_skipped') == '1';
    bodyProfileIsFirstRun = await localDatabase.getSetting('body_profile_first_run') == '1';
    bodyProfile = await localDatabase.loadBodyProfile();
    weightEntries = await localDatabase.loadBodyWeights();
    waterEntries = await localDatabase.loadWater();
    adaptiveAnsweredAt = DateTime.tryParse(await localDatabase.getSetting('adaptive_answered_at') ?? '');
    healthSyncOn = await localDatabase.getSetting('health_sync') == '1';
    autoAddOn = await localDatabase.getSetting('auto_add') != '0';
    if (healthSyncOn) unawaited(syncFromHealth().catchError((Object _) {}));
    glucoseReadings = await localDatabase.loadGlucose();
    glucoseUnit = await localDatabase.getSetting('glucose_unit') == 'mmol' ? GlucoseUnit.mmol : GlucoseUnit.mgdl;
    waterGoalSetMl = double.tryParse(await localDatabase.getSetting('water_goal_ml') ?? '');
    goalBasisWeightKg = double.tryParse(await localDatabase.getSetting('goal_weight_kg') ?? '');
    reminderSettings = ReminderSettings.decode(await localDatabase.getSetting('reminders'));
    diabetes = _decodeDiabetes(await localDatabase.getSetting('diabetes'));
    ramadanPeriods = _decodeRamadan(await localDatabase.getSetting('ramadan_periods'));
    answeredRamadanPrompts =
        (await localDatabase.getSetting('ramadan_prompts') ?? '').split(',').where((k) => k.isNotEmpty).toSet();
    selectedDate = today;
    _lastSeenCaptureEventId = await localDatabase.getSetting('last_capture_event');
    final name = await localDatabase.getSetting('account_name');
    if (name != null && name.isNotEmpty) {
      account = account.copyWith(
        displayName: name,
        displayNameAr: await localDatabase.getSetting('account_name_ar'),
        email: await localDatabase.getSetting('account_email'),
      );
    }
  }

  // Domain State
  static const _diaryDays = 365;
  NutritionGoals goals = LocalDatabase.defaultGoals;
  List<MealEntry> meals = [];
  List<HealthAlert> alerts = [];
  HealthProfile healthProfile = const HealthProfile();
  List<MealSuggestion> mealSuggestions = [];
  String recommendationDisclaimer = '';
  String connectionStatus = 'Checking server…';
  String? activeModelName;
  String? activeProviderName;
  bool recommendationsOffline = false;
  RecognitionResult? lastRecognition;
  List<HealthAlert> projectedAlerts = [];

  // Per-operation busy flags (ARCH-03)
  bool busy = false;
  bool recommendationsBusy = false;
  bool taringScale = false;

  // Selected diary/dashboard date (NAV-01)
  DateTime selectedDate = DateTime.now();

  // Hardware & Scale State
  ScaleDeviceState scaleDevice = const ScaleDeviceState(
    lastSeen: null,
  );

  // Undoable deletion buffer (UI-02, LOG-05)
  MealEntry? _lastDeletedMeal;
  Uint8List? _lastDeletedPhoto;

  // Meal photos taken in the demo workspace are never written to disk.
  final Map<String, Uint8List> _sessionPhotos = {};
  final Map<String, Uint8List?> _photoCache = {};
  static const _photoCacheSize = 60;

  /// Photos the app already ships with, shown on the sample meals that match them. Foods
  /// with no photo here keep the plain letter, as a real meal without a photo does.
  static const _demoPhotoAssets = {
    'food_chicken_kabsa': 'assets/demo/kabsa.jpg',
    'food_jareesh': 'assets/demo/jareesh.jpeg',
    'food_hummus_prepared': 'assets/welcome/hummus.jpg',
    'food_chicken_breast_roasted': 'assets/welcome/grilled-chicken.jpg',
  };

  Future<void> _loadDemoPhotos() async {
    final byFood = <String, Uint8List>{};
    for (final entry in _demoPhotoAssets.entries) {
      try {
        byFood[entry.key] = (await rootBundle.load(entry.value)).buffer.asUint8List();
      } catch (_) {
        // A missing sample photo leaves that sample meal without one.
      }
    }
    if (!account.isDemo) return;
    for (final meal in meals) {
      final bytes = byFood[meal.foodId];
      if (bytes != null) _sessionPhotos[meal.id] = bytes;
    }
    notifyListeners();
  }

  /// A meal's photo if it is already in memory, so a screen can show it on its first frame.
  Uint8List? cachedMealPhoto(String mealId) => _sessionPhotos[mealId] ?? _photoCache[mealId];

  Future<Uint8List?> mealPhoto(String mealId) async {
    if (_sessionPhotos.containsKey(mealId)) return _sessionPhotos[mealId];
    if (_photoCache.containsKey(mealId)) return _photoCache[mealId];
    final bytes = await localDatabase.loadMealPhoto(mealId).catchError((Object _) => null);
    if (_photoCache.length >= _photoCacheSize) _photoCache.clear();
    _photoCache[mealId] = bytes;
    return bytes;
  }

  int get unreadAlertsCount =>
      alerts.where((a) => !a.read && !a.acknowledged && !a.superseded).length;

  bool get isApiOnline => connectionStatus.startsWith('API online');

  Timer? _liveScaleTimer;

  void _startLiveScaleSyncTimer() {
    _liveScaleTimer?.cancel();
    _liveScaleTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (scaleDevice.paired) {
        unawaited(syncScaleLive());
      }
    });
  }

  Future<void> initialize() async {
    await initializeDateFormatting();
    // Dates use the same digits as every other number in the app.
    DateFormat.useNativeDigitsByDefaultFor('ar', false);
    await localDatabase.initialize();
    await restorePreferences();
    cloudAccount = accounts.current;
    final savedUrl = await localDatabase.getSetting('api_base_url');
    // A URL passed with --dart-define=MIQDAR_API_URL wins over the one saved last time.
    const launchUrl = String.fromEnvironment('MIQDAR_API_URL');
    if (launchUrl.isEmpty && savedUrl != null && savedUrl.trim().isNotEmpty) {
      apiService.updateBaseUrl(savedUrl.trim());
    }
    goals = await localDatabase.loadGoals();
    healthProfile = await localDatabase.loadHealthProfile();
    meals = await localDatabase.loadMeals(days: _diaryDays);
    alerts = await localDatabase.loadAlerts();
    scaleDevice = scaleDevice.copyWith(lastSeen: DateTime.now());
    notifyListeners();
    if (reminderSettings.enabled) unawaited(_applyReminders().catchError((Object _) {}));
    apiService.gemini.warmUp();
    unawaited(_initializeNetworkFeatures());
    _startLiveScaleSyncTimer();
  }

  Future<void> _initializeNetworkFeatures() async {
    await _restoreLinkedScale();
    await checkServer();
    await syncScaleLive();
    await refreshRecommendations();
  }

  Future<void> checkServer() async {
    try {
      final status = await apiService.health();
      final recognition = status['recognition'] as Map<String, dynamic>? ?? {};
      final provider = recognition['provider'] as String? ?? 'unknown';
      final model = recognition['model'] as String?;
      activeProviderName = provider;
      activeModelName = model;
      connectionStatus = model == null ? 'API online • $provider' : 'API online • $model';

      if (status['scale'] is Map<String, dynamic>) {
        final scaleInfo = status['scale'] as Map<String, dynamic>;
        final w = (scaleInfo['live_weight_g'] as num?)?.toDouble() ?? scaleDevice.liveWeightG;
        final stable = scaleInfo['is_stable'] as bool? ?? true;
        scaleDevice = scaleDevice.copyWith(
          liveWeightG: w,
          isStable: stable,
          online: true,
          lastSeen: DateTime.now(),
        );
      }
    } catch (_) {
      connectionStatus = 'Offline demo mode';
      scaleDevice = scaleDevice.copyWith(online: false);
    }
    notifyListeners();
  }

  void setApiBaseUrl(String newUrl) {
    final cleaned = newUrl.trim();
    apiService.updateBaseUrl(cleaned);
    _scaleFailures = 0;
    scaleConnectionIssue = null;
    unawaited(localDatabase.saveSetting('api_base_url', cleaned));
    unawaited(checkServer().then((_) => syncScaleLive()));
    notifyListeners();
  }

  /// Saves the scale's address and reports whether the scale actually answered there.
  Future<bool> connectToScale(String address) async {
    final cleaned = normalizeScaleAddress(address);
    apiService.updateBaseUrl(cleaned);
    _scaleFailures = 0;
    scaleConnectionIssue = null;
    scaleDevice = scaleDevice.copyWith(online: false);
    notifyListeners();
    unawaited(localDatabase.saveSetting('api_base_url', cleaned));
    await checkServer();
    // A poll to the old address may still be finishing, so give this one a few tries.
    for (var attempt = 0; attempt < 3; attempt++) {
      await syncScaleLive();
      if (scaleDevice.online) break;
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    return scaleDevice.online;
  }

  @override
  void dispose() {
    _liveScaleTimer?.cancel();
    final link = apiService.cloudScale;
    apiService.cloudScale = null;
    unawaited(link?.close());
    super.dispose();
  }

  void setSelectedDate(DateTime date) {
    selectedDate = DateTime(date.year, date.month, date.day);
    notifyListeners();
  }

  /// The diary day a moment belongs to: its local calendar date. While Ramadan mode was on, the day
  /// runs from noon to noon, so an iftar and the suhoor after it fall on one day.
  DateTime diaryDayOf(DateTime moment) {
    final local = moment.toLocal();
    final date = DateTime(local.year, local.month, local.day);
    // A morning meal joins the night before only if the mode was already on by that midnight, so a
    // meal soon after switching on never moves into a day that ran midnight to midnight.
    if (local.hour < 12 && _inRamadanPeriod(moment, onBy: date)) return DateTime(date.year, date.month, date.day - 1);
    return date;
  }

  DateTime get today => diaryDayOf(DateTime.now());

  bool isToday(DateTime day) => DateTime(day.year, day.month, day.day) == today;

  // Ramadan mode
  /// When Ramadan mode was on: start and end, with no end while it is on. Earlier days keep midnight.
  List<({DateTime start, DateTime? end})> ramadanPeriods = [];

  bool get ramadanMode => ramadanPeriods.isNotEmpty && ramadanPeriods.last.end == null;

  bool _inRamadanPeriod(DateTime moment, {required DateTime onBy}) => ramadanPeriods.any((p) =>
      p.start.isBefore(onBy) && (p.end == null || moment.isBefore(p.end!)));

  static List<({DateTime start, DateTime? end})> _decodeRamadan(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      return [
        for (final item in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
          (
            start: DateTime.parse(item['start'] as String),
            end: item['end'] == null ? null : DateTime.parse(item['end'] as String),
          ),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> setRamadanMode(bool on) async {
    if (on == ramadanMode) return;
    final now = DateTime.now();
    if (on) {
      ramadanPeriods = [...ramadanPeriods, (start: now, end: null)];
    } else {
      ramadanPeriods = [...ramadanPeriods.sublist(0, ramadanPeriods.length - 1), (start: ramadanPeriods.last.start, end: now)];
    }
    selectedDate = today;
    notifyListeners();
    if (!account.isDemo) {
      await localDatabase.saveSetting(
        'ramadan_periods',
        jsonEncode([
          for (final p in ramadanPeriods) {'start': p.start.toUtc().toIso8601String(), 'end': p.end?.toUtc().toIso8601String()},
        ]),
      );
      if (reminderSettings.enabled) await _applyReminders().catchError((Object _) {});
    }
  }

  /// Suggestions to turn Ramadan mode on or off that were answered, so each is shown once.
  Set<String> answeredRamadanPrompts = {};

  RamadanPrompt? get ramadanPrompt => account.isDemo
      ? null
      : ramadanPromptFor(DateTime.now(), modeOn: ramadanMode, dismissed: answeredRamadanPrompts);

  /// Answers the suggestion: [accept] switches the mode as suggested; either way it is not shown again.
  Future<void> answerRamadanPrompt(RamadanPrompt prompt, {required bool accept}) async {
    answeredRamadanPrompts = {...answeredRamadanPrompts, prompt.key};
    if (!account.isDemo) _remember('ramadan_prompts', answeredRamadanPrompts.join(','));
    if (accept) {
      await setRamadanMode(prompt.kind == RamadanPromptKind.turnOn);
    } else {
      notifyListeners();
    }
  }

  /// The meal types to choose from. Ramadan has Iftar, Suhoor and Snack.
  List<String> get mealTypes => ramadanMode ? const ['Iftar', 'Suhoor', 'Snack'] : const ['Breakfast', 'Lunch', 'Dinner', 'Snack'];

  /// The meal type picked for a meal logged at [time].
  String mealTypeFor(DateTime time) {
    if (!ramadanMode) return defaultMealType(time);
    return time.toLocal().hour >= 12 ? 'Iftar' : 'Suhoor';
  }

  static bool isSameLocalDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  List<MealEntry> mealsForDate(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return meals.where((meal) => diaryDayOf(meal.eatenAt) == day).toList();
  }

  NutritionValues totalsForDate(DateTime date) =>
      mealsForDate(date).fold(NutritionValues.zero(), (total, meal) => total + meal.nutrients);

  NutritionValues get todayTotals => totalsForDate(today);

  /// Who the person is, for the red warnings and bars: diabetes mode, weight goal and carb numbers.
  AlertContext alertContextFor(String? mealType) => AlertContext(
        hasDiabetes: diabetes.hasDiabetes,
        weightGoal: bodyProfile?.goal,
        mealCarbLimitG: mealType == null ? null : diabetes.carbTargetFor(mealType),
        dayCarbLimitG: diabetes.dayCarbLimit(mainMeals: ramadanMode ? 2 : 3),
      );

  NutritionValues get selectedDateTotals => totalsForDate(selectedDate);

  // Scale & Measurement Operations (Section 8)
  Future<bool> tareScale() async {
    if (!scaleDevice.paired || !scaleDevice.online) return false;
    taringScale = true;
    scaleDevice = scaleDevice.copyWith(isStable: false, clearLockedWeight: true);
    notifyListeners();
    final ok = await apiService.remoteScaleTare();
    if (ok) {
      _autoAddPaused = null;
      scaleDevice = scaleDevice.copyWith(
        liveWeightG: 0.0,
        clearLockedWeight: true,
        isStable: true,
        lastSeen: DateTime.now(),
      );
    }
    taringScale = false;
    notifyListeners();
    return ok;
  }

  /// A capture older than this when first seen is history, not something to pop up.
  static const _staleCaptureAgeS = 300;

  /// One missed poll is normal over a tunnel; only a run of them means offline.
  static const _offlineAfterFailures = 3;

  String? _lastSeenCaptureEventId;
  RecognitionResult? latestExternalScaleCapture;
  ScaleCaptureFailure? latestScaleCaptureFailure;
  PendingScaleCapture? pendingScaleCapture;

  /// Note typed for the AI ("no sauce"), used by the next capture from any button.
  String aiNote = '';
  String? scaleConnectionIssue;
  String? _analyzingEventId;
  bool _answeringScaleSave = false;
  ({String eventId, String food, double kcal})? _savedFromScale;

  /// A capture was cancelled on the scale, so its Analyzing or Review screen must close.
  bool closeScaleScreens = false;

  /// Set while Review Meal is open, so a save from the scale keeps the meal type and note chosen there.
  Future<void> Function()? reviewSaveHandler;
  bool _scalePollInFlight = false;
  int _scaleFailures = 0;

  void clearExternalScaleCapture() {
    latestExternalScaleCapture = null;
  }

  bool get analyzingScalePhoto => _analyzingEventId != null;

  /// True from the moment a capture starts until its result is ready.
  bool get scaleWorking => busy || scaleDevice.isCapturing || analyzingScalePhoto;

  void clearPendingScaleCapture() {
    pendingScaleCapture = null;
  }

  void clearScaleCaptureFailure() {
    latestScaleCaptureFailure = null;
  }

  Future<void> syncScaleLive() async {
    if (!scaleDevice.paired || _scalePollInFlight) return;
    _scalePollInFlight = true;
    try {
      final data = await apiService.getScaleLive();
      if (data.containsKey('live_weight_g')) {
        final previous = scaleDevice;
        final wasOffline = !previous.online;
        scaleDevice = previous.copyWith(
          liveWeightG: (data['live_weight_g'] as num).toDouble(),
          isStable: data['is_stable'] as bool? ?? true,
          online: true,
          lastSeen: DateTime.now(),
          simulated: data['mode'] == 'simulated',
          autoCapture: data['auto_capture'] as bool? ?? false,
          captureState: data['capture_state'] as String? ?? 'idle',
          sensorError: data['sensor_error'] as String?,
          clearSensorError: data['sensor_error'] == null,
        );
        _scaleFailures = 0;
        final hadIssue = scaleConnectionIssue != null;
        scaleConnectionIssue = null;
        if (!isApiOnline) {
          connectionStatus = 'API online • Live Scale';
        }
        if (wasOffline) unawaited(checkServer());

        if (scaleDevice.captureState != 'idle') apiService.gemini.warmUp();
        final bootId = data['boot_id'] as String?;
        final restarted = _scaleBootId != null && bootId != null && bootId != _scaleBootId;
        if (bootId != null) _scaleBootId = bootId;
        if (restarted && scalePlate != null && scalePlate!.isOpen && data['plate'] == null) {
          plateLostToRestart = true;
        }
        final plateChanged = await _followPlate(data['plate'] as Map<String, dynamic>?);
        await _followCancelRequest(data['cancel_request'] as String?);
        final newCapture = await _followLatestCapture(data['latest_capture']);
        await _followSaveRequest(data['save_request'] as String?);
        final wasCounting = _autoAddHeldSince != null;
        _watchAdditions();
        if (wasCounting || _autoAddHeldSince != null ||
            newCapture ||
            plateChanged ||
            wasOffline ||
            hadIssue ||
            previous.liveWeightG != scaleDevice.liveWeightG ||
            previous.isStable != scaleDevice.isStable ||
            previous.simulated != scaleDevice.simulated ||
            previous.captureState != scaleDevice.captureState ||
            previous.sensorError != scaleDevice.sensorError) {
          notifyListeners();
        }
      }
    } catch (error) {
      _scaleFailures++;
      scaleConnectionIssue = error is ApiException
          ? error.message
          : 'Scale not found. Check that it is on and on the same network.';
      // Over the internet, a scale gone quiet for a few seconds may have been taken by another phone.
      if (apiService.linkedThroughCloud && _scaleFailures % 6 == 0) unawaited(_checkStillLinked());
      if (scaleDevice.online && _scaleFailures >= _offlineAfterFailures) {
        scaleDevice = scaleDevice.copyWith(online: false, captureState: 'idle');
        connectionStatus = 'Server unreachable';
      }
      notifyListeners();
    } finally {
      _scalePollInFlight = false;
    }
  }

  // Automatic additions on Add Meal
  /// Each food must add at least this much to count as a new food (the specification's 20 g).
  static const autoAddMinG = 20.0;

  /// How long a new weight must rest before it is weighed and photographed.
  static const autoAddSettle = Duration(seconds: 5);
  static const _autoAddToleranceG = 2.0;

  /// The time, replaceable in tests.
  DateTime Function() clock = DateTime.now;

  /// Add Meal's switch, on unless the user turned it off.
  bool autoAddOn = true;
  final Set<Object> _autoAddWatchers = {};
  bool get _autoAddWatching => _autoAddWatchers.isNotEmpty;
  bool _autoAdding = false;
  double? _autoAddHeldG;
  DateTime? _autoAddHeldSince;

  /// Where detection stopped, so food still on the scale is not counted twice: after Done, Cancel or
  /// a capture it waits for the plate to be cleared or zeroed; after Undo, for the weight to change.
  ({double grams, bool untilCleared})? _autoAddPaused;

  /// Each Add Meal says when it is on screen; the scale is watched while any one is. There can be two:
  /// the hidden tab and one opened on top of another screen.
  void setAutoAddWatching(bool on, {Object owner = 'default'}) {
    final before = _autoAddWatching;
    on ? _autoAddWatchers.add(owner) : _autoAddWatchers.remove(owner);
    if (before != _autoAddWatching) _resetAutoAddHold();
  }

  Future<void> setAutoAdd(bool on) async {
    autoAddOn = on;
    _resetAutoAddHold();
    notifyListeners();
    await localDatabase.saveSetting('auto_add', on ? '1' : '0').catchError((Object _) {});
  }

  bool get autoAddWaitingForClear => _autoAddPaused?.untilCleared == true;

  /// 0 to 1 while a new food rests on the plate, or null when nothing is about to be recorded.
  double? get autoAddProgress {
    final since = _autoAddHeldSince;
    if (since == null || !autoAddOn || !_autoAddWatching) return null;
    final ms = clock().difference(since).inMilliseconds / autoAddSettle.inMilliseconds;
    return ms.clamp(0.0, 1.0).toDouble();
  }

  bool get autoAddRecording => _autoAdding;

  void _resetAutoAddHold() {
    _autoAddHeldG = null;
    _autoAddHeldSince = null;
  }

  void _pauseAutoAdd({required bool untilCleared}) {
    _autoAddPaused = (grams: scaleDevice.liveWeightG, untilCleared: untilCleared);
    _resetAutoAddHold();
  }

  /// Runs after every poll of the scale. Records a food once its weight has rested for [autoAddSettle].
  void _watchAdditions() {
    if (!autoAddOn || !_autoAddWatching || !scaleDevice.online || scaleDevice.sensorError != null) {
      _resetAutoAddHold();
      return;
    }
    final grams = scaleDevice.liveWeightG;
    // Food is going on: open the connection to Gemini now, so Done does not wait for one.
    if (grams >= 5) apiService.gemini.warmUp();
    final paused = _autoAddPaused;
    if (paused != null) {
      final cleared = grams < 5;
      final moved = !paused.untilCleared && (grams - paused.grams).abs() > _autoAddToleranceG + 1;
      if (!cleared && !moved) return;
      _autoAddPaused = null;
    }
    final plate = scalePlate;
    if (_autoAdding ||
        plateBusy ||
        scaleWorking ||
        taringScale ||
        latestExternalScaleCapture != null ||
        (plate != null && plate.finished)) {
      _resetAutoAddHold();
      return;
    }
    final base = plate == null || plate.steps.isEmpty ? 0.0 : plate.steps.last.readingG;
    if (grams - base < autoAddMinG) {
      _resetAutoAddHold();
      return;
    }
    final held = _autoAddHeldG;
    if (held == null || (grams - held).abs() > _autoAddToleranceG || !scaleDevice.isStable) {
      _autoAddHeldG = grams;
      _autoAddHeldSince = scaleDevice.isStable ? clock() : null;
      if (!scaleDevice.isStable) _autoAddHeldG = null;
      return;
    }
    if (clock().difference(_autoAddHeldSince!) < autoAddSettle) return;
    _resetAutoAddHold();
    unawaited(_autoAddStep());
  }

  Future<void> _autoAddStep() async {
    _autoAdding = true;
    notifyListeners();
    try {
      await plateAction('add');
      unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
    } on RecognitionException catch (error) {
      // A hand on the plate or a busy scale: the watcher simply tries again once it rests.
      if (error.code == 'PLATE_WEIGHT_DROPPED') _pauseAutoAdd(untilCleared: false);
      if (error.code == 'PLATE_OPEN') _pauseAutoAdd(untilCleared: true);
    } catch (_) {
    } finally {
      _autoAdding = false;
      notifyListeners();
    }
  }

  /// The plate being built on the scale, from either screen.
  ScalePlate? scalePlate;
  bool plateBusy = false;
  final Map<String, Uint8List> _platePhotos = {};
  String? _takenPlateId;
  String? _scaleBootId;

  /// The scale restarted during a plate. It keeps plates in memory, so that plate is gone.
  bool plateLostToRestart = false;

  void dismissPlateLost() {
    plateLostToRestart = false;
    notifyListeners();
  }

  /// Step photos for the rows on Review. Only the last photo is kept with the saved meal.
  Map<String, Uint8List> plateItemPhotos = {};

  Uint8List? platePhoto(ScalePlateStep step) {
    final plate = scalePlate;
    return plate == null ? null : _platePhotos[step.photoKey(plate.plateId)];
  }

  /// add, finish, undo or cancel. Throws [RecognitionException] when the scale refuses.
  Future<void> plateAction(String action) async {
    plateBusy = true;
    notifyListeners();
    try {
      await _followPlate(await apiService.plateAction(action));
      if (action == 'finish' || action == 'cancel') _pauseAutoAdd(untilCleared: true);
      if (action == 'undo') _pauseAutoAdd(untilCleared: false);
    } finally {
      plateBusy = false;
      notifyListeners();
    }
  }

  /// Keeps the phone's copy in step with the scale, and picks up a finished plate.
  Future<bool> _followPlate(Map<String, dynamic>? json) async {
    final plate = json == null ? null : ScalePlate.fromJson(json);
    final changed = plate?.plateId != scalePlate?.plateId ||
        plate?.finished != scalePlate?.finished ||
        plate?.steps.length != scalePlate?.steps.length ||
        plate?.totalG != scalePlate?.totalG;
    scalePlate = plate;
    if (plate == null) return changed;

    var fetched = false;
    for (final step in plate.steps) {
      final key = step.photoKey(plate.plateId);
      if (_platePhotos.containsKey(key)) continue;
      try {
        _platePhotos[key] = await apiService.getPlatePhoto(step.index);
        fetched = true;
      } catch (_) {
        return changed || fetched; // tried again on the next poll
      }
    }
    if (plate.finished && plate.plateId != _takenPlateId) {
      _takenPlateId = plate.plateId;
      final taken = TakenPlate(
        plateId: plate.plateId,
        steps: [
          for (final step in plate.steps)
            PlatePhoto(photo: _platePhotos[step.photoKey(plate.plateId)]!, grams: step.grams),
        ],
        note: aiNote.trim(),
      );
      aiNote = '';
      _platePhotos.clear();
      scalePlate = null;
      _pauseAutoAdd(untilCleared: true);
      unawaited(apiService.plateAction('cancel').catchError((Object _) => null)); // the phone holds it now
      unawaited(_analyzePlate(taken));
      return true;
    }
    return changed || fetched;
  }

  void _rememberPlatePhotos(TakenPlate plate, RecognitionResult result) {
    plateItemPhotos = {
      for (var i = 0; i < result.plateItems.length && i < plate.steps.length; i++)
        result.plateItems[i].id: plate.steps[i].photo,
    };
  }

  Future<void> _analyzePlate(TakenPlate plate) async {
    _analyzingEventId = plate.plateId;
    pendingScaleCapture = PendingScaleCapture(imageBytes: plate.steps.last.photo, weightG: plate.totalG);
    notifyListeners();
    try {
      final RecognitionResult result;
      if (plate.steps.length == 1) {
        // One food: the single-food analysis, with its barcode check and piece count.
        final step = plate.steps.single;
        result = await _identifyScalePhoto(
          step.photo,
          step.grams,
          hint: plate.note.isEmpty ? null : plate.note,
          eventId: plate.plateId,
        );
      } else {
        result = await apiService.gemini.analyzePlate(
          steps: plate.steps,
          eventId: plate.plateId,
          hint: plate.note.isEmpty ? null : plate.note,
        );
      }
      if (_analyzingEventId != plate.plateId) return;
      if (result.isPlate) _rememberPlatePhotos(plate, result);
      await _acceptScaleCapture(result);
    } on RecognitionException catch (error) {
      if (_analyzingEventId != plate.plateId) return;
      latestScaleCaptureFailure = ScaleCaptureFailure(
        error: error,
        imageBytes: plate.steps.last.photo,
        weightG: plate.totalG,
        plate: plate,
      );
    } finally {
      if (_analyzingEventId == plate.plateId) _analyzingEventId = null;
      notifyListeners();
    }
  }

  /// Gemini could not help, so the user names each food. The weighing is kept.
  Future<void> openPlateForNaming(TakenPlate plate) async {
    final result = RecognitionResult.forPlate(
      eventId: plate.plateId,
      items: [
        for (var i = 0; i < plate.steps.length; i++)
          MealItemEntry.unidentified(id: 'plate-item-${plate.plateId}-$i', weightG: plate.steps[i].grams),
      ],
      nameEn: '',
      nameAr: '',
      confidence: 0,
      provider: 'manual',
      imageBytes: plate.steps.last.photo,
    );
    _rememberPlatePhotos(plate, result);
    await _acceptScaleCapture(result);
    notifyListeners();
  }

  Future<RecognitionResult?> _replacePlateItems(List<MealItemEntry> items) async {
    final current = lastRecognition;
    if (current == null || items.isEmpty) return current;
    // A name nobody chose follows the foods; Gemini's name for the plate stays once it has one.
    final named = items.where((item) => !item.isUnidentified);
    final namedByHand = current.provider == 'manual';
    final applied = await _applyResult(RecognitionResult.forPlate(
      eventId: current.eventId,
      items: items,
      nameEn: namedByHand ? named.map((i) => i.nameEn).join(' + ') : current.plateNameEn,
      nameAr: namedByHand ? named.map((i) => i.nameAr).join(' + ') : current.plateNameAr,
      confidence: current.confidence,
      provider: current.provider,
      model: current.model,
      imageBytes: current.imageBytes,
    ));
    notifyListeners();
    return applied;
  }

  List<MealItemEntry> _platePatched(String itemId, MealItemEntry Function(MealItemEntry) patch) => [
        for (final item in lastRecognition?.plateItems ?? const <MealItemEntry>[])
          item.id == itemId ? patch(item) : item,
      ];

  Future<RecognitionResult?> removePlateItem(String itemId) => _replacePlateItems(
        (lastRecognition?.plateItems ?? const <MealItemEntry>[]).where((item) => item.id != itemId).toList(),
      );

  Future<RecognitionResult?> setPlateItemWeight(String itemId, double grams) => _replacePlateItems(
        _platePatched(itemId, (item) => item.withWeight(grams, newSource: PortionSource.manual)),
      );

  Future<RecognitionResult?> replacePlateItemFood(String itemId, FoodCatalogItem food) => _replacePlateItems(
        _platePatched(
          itemId,
          (item) => MealItemEntry(
            id: item.id,
            foodId: food.foodId,
            nameEn: food.nameEn,
            nameAr: food.nameAr,
            weightG: item.weightG,
            nutrients: food.per100g.forPortionGrams(item.weightG),
            basisPer100g: food.per100g,
            portionSource: item.portionSource,
            verificationStatus: food.verificationStatus,
            preparation: food.preparation,
          ),
        ),
      );

  /// The user types what a food really is. Gemini gives its values; the measured grams stay.
  Future<RecognitionResult?> namePlateItem(String itemId, String name) async {
    final items = lastRecognition?.plateItems ?? const <MealItemEntry>[];
    final item = items.where((i) => i.id == itemId).firstOrNull;
    if (item == null) return lastRecognition;
    final answer = await apiService.gemini.analyzeDescription(description: name, weightG: item.weightG);
    return _replacePlateItems(
      _platePatched(
        itemId,
        (old) => MealItemEntry(
          id: old.id,
          foodId: answer.foodId,
          nameEn: answer.nameEn,
          nameAr: answer.nameAr,
          weightG: old.weightG,
          nutrients: answer.resolvedBasisPer100g.forPortionGrams(old.weightG),
          basisPer100g: answer.resolvedBasisPer100g,
          portionSource: old.portionSource,
          verificationStatus: answer.verificationStatus,
        ),
      ),
    );
  }

  /// A meal logged away from the scale, from words, a photo or both. Gemini estimates the amount
  /// too, so it is marked as estimated. Throws [RecognitionException] if Gemini cannot help.
  Future<RecognitionResult> logEstimatedMeal({String description = '', Uint8List? photo}) async {
    final result = await apiService.gemini.analyzeDescription(description: description, photo: photo);
    activeProviderName = result.provider;
    activeModelName = result.model;
    final applied = await _applyResult(result);
    notifyListeners();
    return applied;
  }

  /// A packaged food from a photo of its nutrition label, read by Gemini. Grams come from the scale
  /// when something is on it, otherwise the label's serving.
  Future<RecognitionResult> readNutritionLabel(Uint8List photo) async {
    final live = scaleDevice.online && scaleDevice.liveWeightG >= 5 ? scaleDevice.liveWeightG : null;
    final result = await apiService.gemini.readLabel(photo: photo, weightG: live);
    activeProviderName = result.provider;
    activeModelName = result.model;
    final applied = await _applyResult(result);
    notifyListeners();
    return applied;
  }

  /// Recent foods for Search, newest first, one row per name. Repeating one uses its saved
  /// values and sends nothing to Gemini.
  List<MealEntry> get recentFoods {
    final seen = favouriteMeals.map((m) => m.nameEn.toLowerCase()).toSet();
    final sorted = [...meals]..sort((a, b) => b.eatenAt.compareTo(a.eatenAt));
    return sorted.where((meal) => seen.add(meal.nameEn.toLowerCase())).take(5).toList();
  }

  /// Starred meals for the top of Search, newest first, one row per name.
  List<MealEntry> get favouriteMeals {
    final seen = <String>{};
    final sorted = meals.where((m) => m.favourite).toList()..sort((a, b) => b.eatenAt.compareTo(a.eatenAt));
    return sorted.where((meal) => seen.add(meal.nameEn.toLowerCase())).toList();
  }

  /// Unstarring a food unstars every meal of that name, so it leaves the list.
  Future<void> setFavourite(MealEntry meal, bool on) async {
    if (on) return updateMeal(meal.copyWith(favourite: true));
    final name = meal.nameEn.toLowerCase();
    for (final m in meals.where((m) => m.favourite && m.nameEn.toLowerCase() == name).toList()) {
      await updateMeal(m.copyWith(favourite: false));
    }
  }

  /// A saved meal back on Review with its own values, so the portion can change before saving.
  Future<RecognitionResult> prepareRelog(MealEntry meal) {
    if (meal.items.length > 1) return prepareMealAgain(meal);
    return prepareCatalogDraft(
      food: FoodCatalogItem(
        foodId: meal.foodId,
        nameEn: meal.nameEn,
        nameAr: meal.nameAr,
        category: 'Logged',
        preparation: 'Copied snapshot',
        verificationStatus: meal.verificationStatus,
        sourceId: 'DIARY_REPEAT',
        per100g: meal.resolvedBasisPer100g,
      ),
      weightG: meal.weightG,
      portionSource: _repeatedSource(meal.portionSource),
    );
  }

  /// Nobody weighed the repeat, so it is not "weighed". An estimate is still only an estimate.
  PortionSource _repeatedSource(PortionSource saved) =>
      saved == PortionSource.estimated ? PortionSource.estimated : PortionSource.manual;

  // Body weight log

  List<BodyWeightEntry> weightEntries = [];

  /// The body weight the current goals were calculated from.
  double? goalBasisWeightKg;

  static const goalUpdateAfterKg = 2.0;

  Future<void> saveWeightEntry({String? id, required DateTime measuredOn, required double weightKg}) async {
    if (account.isDemo) return;
    final entry = BodyWeightEntry(
      id: id ?? 'weight-${DateTime.now().microsecondsSinceEpoch}',
      measuredOn: measuredOn,
      weightKg: weightKg,
    );
    await localDatabase.saveBodyWeight(entry);
    // Weights that came from Health are not written back to it.
    if (_syncing && !entry.id.startsWith('health-')) unawaited(healthSync.writeWeight(entry));
    await _reloadWeights();
  }

  Future<void> deleteWeightEntry(String id) async {
    if (account.isDemo) return;
    await localDatabase.deleteBodyWeight(id);
    await _reloadWeights();
  }

  /// The newest entry is the current weight in the profile.
  Future<void> _reloadWeights() async {
    weightEntries = await localDatabase.loadBodyWeights();
    final profile = bodyProfile;
    if (profile != null && weightEntries.isNotEmpty && weightEntries.last.weightKg != profile.weightKg) {
      bodyProfile = profile.withWeight(weightEntries.last.weightKg);
      await localDatabase.saveBodyProfile(bodyProfile!);
    }
    notifyListeners();
  }

  /// New goals to offer once weight has moved far enough. Goals change only if accepted.
  NutritionGoals? get goalUpdateOffer {
    final profile = bodyProfile;
    final basis = goalBasisWeightKg;
    if (profile == null || basis == null || goals.trackingOnly || weightEntries.isEmpty) return null;
    if ((weightEntries.last.weightKg - basis).abs() < goalUpdateAfterKg) return null;
    final now = DateTime.now();
    // Reaching the target makes it invalid, and then the goal is to keep the new weight.
    final plan = profile.problems(now).isEmpty ? profile : profile.maintaining;
    if (plan.problems(now).isNotEmpty) return null;
    return suggestGoals(plan, goals, now).goals;
  }

  Future<void> rememberGoalWeight(double kg) async {
    if (account.isDemo) return;
    goalBasisWeightKg = kg;
    await localDatabase.saveSetting('goal_weight_kg', '$kg');
    notifyListeners();
  }

  Future<void> acceptGoalUpdate() async {
    final offer = goalUpdateOffer;
    if (offer == null) return;
    await updateGoals(offer);
    await rememberGoalWeight(weightEntries.last.weightKg);
  }

  /// Not asked again until weight moves as far again.
  Future<void> declineGoalUpdate() async {
    if (weightEntries.isNotEmpty) await rememberGoalWeight(weightEntries.last.weightKg);
  }

  // Meal reminders

  ReminderSettings reminderSettings = const ReminderSettings();

  /// False if the user refused permission, in which case reminders stay off.
  Future<bool> updateReminders(ReminderSettings value) async {
    if (account.isDemo) return false;
    var settings = value;
    var allowed = true;
    if (value.enabled && !reminderSettings.enabled) {
      allowed = await reminderScheduler.requestPermission();
      if (!allowed) settings = value.copyWith(enabled: false);
    }
    reminderSettings = settings;
    await localDatabase.saveSetting('reminders', settings.encode());
    await _applyReminders();
    notifyListeners();
    return allowed;
  }

  /// Scenarios never schedule reminders: those belong to the real diary.
  Future<void> _applyReminders() async {
    if (inShowcase) return;
    await _scheduleReminders();
  }

  Future<void> _scheduleReminders() => reminderScheduler.replaceAll([
        // Timed reminders pause in Ramadan and come back unchanged after it.
        if (reminderSettings.enabled && !ramadanMode)
          for (var i = 0; i < reminderSettings.meals.length; i++)
            if (reminderSettings.meals[i].on)
              DailyReminder(
                id: i + 1,
                body: _reminderText(reminderSettings.meals[i].meal),
                hour: reminderSettings.meals[i].hour,
                minute: reminderSettings.meals[i].minute,
                skipToday: _loggedToday().contains(reminderSettings.meals[i].meal),
              ),
      ]);

  Set<String> _loggedToday() => {for (final m in meals) if (diaryDayOf(m.eatenAt) == today) m.mealType};

  String _remindersKey = '';

  /// A reminder is not sent for a meal already logged today, so logging, undoing or removing a
  /// meal sets them again. Runs after every change; does nothing unless today's meals changed.
  void _refreshRemindersOnChange() {
    if (!reminderSettings.enabled || inShowcase) return;
    final key = '${today.toIso8601String()}|${(_loggedToday().toList()..sort()).join(',')}';
    if (key == _remindersKey) return;
    final first = _remindersKey.isEmpty;
    _remindersKey = key;
    if (!first) unawaited(_applyReminders().catchError((Object _) {}));
  }

  String _reminderText(String meal) {
    final s = S(isAr);
    return switch (meal) {
      'Breakfast' => s.tr('Time to log your breakfast', 'حان وقت تسجيل فطورك'),
      'Lunch' => s.tr('Time to log your lunch', 'حان وقت تسجيل غدائك'),
      _ => s.tr('Time to log your dinner', 'حان وقت تسجيل عشائك'),
    };
  }

  /// When Gemini cannot help and the food is not in Search. The measured grams stay, and
  /// anything not typed stays Unknown.
  Future<RecognitionResult?> enterPlateItemByHand(
    String itemId, {
    required String name,
    required double caloriesPer100g,
    double? protein,
    double? carbs,
    double? fat,
  }) {
    final per100g = NutritionValues.fromJson({
      'calories_kcal': caloriesPer100g,
      'protein_g': protein,
      'carbohydrate_g': carbs,
      'fat_g': fat,
    });
    return _replacePlateItems(
      _platePatched(
        itemId,
        (old) => MealItemEntry(
          id: old.id,
          foodId: 'custom-${old.id}',
          nameEn: name,
          nameAr: name,
          weightG: old.weightG,
          nutrients: per100g.forPortionGrams(old.weightG),
          basisPer100g: per100g,
          portionSource: old.portionSource,
          verificationStatus: 'user_entered',
        ),
      ),
    );
  }

  /// Log Again for a meal of several foods keeps all of them.
  Future<RecognitionResult> prepareMealAgain(MealEntry meal) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    plateItemPhotos = {};
    final applied = await _applyResult(RecognitionResult.forPlate(
      eventId: 'again-$stamp',
      items: [
        for (var i = 0; i < meal.items.length; i++)
          MealItemEntry(
            id: 'plate-item-$stamp-$i',
            foodId: meal.items[i].foodId,
            nameEn: meal.items[i].nameEn,
            nameAr: meal.items[i].nameAr,
            weightG: meal.items[i].weightG,
            nutrients: meal.items[i].nutrients,
            basisPer100g: meal.items[i].resolvedBasisPer100g,
            portionSource: _repeatedSource(meal.items[i].portionSource),
            verificationStatus: meal.items[i].verificationStatus,
            preparation: meal.items[i].preparation,
          ),
      ],
      nameEn: meal.nameEn,
      nameAr: meal.nameAr,
      confidence: meal.confidence,
      provider: 'diary',
    ));
    notifyListeners();
    return applied;
  }

  /// Cancel on the scale's Analyzing screen. Whatever stage this capture reached here, it stops.
  Future<void> _followCancelRequest(String? eventId) async {
    if (eventId == null) return;
    // Marked seen, so a phone that connects only now does not start analyzing it.
    _lastSeenCaptureEventId = eventId;
    _remember('last_capture_event', eventId);
    if (_analyzingEventId == eventId) {
      _analyzingEventId = null;
      pendingScaleCapture = null;
      closeScaleScreens = true;
    }
    if (lastRecognition?.eventId == eventId) {
      latestExternalScaleCapture = null;
      closeScaleScreens = true;
      lastRecognition = null;
      projectedAlerts = [];
    }
    if (closeScaleScreens) notifyListeners();
    await apiService.postMealOutcome(eventId, 'discarded');
  }

  /// Save to Diary on the scale's touchscreen. The diary is here, so the save happens here,
  /// once, however many polls see the request, and the scale is told how it went.
  Future<void> _followSaveRequest(String? eventId) async {
    if (eventId == null || _answeringScaleSave) return;
    _answeringScaleSave = true;
    try {
      final saved = _savedFromScale;
      if (saved != null && saved.eventId == eventId) {
        // Saved already, but the scale did not hear: only the answer is repeated.
        await apiService.postMealOutcome(eventId, 'saved', food: saved.food, kcal: saved.kcal);
        return;
      }
      final draft = lastRecognition;
      if (draft == null || draft.eventId != eventId || draft.plateNeedsNames) {
        await apiService.postMealOutcome(eventId, 'missing');
        return;
      }
      final handler = reviewSaveHandler;
      if (handler != null) {
        await handler();
      } else {
        final now = DateTime.now();
        await saveLastRecognition(mealType: mealTypeFor(now), eatenAt: now);
      }
    } catch (_) {
      // The meal is still on the phone; the scale must not keep waiting or say Saved.
      await apiService.postMealOutcome(eventId, 'failed');
    } finally {
      _answeringScaleSave = false;
    }
  }

  /// The meal type a new draft starts with, from the time of day.
  static String defaultMealType(DateTime time) {
    if (time.hour < 11) return 'Breakfast';
    if (time.hour < 16) return 'Lunch';
    if (time.hour < 22) return 'Dinner';
    return 'Snack';
  }

  /// Picks up captures started anywhere: the scale's button, auto-capture or this phone.
  Future<bool> _followLatestCapture(Object? summary) async {
    if (summary is! Map<String, dynamic>) return false;
    final eventId = summary['event_id'] as String?;
    if (eventId == null || eventId == _lastSeenCaptureEventId) return false;
    final ageS = (summary['age_s'] as num?)?.toDouble() ?? 0;
    if (_lastSeenCaptureEventId == null && ageS > _staleCaptureAgeS) {
      _lastSeenCaptureEventId = eventId;
      return false;
    }
    apiService.gemini.warmUp(); // a new capture: Gemini is next
    // Marked seen only after the photo arrives, so a failed download retries on the next poll.
    final event = await apiService.getLatestScaleCapture();
    // Capture on this phone may have taken the same photo while it downloaded: analyse it once only.
    if (event['event_id'] == _lastSeenCaptureEventId) return false;
    if (event['status'] == 'photo') {
      unawaited(_ingestCaptureEvent(event)); // Gemini takes seconds; keep the weight live meanwhile
    } else {
      await _ingestCaptureEvent(event);
    }
    return true;
  }

  Future<RecognitionResult?> _ingestCaptureEvent(Map<String, dynamic> event) async {
    _lastSeenCaptureEventId = event['event_id'] as String?;
    _pauseAutoAdd(untilCleared: true); // that food is captured; the next meal starts on a cleared plate
    // Survives a restart, so reopening the app does not offer a saved capture again.
    _remember('last_capture_event', _lastSeenCaptureEventId ?? '');
    final status = event['status'] as String?;
    if (status == 'error') {
      _publishCaptureFailure(ApiService.recognitionExceptionFromJson(event), event);
      return null;
    }
    if (status == 'photo') {
      return _analyzeScalePhoto(event);
    }
    final result = RecognitionResult.fromJson(event);
    await _acceptScaleCapture(result);
    return result;
  }

  void _publishCaptureFailure(RecognitionException error, Map<String, dynamic> event) {
    final image = event['image_base64'] as String?;
    latestScaleCaptureFailure = ScaleCaptureFailure(
      error: error,
      imageBytes: image == null || image.isEmpty ? null : base64Decode(image),
      weightG: (event['weight_g'] as num?)?.toDouble() ?? 0,
      event: event,
    );
  }

  Future<void> retryScaleAnalysis(ScaleCaptureFailure failure) async {
    if (failure.plate != null) return _analyzePlate(failure.plate!);
    final event = failure.event;
    if (event != null && failure.canRetry) await _analyzeScalePhoto(event);
  }

  /// Sends the draft's photo back to Gemini with what the user says it really is.
  Future<RecognitionResult?> correctDraftWithGemini(String correction) async {
    final current = lastRecognition;
    final image = current?.imageBytes;
    if (current == null || image == null || image.isEmpty) return current;
    final result = await apiService.gemini.analyze(
      imageBytes: image,
      weightG: current.weightG,
      correction: correction,
      eventId: current.eventId,
      portionSource: current.portionSource,
    );
    final applied = await _applyResult(result.withAdditionalItems(current.additionalItems));
    notifyListeners();
    return applied;
  }

  /// Sends the scale's weighed photo to Gemini. Runs apart from the live poll, so the
  /// weight keeps updating. A newer capture makes this one's answer irrelevant.
  Future<RecognitionResult?> _analyzeScalePhoto(Map<String, dynamic> event) async {
    final eventId = event['event_id'] as String?;
    final image = event['image_base64'] as String?;
    final imageBytes = image == null ? Uint8List(0) : base64Decode(image);
    final weightG = (event['weight_g'] as num?)?.toDouble() ?? 0;
    final note = (event['ai_note'] as String?) ?? aiNote.trim();
    event['ai_note'] = note;
    aiNote = '';
    _analyzingEventId = eventId;
    if (imageBytes.isNotEmpty) {
      pendingScaleCapture = PendingScaleCapture(imageBytes: imageBytes, weightG: weightG);
    }
    notifyListeners();
    try {
      final result = await _identifyScalePhoto(
        imageBytes,
        weightG,
        hint: note.isEmpty ? null : note,
        eventId: eventId,
      );
      if (_analyzingEventId != eventId) return null;
      await _acceptScaleCapture(result);
      unawaited(apiService.postScaleResult(result, warning: scaleWarningLine(projectedAlerts)));
      return result;
    } on RecognitionException catch (error) {
      if (_analyzingEventId != eventId) return null;
      // An empty plate settling on the scale is normal, not worth interrupting the user for.
      if (!(event['source'] == 'auto' && error.code == 'NOT_FOOD')) {
        _publishCaptureFailure(error, event);
      }
      return null;
    } finally {
      if (_analyzingEventId == eventId) _analyzingEventId = null;
      notifyListeners();
    }
  }

  /// How long the barcode check may hold up Gemini. On a phone, Apple Vision finds a barcode in well
  /// under this; a photo with no barcode must not wait for the check to give up.
  static const _barcodeHeadStart = Duration(milliseconds: 400);

  /// A scale photo: a packaged product with its barcode in view uses the pack's values, otherwise
  /// Gemini. The barcode check gets a short head start, then runs beside Gemini and can never delay it.
  Future<RecognitionResult> _identifyScalePhoto(
    Uint8List photo,
    double grams, {
    String? hint,
    String? eventId,
  }) async {
    final clock = Stopwatch()..start();
    Future<RecognitionResult?> fromBarcode() async {
      final code = await barcodeReader.read(photo);
      debugPrint('[Miqdar timing] barcode check ${clock.elapsedMilliseconds} ms: ${code ?? 'none'}');
      if (code == null) return null;
      final product = await apiService.openFoodFacts.lookup(code);
      if (product == null) return null;
      return _barcodeResult(product, grams, source: PortionSource.scale, eventId: eventId, imageBytes: photo);
    }

    final barcode = fromBarcode().catchError((Object _) => null);
    RecognitionResult? early;
    var barcodeDone = false;
    unawaited(barcode.then((value) {
      early = value;
      barcodeDone = true;
    }));
    // A short head start: a barcode found quickly saves the Gemini request altogether.
    await Future.any([barcode, Future<void>.delayed(_barcodeHeadStart)]);
    if (early != null) return early!;
    if (barcodeDone) return _timedGemini(photo, grams, hint: hint, eventId: eventId, clock: clock);

    // Still checking: Gemini starts now, and whichever gives an answer first is used.
    final gemini = _timedGemini(photo, grams, hint: hint, eventId: eventId, clock: clock);
    final winner = Completer<RecognitionResult>();
    unawaited(barcode.then((value) {
      if (value != null && !winner.isCompleted) winner.complete(value);
    }));
    unawaited(gemini.then((value) {
      if (!winner.isCompleted) winner.complete(value);
    }, onError: (Object error, StackTrace stack) async {
      // Gemini failed: a barcode can still save the meal, so wait for it before giving up.
      final fallback = await barcode;
      if (winner.isCompleted) return;
      fallback != null ? winner.complete(fallback) : winner.completeError(error, stack);
    }));
    return winner.future;
  }

  Future<RecognitionResult> _timedGemini(
    Uint8List photo,
    double grams, {
    String? hint,
    String? eventId,
    required Stopwatch clock,
  }) async {
    final started = clock.elapsedMilliseconds;
    final result = await apiService.gemini.analyze(imageBytes: photo, weightG: grams, hint: hint, eventId: eventId);
    debugPrint('[Miqdar timing] Gemini ${clock.elapsedMilliseconds - started} ms (${result.model}), '
        'from photo to answer ${clock.elapsedMilliseconds} ms');
    return result;
  }

  Future<void> _acceptScaleCapture(RecognitionResult result) async {
    await _applyResult(result);
    activeProviderName = result.provider;
    activeModelName = result.model;
    latestExternalScaleCapture = result;
  }

  /// Asks the scale to capture. The review screen opens from [latestExternalScaleCapture]
  /// (see MainShell), the same way as for captures started on the scale itself.
  Future<RecognitionResult?> captureFromScale({String? hint}) async {
    busy = true;
    notifyListeners();
    try {
      final event = await apiService.captureFromScale(hint: hint);
      if (event['event_id'] == _lastSeenCaptureEventId) return null; // the live poll got there first
      return await _ingestCaptureEvent(event);
    } on RecognitionException catch (error) {
      if (error.eventId != null && error.eventId != _lastSeenCaptureEventId) {
        try {
          await _ingestCaptureEvent(await apiService.getLatestScaleCapture());
        } catch (_) {}
      }
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void lockScaleWeight(double grams) {
    scaleDevice = scaleDevice.copyWith(
      lockedWeightG: grams.clamp(0.1, scaleDevice.capacityG).toDouble(),
      isStable: true,
      lastSeen: DateTime.now(),
    );
    notifyListeners();
  }

  void unlockScaleWeight() {
    scaleDevice = scaleDevice.copyWith(clearLockedWeight: true);
    notifyListeners();
  }

  // Food Catalog & Custom Food Operations (S23, S24, S25)
  List<FoodCatalogItem> searchCatalog(String query, {String? category}) =>
      MiqdarFoodCatalog.search(
        query,
        category: category,
        custom: localDatabase.customFoods,
      );

  FoodCatalogItem createCustomFood({
    required String nameEn,
    String nameAr = '',
    String preparation = 'Custom entry',
    required double basisGrams,
    required double calories,
    double? protein,
    double? carbs,
    double? fat,
    double? sugar,
    double? fiber,
    double? sodium,
    double? potassium,
  }) {
    final scaleTo100 = basisGrams > 0 ? (100.0 / basisGrams) : 1.0;
    final missing = <String>{};
    if (protein == null) missing.add('protein_g');
    if (carbs == null) missing.add('carbohydrate_g');
    if (fat == null) missing.add('fat_g');
    if (sugar == null) missing.add('sugar_g');
    if (fiber == null) missing.add('fiber_g');
    if (sodium == null) missing.add('sodium_mg');
    if (potassium == null) missing.add('potassium_mg');

    final per100g = NutritionValues(
      calories: calories * scaleTo100,
      protein: (protein ?? 0) * scaleTo100,
      carbohydrates: (carbs ?? 0) * scaleTo100,
      fat: (fat ?? 0) * scaleTo100,
      sugar: (sugar ?? 0) * scaleTo100,
      fiber: (fiber ?? 0) * scaleTo100,
      sodium: (sodium ?? 0) * scaleTo100,
      potassium: (potassium ?? 0) * scaleTo100,
      missingKeys: missing,
    );

    final item = FoodCatalogItem(
      foodId: 'custom_${DateTime.now().microsecondsSinceEpoch}',
      nameEn: nameEn.trim(),
      nameAr: nameAr.trim().isEmpty ? nameEn.trim() : nameAr.trim(),
      category: 'Custom',
      preparation: preparation,
      verificationStatus: 'user_entered',
      sourceId: 'USER_CUSTOM',
      notes: 'Created by user (${basisGrams.toStringAsFixed(0)} g basis).',
      per100g: per100g,
      servings: [
        ServingOption(
          id: 'custom_serving',
          labelEn: '1 serving',
          labelAr: 'حصة واحدة',
          grams: basisGrams > 0 ? basisGrams : 100,
        ),
      ],
      isCustom: true,
    );
    localDatabase.addCustomFood(item);
    notifyListeners();
    return item;
  }

  /// Prepares a reviewable draft directly from a catalog item or custom food (S24 -> S26).
  /// A packaged product from its barcode, with [weightG] or the scale's grams, else the pack's
  /// serving. Null when Open Food Facts does not know it (then label mode is offered).
  Future<RecognitionResult?> prepareBarcodeDraft(String code, {double? weightG, bool weighedOnScale = false}) async {
    final product = await apiService.openFoodFacts.lookup(code);
    if (product == null) return null;
    final live = scaleDevice.online && scaleDevice.liveWeightG >= 5 ? scaleDevice.liveWeightG : null;
    final double grams;
    final PortionSource source;
    if (weightG != null) {
      (grams, source) = (weightG, weighedOnScale ? PortionSource.scale : PortionSource.manual);
    } else if (live != null) {
      (grams, source) = (live, PortionSource.scale);
    } else if (product.servingG != null) {
      (grams, source) = (product.servingG!, PortionSource.serving);
    } else {
      (grams, source) = (100, PortionSource.manual);
    }
    // The pack's own photo, when Open Food Facts has one; otherwise the meal simply has no photo.
    final photo = await apiService.openFoodFacts.fetchImage(product);
    final applied = await _applyResult(_barcodeResult(product, grams, source: source, imageBytes: photo));
    notifyListeners();
    return applied;
  }

  RecognitionResult _barcodeResult(
    BarcodeProduct product,
    double grams, {
    required PortionSource source,
    String? eventId,
    Uint8List? imageBytes,
  }) =>
      RecognitionResult(
        eventId: eventId ?? 'barcode-${DateTime.now().microsecondsSinceEpoch}',
        foodId: '$barcodeFoodIdPrefix${product.code}',
        nameEn: product.nameEn,
        nameAr: product.nameAr,
        weightG: grams,
        confidence: 1.0,
        verificationStatus: barcodeStatus,
        nutrients: product.per100g.forPortionGrams(grams),
        basisPer100g: product.per100g,
        alertEvaluationMs: 0,
        alertSloMet: true,
        isMock: false,
        provider: 'open-food-facts',
        portionSource: source,
        imageBytes: imageBytes,
      );

  Future<RecognitionResult> prepareCatalogDraft({
    required FoodCatalogItem food,
    required double weightG,
    PortionSource portionSource = PortionSource.manual,
  }) async {
    final result = RecognitionResult(
      eventId: 'catalog-${DateTime.now().microsecondsSinceEpoch}',
      foodId: food.foodId,
      nameEn: food.nameEn,
      nameAr: food.nameAr,
      weightG: weightG,
      confidence: 1.0,
      verificationStatus: food.verificationStatus,
      nutrients: food.per100g.forPortionGrams(weightG),
      basisPer100g: food.per100g,
      alertEvaluationMs: 0,
      alertSloMet: true,
      isMock: false,
      provider: food.isCustom ? 'user-custom' : 'miqdar-catalog',
      portionSource: portionSource,
    );
    final applied = await _applyResult(result);
    notifyListeners();
    return applied;
  }

  /// Runs AI recognition. Throws [RecognitionException] on failure.
  Future<RecognitionResult> recognize({
    required XFile? image,
    Uint8List? customImageBytes,
    String? assetPath,
    required double weightG,
    String? hint,
    PortionSource portionSource = PortionSource.scale,
  }) async {
    busy = true;
    notifyListeners();
    try {
      final result = await apiService.recognize(
        image: image,
        customImageBytes: customImageBytes,
        assetPath: assetPath,
        weightG: weightG,
        hint: hint,
        portionSource: portionSource,
      );
      activeProviderName = result.provider;
      activeModelName = result.model;
      connectionStatus = result.model == null
          ? 'API online • ${result.provider}'
          : 'API online • ${result.model}';
      return await _applyResult(result);
    } on RecognitionException catch (error) {
      if (error.serverUnreachable) connectionStatus = 'Server unreachable';
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Explicit, clearly-labelled offline demonstration (no AI involved).
  Future<RecognitionResult> useOfflineDemo({
    required double weightG,
    String? hint,
    PortionSource portionSource = PortionSource.scale,
  }) async {
    connectionStatus = 'Offline demo mode';
    final result = apiService.offlineDemoResult(
      hint: hint,
      weightG: weightG,
      portionSource: portionSource,
    );
    final applied = await _applyResult(result);
    notifyListeners();
    return applied;
  }

  /// The user picked the AI's 2nd/3rd candidate as the correct food.
  Future<RecognitionResult> chooseCandidate(RecognitionCandidate candidate) async {
    final current = lastRecognition;
    if (current == null || !candidate.inDatabase) return current ?? lastRecognition!;
    final applied = await _applyResult(current.withCandidate(candidate));
    notifyListeners();
    return applied;
  }

  /// Updates the weight of the current draft using lossless per-100g rescaling (CALC-04).
  Future<RecognitionResult?> updateDraftWeight(
    double newWeightG, {
    PortionSource? newSource,
  }) async {
    final current = lastRecognition;
    if (current == null || newWeightG <= 0) return current;
    final rescaled = current.withWeight(newWeightG, newSource: newSource);
    final applied = await _applyResult(rescaled);
    notifyListeners();
    return applied;
  }

  /// Adds an additional weighed or manual item to the current meal draft (S22 Plate Builder).
  Future<RecognitionResult?> addDraftPlateItem({
    required FoodCatalogItem food,
    required double weightG,
    PortionSource portionSource = PortionSource.scale,
  }) async {
    final current = lastRecognition;
    if (current == null || weightG <= 0) return current;
    final item = MealItemEntry(
      id: 'item-${DateTime.now().microsecondsSinceEpoch}',
      foodId: food.foodId,
      nameEn: food.nameEn,
      nameAr: food.nameAr,
      weightG: weightG,
      nutrients: food.per100g.forPortionGrams(weightG),
      basisPer100g: food.per100g,
      portionSource: portionSource,
      verificationStatus: food.verificationStatus,
      preparation: food.preparation,
    );
    if (current.isPlate) return _replacePlateItems([...current.plateItems, item]);
    final updated = current.withAdditionalItems([...current.additionalItems, item]);
    final applied = await _applyResult(updated);
    notifyListeners();
    return applied;
  }

  Future<RecognitionResult?> removeDraftPlateItem(String itemId) async {
    final current = lastRecognition;
    if (current == null) return null;
    final updated = current.withAdditionalItems(
      current.additionalItems.where((i) => i.id != itemId).toList(),
    );
    final applied = await _applyResult(updated);
    notifyListeners();
    return applied;
  }

  /// Alerts stay a projection until the meal is saved, so moving the weight slider or
  /// discarding a draft leaves no trace in the alert history.
  Future<RecognitionResult> _applyResult(RecognitionResult result) async {
    final evaluation = alertService.evaluate(
      currentTotals: todayTotals,
      incoming: result.totalNutrients,
      goals: limitGoals,
      context: alertContextFor(mealTypeFor(DateTime.now())),
      incomingWeightG: result.portionSource == PortionSource.estimated ? null : result.totalWeightG,
    );
    projectedAlerts = evaluation.alerts;
    lastRecognition = result;
    return result;
  }

  Future<MealEntry?> saveLastRecognition({
    String mealType = 'Meal',
    DateTime? eatenAt,
    String notes = '',
    Uint8List? photo,
  }) async {
    final result = lastRecognition;
    if (result == null || result.plateNeedsNames) return null;

    final isDemo = account.isDemo;
    final meal = await localDatabase.saveRecognition(
      result,
      mealType: mealType,
      eatenAt: eatenAt,
      notes: notes,
      persist: !isDemo,
    );
    meals = [meal, ...meals]..sort((a, b) => b.eatenAt.compareTo(a.eatenAt));
    if (_syncing) unawaited(healthSync.writeMeal(meal));

    final mealPhoto = photo ?? result.imageBytes;
    if (mealPhoto != null && mealPhoto.isNotEmpty) {
      if (isDemo) {
        _sessionPhotos[meal.id] = mealPhoto;
      } else {
        _photoCache[meal.id] = mealPhoto;
        unawaited(localDatabase.saveMealPhoto(meal.id, mealPhoto).catchError((Object _) {}));
      }
    }

    if (projectedAlerts.isNotEmpty) {
      alerts = [...projectedAlerts, ...alerts];
      if (!isDemo) await localDatabase.saveAlerts(projectedAlerts);
    }

    // Whichever screen saved it, the scale's touchscreen stops offering Save.
    if (result.eventId == _lastSeenCaptureEventId) {
      final food = meal.nameEn;
      final kcal = meal.nutrients.calories;
      _savedFromScale = (eventId: result.eventId, food: food, kcal: kcal);
      unawaited(apiService.postMealOutcome(result.eventId, 'saved', food: food, kcal: kcal));
    }

    // The phone holds the diary. A Gemini estimate has no food record on the scale to link to;
    // anything else is also logged there when it can be, without holding up the save.
    if (!isDemo && !result.isPlate && !result.foodId.startsWith(aiFoodIdPrefix) && isApiOnline) {
      unawaited(apiService
          .logMeal(
            foodId: result.foodId,
            weightG: result.totalWeightG,
            confidence: result.confidence,
            mealType: mealType,
          )
          .then((_) {}, onError: (Object _) {}));
    }

    lastRecognition = null;
    projectedAlerts = [];
    notifyListeners();
    unawaited(refreshRecommendations());
    return meal;
  }

  void discardDraft() {
    final eventId = lastRecognition?.eventId;
    if (eventId != null && eventId == _lastSeenCaptureEventId) {
      unawaited(apiService.postMealOutcome(eventId, 'discarded'));
    }
    lastRecognition = null;
    projectedAlerts = [];
    notifyListeners();
  }

  Future<void> updateMeal(MealEntry meal) async {
    if (!account.isDemo) await localDatabase.updateMeal(meal);
    if (_syncing) {
      final old = meals.where((m) => m.id == meal.id).firstOrNull;
      unawaited(() async {
        if (old != null) await healthSync.deleteMeal(old);
        await healthSync.writeMeal(meal);
      }());
    }
    meals = meals.map((item) => item.id == meal.id ? meal : item).toList()
      ..sort((a, b) => b.eatenAt.compareTo(a.eatenAt));
    notifyListeners();
  }

  // Diabetes mode
  DiabetesSettings diabetes = const DiabetesSettings();

  static DiabetesSettings _decodeDiabetes(String? raw) {
    if (raw == null || raw.isEmpty) return const DiabetesSettings();
    try {
      return DiabetesSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const DiabetesSettings();
    }
  }

  /// Asked in the Body Profile and in Food Preferences; both write here.
  Future<void> updateDiabetes(DiabetesSettings value) async {
    diabetes = value;
    notifyListeners();
    if (!account.isDemo) await localDatabase.saveSetting('diabetes', jsonEncode(value.toJson()));
  }

  /// Fasting in Ramadan. Ramadan mode sets it.
  bool get fasting => ramadanMode;

  /// Why no carb number is suggested to this user, or null when one can be.
  CarbAdviceBlock? get carbBlock => carbAdviceBlock(
        diabetes,
        profile: bodyProfile,
        kidneyDisease: healthProfile.conditions.contains('kidney_disease'),
        fasting: fasting,
      );

  /// The starting point the app can offer, or null when the care team should set it.
  ({double meal, double snack})? get suggestedCarbPlan =>
      diabetes.hasDiabetes && carbBlock == null ? suggestedCarbs(bodyProfile) : null;

  Future<void> useSuggestedCarbs() async {
    final plan = suggestedCarbPlan;
    if (plan == null) return;
    await updateDiabetes(diabetes.copyWith(mealCarbsG: plan.meal, snackCarbsG: plan.snack, source: CarbPlanSource.suggested));
  }

  Future<void> waitForDoctor() => updateDiabetes(diabetes.copyWith(clearPlan: true, source: CarbPlanSource.waiting));

  Future<void> setDoctorCarbs({required double meal, double? snack}) => updateDiabetes(
      diabetes.copyWith(mealCarbsG: meal, snackCarbsG: snack ?? meal, source: CarbPlanSource.doctor));

  /// For people the app tells to ask their care team: Miqdar's starting number anyway, after a stronger notice.
  Future<void> useSuggestedCarbsAnyway() async {
    final plan = suggestedCarbs(bodyProfile);
    await updateDiabetes(
        diabetes.copyWith(mealCarbsG: plan.meal, snackCarbsG: plan.snack, source: CarbPlanSource.chosenAnyway));
  }

  /// The daily free-sugar limit in use: in diabetes mode Miqdar's stricter number or the user's own,
  /// once chosen; otherwise the sugar goal.
  double get sugarLimitG {
    if (!diabetes.hasDiabetes) return goals.sugar;
    return switch (diabetes.sugarSource) {
      SugarLimitSource.recommended => freeSugarLimitG(goals.calories, diabetes: true),
      SugarLimitSource.own => diabetes.ownSugarLimitG ?? goals.sugar,
      SugarLimitSource.general => goals.sugar,
    };
  }

  /// The goals the red warnings and bars check against.
  NutritionGoals get limitGoals => goals.copyWith(sugar: sugarLimitG);

  Future<void> useRecommendedSugarLimit() =>
      updateDiabetes(diabetes.copyWith(sugarSource: SugarLimitSource.recommended));

  Future<void> setOwnSugarLimit(double grams) =>
      updateDiabetes(diabetes.copyWith(sugarSource: SugarLimitSource.own, ownSugarLimitG: grams));

  Future<void> useGeneralSugarLimit() => updateDiabetes(diabetes.copyWith(sugarSource: SugarLimitSource.general));

  Future<void> clearCarbPlan() => updateDiabetes(diabetes.copyWith(clearPlan: true));

  /// The planned carbs for a meal. A suggestion stops applying once it would no longer be offered;
  /// numbers from a doctor always apply.
  double? carbTargetFor(String mealType) {
    if (diabetes.source == CarbPlanSource.suggested && carbBlock != null) return null;
    return diabetes.carbTargetFor(mealType);
  }

  /// The doctor's report for the last [days] diary days, worked out from the user's own numbers.
  DoctorReport doctorReport(int days, {required bool isAr}) => buildDoctorReport(
        meals: meals,
        goals: goals,
        weights: weightEntries,
        today: today,
        periodDays: days,
        dayOf: diaryDayOf,
        // The placeholder name is not a person's name, so a report never shows it.
        name: account.displayName == UserAccount.defaultName
            ? ''
            : (isAr && account.displayNameAr.isNotEmpty ? account.displayNameAr : account.displayName),
        carbsFirst: diabetes.carbsFirst,
        readings: diabetes.hasDiabetes ? glucoseReadings : const [],
      );

  /// Test builds only: 21 days of sample meals and 3 weigh-ins in the real diary, to try the
  /// adaptive goal without waiting. Written to the database, so use a throwaway simulator.
  Future<void> loadTestHistory() async {
    if (account.isDemo) return;
    final food = createCustomFood(nameEn: 'Test meal', basisGrams: 100, calories: 2300, protein: 90, carbs: 280, fat: 80, sugar: 40);
    for (var d = 1; d <= 21; d++) {
      final day = today.subtract(Duration(days: d));
      await prepareCatalogDraft(food: food, weightG: 100);
      await saveLastRecognition(mealType: 'Lunch', eatenAt: DateTime(day.year, day.month, day.day, 13), notes: 'Test data');
    }
    for (final (d, kg) in [(21, 80.0), (11, 79.6), (1, 79.2)]) {
      await saveWeightEntry(id: 'test-weight-$d', measuredOn: today.subtract(Duration(days: d)), weightKg: kg);
    }
  }

  /// When the user last accepted or dismissed an adaptive goal; the offer waits a week after that.
  DateTime? adaptiveAnsweredAt;

  /// A new calorie goal from real intake and weight, offered at most once a week. Null when there is
  /// too little data, in tracking-only mode, or in diabetes mode with a doctor's numbers.
  AdaptiveGoal? get adaptiveGoalOffer {
    if (goals.trackingOnly) return null;
    if (diabetes.hasDiabetes && diabetes.source == CarbPlanSource.doctor) return null;
    final answered = adaptiveAnsweredAt;
    if (answered != null && DateTime.now().difference(answered) < const Duration(days: 7)) return null;
    final profile = bodyProfile;
    return suggestAdaptiveGoal(
      meals: meals,
      weights: weightEntries,
      today: today,
      dayOf: diaryDayOf,
      goal: profile?.goal ?? WeightGoal.maintain,
      weeklyPaceKg: profile?.weeklyPaceKg,
      sex: profile?.sex ?? BodySex.male,
      currentGoalKcal: goals.calories,
    );
  }

  /// Sets the offered calories, keeps protein and fat, gives the rest to carbs, and moves the sugar
  /// limit with the calories (10% of energy, WHO).
  Future<void> acceptAdaptiveGoal() async {
    final offer = adaptiveGoalOffer;
    if (offer == null) return;
    final kcal = offer.suggestedKcal;
    final carbs = (((kcal - goals.protein * 4 - goals.fat * 9) / 4).clamp(30.0, 500.0) / 10).round() * 10.0;
    await updateGoals(goals.copyWith(calories: kcal, carbohydrates: carbs, sugar: freeSugarLimitG(kcal)));
    await _answerAdaptive();
  }

  Future<void> dismissAdaptiveGoal() => _answerAdaptive();

  Future<void> _answerAdaptive() async {
    adaptiveAnsweredAt = DateTime.now();
    notifyListeners();
    if (!account.isDemo) await localDatabase.saveSetting('adaptive_answered_at', adaptiveAnsweredAt!.toIso8601String());
  }

  /// The last 7 diary days on one page, checked against the limits the red bars use.
  WeeklySummary weeklySummary() => buildWeeklySummary(
        meals: meals,
        water: waterEntries,
        weights: weightEntries,
        limits: limitGoals,
        context: alertContextFor(null),
        waterGoalMl: waterGoalMl,
        today: today,
        dayOf: diaryDayOf,
      );

  /// Leftovers can be weighed until the end of the meal's diary day.
  bool canWeighLeftovers(MealEntry meal) => diaryDayOf(meal.eatenAt) == today;

  /// Records food weighed after eating. Returns why it was refused, or null once saved.
  Future<LeftoverProblem?> saveLeftover(MealEntry meal, double grams, {int? itemIndex}) async {
    final problem = leftoverProblem(meal, grams, itemIndex: itemIndex);
    if (problem != null) return problem;
    await updateMeal(meal.copyWith(
      leftover: MealLeftover(grams: grams, itemIndex: itemIndex, weighedAt: DateTime.now()),
    ));
    return null;
  }

  /// The meal goes back to what was served.
  Future<void> removeLeftover(MealEntry meal) => updateMeal(meal.copyWith(clearLeftover: true));

  /// Food left on plates in [mealsInPeriod]: grams and values that were served but not eaten.
  static ({double grams, NutritionValues values, int meals}) notEaten(Iterable<MealEntry> mealsInPeriod) {
    var grams = 0.0;
    var count = 0;
    var values = NutritionValues.zero();
    for (final meal in mealsInPeriod) {
      if (meal.leftover == null) continue;
      count++;
      grams += meal.weightG - meal.eatenWeightG;
      values = values + leftoverNutrients(meal);
    }
    return (grams: grams, values: values, meals: count);
  }

  Future<void> deleteMeal(String id) async {
    final target = meals.where((m) => m.id == id).firstOrNull;
    if (target != null) {
      _lastDeletedMeal = target;
      _lastDeletedPhoto = await mealPhoto(id);
    }
    if (!account.isDemo) {
      await localDatabase.deleteMeal(id);
      await localDatabase.deleteMealPhoto(id).catchError((Object _) {});
    }
    if (_syncing && target != null) unawaited(healthSync.deleteMeal(target));
    _photoCache.remove(id);
    meals = meals.where((meal) => meal.id != id).toList();
    notifyListeners();
    unawaited(refreshRecommendations());
  }

  /// Changes how many pieces or cups a saved meal is; grams and nutrients follow.
  Future<void> setMealPieceCount(MealEntry meal, int count) => updateMeal(meal.withPieceCount(count));

  /// Changes how many pieces or cups are on the result screen before saving.
  Future<RecognitionResult?> setDraftPieceCount(int count) async {
    final current = lastRecognition;
    if (current == null) return null;
    final applied = await _applyResult(current.withPieceCount(count));
    notifyListeners();
    return applied;
  }

  // Apple Health
  bool healthSyncOn = false;
  bool get _syncing => healthSyncOn && !account.isDemo && !inShowcase;

  /// Turning on asks permission first; returns whether sync is on afterwards.
  Future<bool> setHealthSync(bool on) async {
    if (inShowcase) return false; // Sample meals must never reach Apple Health.
    if (on && !await healthSync.requestPermission()) return false;
    healthSyncOn = on;
    notifyListeners();
    if (!account.isDemo) await localDatabase.saveSetting('health_sync', on ? '1' : '0');
    if (on) await syncFromHealth();
    return on;
  }

  /// Brings in weigh-ins from the last 90 days that the weight log does not already have.
  Future<void> syncFromHealth() async {
    if (!_syncing) return;
    final since = DateTime.now().subtract(const Duration(days: 90));
    for (final w in await healthSync.readWeights(since)) {
      final day = DateTime(w.measuredOn.year, w.measuredOn.month, w.measuredOn.day);
      final known = weightEntries.any((e) =>
          DateTime(e.measuredOn.year, e.measuredOn.month, e.measuredOn.day) == day && (e.weightKg - w.weightKg).abs() < 0.05);
      if (!known) await saveWeightEntry(id: w.id, measuredOn: w.measuredOn, weightKg: w.weightKg);
    }
    if (!diabetes.hasDiabetes) return;
    var added = false;
    for (final r in await healthSync.readGlucose(since)) {
      // The same reading typed by hand, or brought in before, is not added twice.
      final known = glucoseReadings.any((g) =>
          g.id == r.id || ((g.mgdl - r.mgdl).abs() < 1 && g.at.difference(r.at).abs() <= const Duration(minutes: 10)));
      if (known) continue;
      glucoseReadings = [...glucoseReadings, r];
      await localDatabase.saveGlucose(r);
      added = true;
    }
    if (added) {
      glucoseReadings.sort((a, b) => a.at.compareTo(b.at));
      notifyListeners();
    }
  }

  // Blood sugar (diabetes mode). A plain log: no ranges, averages, alerts or advice.
  List<GlucoseReading> glucoseReadings = [];
  GlucoseUnit glucoseUnit = GlucoseUnit.mgdl;

  Future<void> setGlucoseUnit(GlucoseUnit unit) async {
    glucoseUnit = unit;
    notifyListeners();
    if (!account.isDemo) await localDatabase.saveSetting('glucose_unit', unit.name);
  }

  /// [value] is in the user's unit; it is stored in mg/dL.
  Future<GlucoseReading> addGlucose(double value, {required GlucoseTag tag, DateTime? at}) async {
    final reading = GlucoseReading(
      id: 'glucose-${DateTime.now().microsecondsSinceEpoch}',
      mgdl: glucoseUnit.toMgdl(value),
      at: at ?? DateTime.now(),
      tag: tag,
    );
    glucoseReadings = [...glucoseReadings, reading]..sort((a, b) => a.at.compareTo(b.at));
    notifyListeners();
    if (!account.isDemo) await localDatabase.saveGlucose(reading);
    return reading;
  }

  Future<void> deleteGlucose(String id) async {
    glucoseReadings = glucoseReadings.where((r) => r.id != id).toList();
    notifyListeners();
    if (!account.isDemo) await localDatabase.deleteGlucose(id);
  }

  /// Readings that belong to [meal], oldest first.
  List<GlucoseReading> readingsForMeal(MealEntry meal) =>
      glucoseReadings.where((r) => mealForReading(r, meals)?.id == meal.id).toList();

  // Water
  List<WaterEntry> waterEntries = [];

  /// A goal the user typed, which wins over the one from body weight.
  double? waterGoalSetMl;

  double get waterGoalMl => waterGoalSetMl ?? waterGoalFromWeight(bodyProfile?.weightKg);

  Future<void> setWaterGoal(double ml) async {
    waterGoalSetMl = ml;
    notifyListeners();
    if (!account.isDemo) await localDatabase.saveSetting('water_goal_ml', ml.toString());
  }

  /// Water on the diary day [day]; in Ramadan mode the day runs noon to noon, so iftar to suhoor counts together.
  double waterForDate(DateTime day) =>
      waterEntries.where((e) => diaryDayOf(e.at) == day).fold(0.0, (sum, e) => sum + e.ml);

  Future<WaterEntry> addWater(double ml, {DateTime? at}) async {
    final entry = WaterEntry(id: 'water-${DateTime.now().microsecondsSinceEpoch}', ml: ml, at: at ?? DateTime.now());
    waterEntries = [...waterEntries, entry];
    notifyListeners();
    if (!account.isDemo) await localDatabase.saveWater(entry);
    if (_syncing) unawaited(healthSync.writeWater(entry));
    return entry;
  }

  Future<void> deleteWater(String id) async {
    final entry = waterEntries.where((e) => e.id == id).firstOrNull;
    if (_syncing && entry != null) unawaited(healthSync.deleteWater(entry));
    waterEntries = waterEntries.where((e) => e.id != id).toList();
    notifyListeners();
    if (!account.isDemo) await localDatabase.deleteWater(id);
  }

  /// Copies every meal of the diary day [day] to today, keeping each meal's time of day (and the
  /// noon-to-noon day in Ramadan mode). Returns how many meals were copied.
  Future<int> copyDayToToday(DateTime day) async {
    final source = mealsForDate(day)..sort((a, b) => a.eatenAt.compareTo(b.eatenAt));
    if (source.isEmpty) return 0;
    final shift = today.difference(DateTime(day.year, day.month, day.day));
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final copies = <MealEntry>[];
    for (var i = 0; i < source.length; i++) {
      final copy = source[i].copiedAs('meal-copy-$stamp-$i', source[i].eatenAt.add(shift));
      final photo = await mealPhoto(source[i].id);
      if (account.isDemo) {
        if (photo != null) _sessionPhotos[copy.id] = photo;
      } else {
        await localDatabase.insertMealEntry(copy);
        if (photo != null) {
          _photoCache[copy.id] = photo;
          await localDatabase.saveMealPhoto(copy.id, photo).catchError((Object _) {});
        }
      }
      copies.add(copy);
    }
    meals = [...copies, ...meals]..sort((a, b) => b.eatenAt.compareTo(a.eatenAt));
    if (_syncing) {
      for (final copy in copies) {
        unawaited(healthSync.writeMeal(copy));
      }
    }
    notifyListeners();
    unawaited(refreshRecommendations());
    return copies.length;
  }

  Future<MealEntry?> undoLastDelete() async {
    final restored = _lastDeletedMeal;
    if (restored == null) return null;
    _lastDeletedMeal = null;
    final photo = _lastDeletedPhoto;
    _lastDeletedPhoto = null;
    if (!account.isDemo) {
      await localDatabase.insertMealEntry(restored);
      if (photo != null) await localDatabase.saveMealPhoto(restored.id, photo).catchError((Object _) {});
    }
    if (photo != null) _photoCache[restored.id] = photo;
    meals = [restored, ...meals.where((m) => m.id != restored.id)]
      ..sort((a, b) => b.eatenAt.compareTo(a.eatenAt));
    notifyListeners();
    unawaited(refreshRecommendations());
    return restored;
  }

  Future<void> updateGoals(NutritionGoals value) async {
    goals = value;
    if (!account.isDemo) {
      await localDatabase.saveGoals(value);
      if (isApiOnline) {
        try {
          await apiService.saveGoalsOnServer(value);
        } catch (_) {}
      }
    }
    notifyListeners();
    unawaited(refreshRecommendations());
  }

  Future<void> updateHealthProfile(HealthProfile value) async {
    healthProfile = value;
    if (!account.isDemo) {
      await localDatabase.saveHealthProfile(value);
      if (isApiOnline) {
        try {
          await apiService.saveHealthProfile(value);
        } catch (_) {}
      }
    }
    notifyListeners();
    await refreshRecommendations();
  }

  Future<void> refreshRecommendations() async {
    if (recommendationsBusy) return;
    recommendationsBusy = true;
    notifyListeners();
    try {
      final result = await apiService.recommendMeals(
        profile: healthProfile,
        recentMeals: meals,
        offlineOnly: !isApiOnline,
        isAr: isAr,
      );
      mealSuggestions = result.suggestions;
      recommendationDisclaimer = result.disclaimer;
      recommendationsOffline = result.offline;
    } finally {
      recommendationsBusy = false;
      notifyListeners();
    }
  }

  void acknowledgeAlert(String alertId) {
    alerts = alerts
        .map((a) => a.id == alertId ? a.copyWith(acknowledged: true, read: true) : a)
        .toList();
    _rememberAlertStates();
    notifyListeners();
  }

  void markAllAlertsRead() {
    alerts = alerts.map((a) => a.copyWith(read: true)).toList();
    _rememberAlertStates();
    notifyListeners();
  }

  void _rememberAlertStates() {
    if (account.isDemo) return;
    unawaited(localDatabase.updateAlertStates(alerts).catchError((Object _) {}));
  }

  /// Generates a safe CSV export of logged meals (S47, AT-38: prevents spreadsheet formula injection).
  String exportMealsCsv({int days = 90}) {
    String safeCell(String raw) {
      var cleaned = raw.replaceAll('"', '""');
      if (cleaned.startsWith('=') ||
          cleaned.startsWith('+') ||
          cleaned.startsWith('-') ||
          cleaned.startsWith('@')) {
        cleaned = "'$cleaned";
      }
      return '"$cleaned"';
    }

    final buffer = StringBuffer();
    buffer.writeln(
      'Date,Time,Meal Type,Food (EN),Food (AR),Portion (g),Left (g),Portion Source,Verification,Calories (kcal),Protein (g),Carbs (g),Fat (g),Sugar (g),Free sugar (g),Fiber (g),Sodium (mg),Potassium (mg),Notes',
    );
    final cutoff = DateTime.now().subtract(Duration(days: days));
    for (final meal in meals.where((m) => m.eatenAt.isAfter(cutoff))) {
      final local = meal.eatenAt.toLocal();
      final n = meal.nutrients;
      buffer.writeln([
        safeCell(DateFormat('yyyy-MM-dd').format(local)),
        safeCell(DateFormat('HH:mm').format(local)),
        safeCell(meal.mealType),
        safeCell(meal.nameEn),
        safeCell(meal.nameAr),
        meal.weightG.toStringAsFixed(1),
        (meal.leftover?.grams ?? 0).toStringAsFixed(1),
        safeCell(meal.portionSource.name),
        safeCell(meal.verificationStatus),
        n.calories.toStringAsFixed(0),
        n.protein.toStringAsFixed(1),
        n.carbohydrates.toStringAsFixed(1),
        n.fat.toStringAsFixed(1),
        n.sugar.toStringAsFixed(1),
        n.freeSugar?.toStringAsFixed(1) ?? '',
        n.fiber.toStringAsFixed(1),
        n.sodium.toStringAsFixed(0),
        n.potassium.toStringAsFixed(0),
        safeCell(meal.notes),
      ].join(','));
    }
    return buffer.toString();
  }
}
