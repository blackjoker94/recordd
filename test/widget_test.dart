import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/core/di/service_locator.dart';
import 'package:recordd/core/l10n/app_locale_cubit.dart';
import 'package:recordd/core/preferences/app_preferences_repo.dart';
import 'package:recordd/features/call_recorder/domain/entity/call_state.dart';
import 'package:recordd/features/call_recorder/domain/entity/device_diagnostics.dart';
import 'package:recordd/features/call_recorder/domain/entity/recording_entity.dart';
import 'package:recordd/features/call_recorder/domain/repo/call_recorder_repo.dart';
import 'package:recordd/features/call_recorder/domain/repo/recordings_repo.dart';
import 'package:recordd/features/call_recorder/presentation/cubit/call_recorder_cubit.dart';
import 'package:recordd/features/recordings/presentation/cubit/recordings_cubit.dart';
import 'package:recordd/features/recordings/presentation/widgets/waveform_scrubber.dart';
import 'package:recordd/main.dart';

import 'core/l10n/app_locale_cubit_test.dart';
import 'features/call_recorder/presentation/call_recorder_cubit_test.dart';

void main() {
  late FakeCallRecorderRepo callRepo;
  late FakeRecordingsRepo recRepo;
  late FakeAppPreferencesRepo prefsRepo;

  setUp(() async {
    await getIt.reset();
    callRepo = FakeCallRecorderRepo();
    recRepo = FakeRecordingsRepo();
    prefsRepo = FakeAppPreferencesRepo(
      stored: AppLanguage.english,
      onboardingCompleted: true,
    );

    getIt.registerSingleton<AppPreferencesRepo>(prefsRepo);
    getIt.registerSingleton<CallRecorderRepo>(callRepo);
    getIt.registerSingleton<RecordingsRepo>(recRepo);
    getIt.registerFactory<AppLocaleCubit>(
      () => AppLocaleCubit(
        getIt<AppPreferencesRepo>(),
        systemLanguageCodeProvider: () => 'en',
      ),
    );
    getIt.registerFactory<CallRecorderCubit>(
      () => CallRecorderCubit(
        callRecorderRepo: getIt<CallRecorderRepo>(),
        recordingsRepo: getIt<RecordingsRepo>(),
        preferencesRepo: getIt<AppPreferencesRepo>(),
      ),
    );
    getIt.registerFactory<RecordingsCubit>(
      () => RecordingsCubit(
        recordingsRepo: getIt<RecordingsRepo>(),
        callRecorderRepo: getIt<CallRecorderRepo>(),
      ),
    );
  });

  tearDown(() async {
    await callRepo.controller.close();
    await getIt.reset();
  });

  testWidgets('RecorddApp smoke test renders plain-language home screen',
      (WidgetTester tester) async {
    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('Tap to turn on recording'), findsOneWidget);
    expect(find.text('Turn On'), findsOneWidget);
  });

  testWidgets('first launch shows 4-step Onboarding Wizard and finishes armed',
      (WidgetTester tester) async {
    prefsRepo.onboardingCompleted = false;
    callRepo.diagnostics = callRepo.diagnostics.copyWith(
      isAccessibilityEnabled: false,
      isBatteryOptimizationIgnored: false,
      hasPhonePermission: true,
      hasAudioPermission: true,
      hasNotificationPermission: true,
      isWirelessEngineSupported: true,
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    // Step 1: Welcome
    expect(find.text('Welcome to recordd'), findsOneWidget);
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    // Step 2: Permissions
    expect(find.text('Allow essential permissions'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Step 3: Choose Recording Mode (pick Quick Start Basic to skip picker/sheet)
    expect(find.text('Choose how to record calls'), findsOneWidget);
    expect(find.text('Phone Built-in Recorder'), findsOneWidget);
    expect(find.text('HD Two-Way Recording'), findsOneWidget);
    await tester.tap(find.text('Quick Start (Basic)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Step 4: Finish & Turn On (armed state animates a continuous pulse ring)
    expect(find.text('One last step to stay reliable'), findsOneWidget);
    expect(
      find.textContaining('local call-recording consent laws'),
      findsOneWidget,
    );
    await tester.tap(find.text('Finish & Turn On'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(prefsRepo.onboardingCompleted, isTrue);
    expect(callRepo.armed, isTrue);
    expect(callRepo.settings.askConsentBeforeArming, isFalse);
    expect(find.text('Ready • Listening for calls'), findsOneWidget);
  });

  testWidgets(
      'consent modal appears before turning on and supports "Don\'t ask me again"',
      (WidgetTester tester) async {
    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Turn On'));
    await tester.pumpAndSettle();

    expect(find.text('Turn On Call Recording?'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
    expect(find.text("Don't ask me again"), findsOneWidget);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(callRepo.armed, isFalse);

    await tester.tap(find.text('Turn On'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Don't ask me again"));
    await tester.pump();
    await tester.tap(find.text('Turn On').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(callRepo.armed, isTrue);
    expect(callRepo.settings.askConsentBeforeArming, isFalse);
    expect(find.text('Ready • Listening for calls'), findsOneWidget);
  });

  testWidgets('home screen shows post-reboot recovery banner and dismisses it',
      (WidgetTester tester) async {
    callRepo.diagnostics = callRepo.diagnostics.copyWith(
      isWirelessEngineSupported: true,
      isWirelessPaired: true,
      isWirelessEngineRunning: false,
      wasArmedBeforeReboot: true,
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    expect(
      find.text('Phone restarted — tap to reactivate HD recording'),
      findsOneWidget,
    );
    expect(find.text('Reactivate'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(callRepo.clearRebootReminderCalled, isTrue);
    expect(
      find.text('Phone restarted — tap to reactivate HD recording'),
      findsNothing,
    );
  });

  testWidgets('stopping HD engine without reboot does not show false reboot banner',
      (WidgetTester tester) async {
    callRepo.diagnostics = callRepo.diagnostics.copyWith(
      isWirelessEngineSupported: true,
      isWirelessPaired: true,
      isWirelessEngineRunning: false,
      wasArmedBeforeReboot: false,
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    expect(
      find.text('Phone restarted — tap to reactivate HD recording'),
      findsNothing,
    );
  });

  testWidgets('SetupHealthSheet Fix button opens HD Two-Way setup sheet cleanly',
      (WidgetTester tester) async {
    callRepo.diagnostics = callRepo.diagnostics.copyWith(
      isAccessibilityEnabled: false,
      isWirelessEngineSupported: true,
      isWirelessPaired: false,
      isWirelessEngineRunning: false,
      clearOemFolder: true,
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Tap to check'));
    await tester.pumpAndSettle();
    expect(find.text('Setup Health Check'), findsOneWidget);

    await tester.tap(find.text('Fix'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Set Up HD Two-Way'), findsOneWidget);
  });

  testWidgets('quick_arm launch action respects consent dialog instead of bypassing it',
      (WidgetTester tester) async {
    callRepo.pendingLaunchAction = 'quick_arm';

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    expect(find.text('Turn On Call Recording?'), findsOneWidget);
    expect(callRepo.armed, isFalse);
  });

  testWidgets('home screen shows last captured mini-bar when setup is optimal',
      (WidgetTester tester) async {
    recRepo.storage['rec_latest'] = RecordingEntity(
      id: 'rec_latest',
      filePath: '/storage/rec_latest.m4a',
      timestamp: DateTime(2026, 12, 24, 3, 12),
      durationMs: 258000,
      callerName: 'Sarah Jenkins',
      source: RecordingSource.oemNative,
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    expect(find.text('Last call • Sarah Jenkins'), findsOneWidget);
    expect(find.text('04:18'), findsOneWidget);
  });

  testWidgets('home screen shows plain capture label during recording',
      (WidgetTester tester) async {
    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    callRepo.controller.add(
      SnapshotStreamEvent(
        CallRecorderSnapshot(
          callState: CallState.offhook,
          engineStatus: RecorderEngineStatus.recording,
          callerName: 'Sarah Jenkins',
          callerNumber: '+20 100 123 4567',
          activeAudioSource: 'DIGITAL: VOICE_CALL',
          isSpeakerphoneOn: false,
          recordingStartedAtMs: DateTime.now()
              .subtract(const Duration(seconds: 12))
              .millisecondsSinceEpoch,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Stop'), findsOneWidget);
    expect(find.text('Speaker Off'), findsOneWidget);
    expect(find.text('HD 2-Way'), findsOneWidget);
  });

  testWidgets(
      'recordings screen hides Sync when unlinked and shows Improve Audio for muted call',
      (WidgetTester tester) async {
    recRepo.storage['muted_1'] = RecordingEntity(
      id: 'muted_1',
      filePath: '/storage/muted_1.m4a',
      timestamp: DateTime(2026, 12, 24, 3, 12),
      durationMs: 120000,
      callerName: 'Muted Caller',
      source: RecordingSource.onDevice,
      audioSourceUsed: 'VOICE_RECOGNITION',
      wasSilenced: true,
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Recordings'));
    await tester.pumpAndSettle();

    expect(find.text('Sync'), findsNothing);
    expect(find.text('App Recording'), findsWidgets);

    await tester.tap(find.text('Muted Caller'));
    await tester.pumpAndSettle();
    expect(find.text("Other caller wasn't heard clearly?"), findsOneWidget);
    expect(find.text('Improve Audio'), findsOneWidget);
  });

  testWidgets('recordings screen filters items and expands waveform scrubber',
      (WidgetTester tester) async {
    recRepo.storage['dev_1'] = RecordingEntity(
      id: 'dev_1',
      filePath: '/storage/dev_1.m4a',
      timestamp: DateTime(2026, 12, 24, 3, 12),
      durationMs: 258000,
      callerName: 'Sarah Jenkins',
      callerNumber: '+1 555-0194',
      source: RecordingSource.onDevice,
      audioSourceUsed: 'VOICE_RECOGNITION',
    );
    recRepo.storage['oem_1'] = RecordingEntity(
      id: 'oem_1',
      filePath: '/storage/oem_1.m4a',
      timestamp: DateTime(2026, 12, 23, 16, 45),
      durationMs: 664000,
      callerName: 'Marcus Vance',
      source: RecordingSource.oemNative,
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Recordings'));
    await tester.pumpAndSettle();

    expect(find.text('Sarah Jenkins'), findsOneWidget);
    expect(find.text('Marcus Vance'), findsOneWidget);

    await tester.tap(find.text('Sarah Jenkins'));
    await tester.pumpAndSettle();
    expect(find.byType(WaveformScrubber), findsOneWidget);

    await tester.tap(find.text('Phone Recorder').first);
    await tester.pumpAndSettle();
    expect(find.text('Marcus Vance'), findsOneWidget);
    expect(find.text('Sarah Jenkins'), findsNothing);
  });

  testWidgets('settings switches language to Egyptian Arabic RTL',
      (WidgetTester tester) async {
    callRepo.diagnostics = const DeviceDiagnostics(
      manufacturer: 'Samsung',
      brand: 'samsung',
      model: 'SM-S928B',
      sdkInt: 35,
      androidRelease: '15',
      isAccessibilityEnabled: false,
      isBatteryOptimizationIgnored: false,
      hasPhonePermission: true,
      hasAudioPermission: true,
      hasNotificationPermission: true,
      hasCallLogPermission: true,
      hasContactsPermission: true,
      suggestedOemFolderPath: 'Recordings/Call',
      suggestedOemBrandLabel: 'Samsung Phone',
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    await tester.tap(find.text('مصري'));
    await tester.pumpAndSettle();

    expect(find.text('الإعدادات'), findsOneWidget);
    final dir = Directionality.of(
      tester.element(find.text('الإعدادات')),
    );
    expect(dir, TextDirection.rtl);
    expect(prefsRepo.stored, AppLanguage.arabic);
    expect(callRepo.lastLanguageSet, 'ar');
  });

  testWidgets('settings hides Advanced controls by default and expands on tap',
      (WidgetTester tester) async {
    callRepo.diagnostics = const DeviceDiagnostics(
      manufacturer: 'Samsung',
      brand: 'samsung',
      model: 'SM-A245F',
      sdkInt: 34,
      androidRelease: '14',
      isAccessibilityEnabled: false,
      isBatteryOptimizationIgnored: true,
      isWirelessEngineSupported: true,
      isWirelessPaired: true,
      isWirelessEngineRunning: true,
      hasPhonePermission: true,
      hasAudioPermission: true,
      hasNotificationPermission: true,
      hasCallLogPermission: true,
      hasContactsPermission: true,
      suggestedOemFolderPath: 'Recordings/Call',
      suggestedOemBrandLabel: 'Samsung Phone',
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Advanced Settings'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Advanced Settings'), findsOneWidget);
    expect(find.text('Audio Source').hitTestable(), findsNothing);

    await tester.tap(find.text('Advanced Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Audio Source'),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('Audio Source'), findsOneWidget);
    expect(find.text('Optional'), findsOneWidget);
  });

  testWidgets('guided wireless setup sheet shows Wi-Fi & Samsung Developer Options gates',
      (WidgetTester tester) async {
    callRepo.diagnostics = callRepo.diagnostics.copyWith(
      manufacturer: 'Samsung',
      brand: 'samsung',
      isWirelessEngineSupported: true,
      isWirelessPaired: false,
      isWirelessEngineRunning: false,
      isWifiConnected: false,
      isDeveloperOptionsEnabled: false,
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HD Two-Way Recording'));
    await tester.pumpAndSettle();

    expect(find.text('Set Up HD Two-Way'), findsOneWidget);
    expect(find.text('Open Wi-Fi'), findsOneWidget);
    expect(find.text('Unlock Developer Options'), findsOneWidget);
    expect(find.textContaining('Software information'), findsOneWidget);
    expect(find.text('Open About Phone'), findsOneWidget);
    expect(find.text('Enter code manually'), findsOneWidget);

    await tester.ensureVisible(find.text('Enter code manually'));
    await tester.tap(find.text('Enter code manually'));
    await tester.pumpAndSettle();

    expect(find.text('Enter Pairing Code Manually'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '37891');
    await tester.enterText(find.byType(TextField).at(1), '123 456');
    await tester.tap(find.text('Pair & Start').last);
    await tester.pumpAndSettle();

    expect(find.text('Enter Pairing Code Manually'), findsNothing);
  });

  testWidgets('recordings screen live search filters items and clears back to full list',
      (WidgetTester tester) async {
    recRepo.storage['dev_1'] = RecordingEntity(
      id: 'dev_1',
      filePath: '/storage/dev_1.m4a',
      timestamp: DateTime(2026, 12, 24, 3, 12),
      durationMs: 258000,
      callerName: 'Sarah Jenkins',
      callerNumber: '+1 555-0194',
      source: RecordingSource.onDevice,
    );
    recRepo.storage['oem_1'] = RecordingEntity(
      id: 'oem_1',
      filePath: '/storage/oem_1.m4a',
      timestamp: DateTime(2026, 12, 23, 16, 45),
      durationMs: 664000,
      callerName: 'Marcus Vance',
      source: RecordingSource.oemNative,
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Recordings'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Marcus');
    await tester.pumpAndSettle();

    expect(find.text('Marcus Vance'), findsOneWidget);
    expect(find.text('Sarah Jenkins'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    expect(find.text('Marcus Vance'), findsOneWidget);
    expect(find.text('Sarah Jenkins'), findsOneWidget);
  });

  testWidgets('recordings screen rename dialog updates caller label',
      (WidgetTester tester) async {
    recRepo.storage['dev_1'] = RecordingEntity(
      id: 'dev_1',
      filePath: '/storage/dev_1.m4a',
      timestamp: DateTime(2026, 12, 24, 3, 12),
      durationMs: 258000,
      callerName: 'Sarah Jenkins',
      source: RecordingSource.onDevice,
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Recordings'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sarah Jenkins'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Caller Label'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Sarah Client');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Sarah Client'), findsOneWidget);
    expect(recRepo.storage['dev_1']?.callerName, 'Sarah Client');
  });

  testWidgets('expanded recording player renders skip and playback speed controls',
      (WidgetTester tester) async {
    recRepo.storage['dev_1'] = RecordingEntity(
      id: 'dev_1',
      filePath: '/storage/dev_1.m4a',
      timestamp: DateTime(2026, 12, 24, 3, 12),
      durationMs: 258000,
      callerName: 'Sarah Jenkins',
      source: RecordingSource.onDevice,
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Recordings'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sarah Jenkins'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Rewind 10 seconds'), findsOneWidget);
    expect(find.byTooltip('Forward 10 seconds'), findsOneWidget);
    expect(find.text('1×'), findsOneWidget);

    await tester.tap(find.text('1×'));
    await tester.pumpAndSettle();
    expect(find.text('1.5×'), findsOneWidget);

    await tester.tap(find.text('1.5×'));
    await tester.pumpAndSettle();
    expect(find.text('2×'), findsOneWidget);
  });

  testWidgets(
      '360dp viewport renders Home, Settings, Health Sheet, and expanded >1h recording without overflow in EN and AR',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    recRepo.storage['long_1'] = RecordingEntity(
      id: 'long_1',
      filePath: '/storage/long_1.m4a',
      timestamp: DateTime(2026, 12, 24, 3, 12),
      durationMs: 3902000,
      callerName: 'Sarah Jenkins',
      callerNumber: '+20 100 123 4567',
      source: RecordingSource.onDevice,
      audioSourceUsed: 'DIGITAL: VOICE_CALL',
    );

    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Recordings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sarah Jenkins'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Check My Setup sheet
    await tester.tap(find.text('Check My Setup'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Switch to Egyptian Arabic RTL
    await tester.tap(find.text('مصري'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Expand Advanced Settings in Arabic
    await tester.scrollUntilVisible(
      find.text('إعدادات متقدمة'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('إعدادات متقدمة'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('التسجيلات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sarah Jenkins'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid double-tap on Turn On opens only a single consent dialog',
      (WidgetTester tester) async {
    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Turn On'));
    await tester.tap(find.text('Turn On'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.text('Turn On Call Recording?'), findsOneWidget);
  });
}
