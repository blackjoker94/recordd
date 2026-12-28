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
    prefsRepo = FakeAppPreferencesRepo();

    getIt.registerSingleton<AppPreferencesRepo>(prefsRepo);
    getIt.registerSingleton<CallRecorderRepo>(callRepo);
    getIt.registerSingleton<RecordingsRepo>(recRepo);
    getIt.registerFactory<AppLocaleCubit>(
      () => AppLocaleCubit(getIt<AppPreferencesRepo>()),
    );
    getIt.registerFactory<CallRecorderCubit>(
      () => CallRecorderCubit(
        callRecorderRepo: getIt<CallRecorderRepo>(),
        recordingsRepo: getIt<RecordingsRepo>(),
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

  testWidgets('RecorddApp smoke test renders armed-ready screen',
      (WidgetTester tester) async {
    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('Tap to arm recorder'), findsOneWidget);
    expect(find.text('ARM'), findsOneWidget);
  });

  testWidgets('consent modal appears before arming and supports decline/confirm',
      (WidgetTester tester) async {
    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('ARM'));
    await tester.pumpAndSettle();

    expect(find.text('Arm Call Recorder?'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
    expect(find.text('Confirm & Arm'), findsOneWidget);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(callRepo.armed, isFalse);

    await tester.tap(find.text('ARM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm & Arm'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(callRepo.armed, isTrue);
    expect(find.text('Armed • Waiting for call'), findsOneWidget);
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

  testWidgets('home screen shows recording state telemetry and speaker toggle',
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
          activeAudioSource: 'VOICE_RECOGNITION',
          isSpeakerphoneOn: false,
          recordingStartedAtMs:
              DateTime.now().subtract(const Duration(seconds: 12)).millisecondsSinceEpoch,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('STOP'), findsOneWidget);
    expect(find.text('Speaker Off'), findsOneWidget);
    expect(find.text('VOICE_RECOGNITION'), findsOneWidget);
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

    await tester.tap(find.text('OEM Native').first);
    await tester.pumpAndSettle();
    expect(find.text('Marcus Vance'), findsOneWidget);
    expect(find.text('Sarah Jenkins'), findsNothing);
  });

  testWidgets('engine setup switches language to Egyptian Arabic RTL',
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

    await tester.tap(find.byTooltip('Engine Setup & Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Engine Setup'), findsOneWidget);
    await tester.tap(find.text('مصري'));
    await tester.pumpAndSettle();

    expect(find.text('إعدادات المحرك'), findsOneWidget);
    final dir = Directionality.of(
      tester.element(find.text('إعدادات المحرك')),
    );
    expect(dir, TextDirection.rtl);
    expect(prefsRepo.stored, AppLanguage.arabic);
  });

  testWidgets('engine setup marks Call Audio Helper as Optional when Digital 2-Way Engine is active',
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

    await tester.tap(find.byTooltip('Engine Setup & Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Active • 2-Way'), findsOneWidget);
    expect(find.text('Optional'), findsOneWidget);
    expect(find.text('Required'), findsNothing);
  });

  testWidgets('engine setup shows unpaired controls and opens Manual Pairing Dialog',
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
      isWirelessPaired: false,
      isWirelessEngineRunning: false,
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

    await tester.tap(find.byTooltip('Engine Setup & Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Not Paired'), findsOneWidget);
    expect(find.text('Pair Device'), findsOneWidget);
    expect(find.text('Enter Code Manually'), findsOneWidget);

    await tester.tap(find.text('Enter Code Manually'));
    await tester.pumpAndSettle();

    expect(find.text('Manual Wireless Pairing'), findsOneWidget);
    // Invalid input shows inline error inside dialog and stays open.
    await tester.enterText(find.byType(TextField).at(0), '0');
    await tester.enterText(find.byType(TextField).at(1), '12');
    await tester.tap(find.text('Pair & Start'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a valid pairing port (1–65535) and 6-digit pairing code.'),
      findsOneWidget,
    );
    expect(find.text('Manual Wireless Pairing'), findsOneWidget);

    // Valid input submits and closes the dialog.
    await tester.enterText(find.byType(TextField).at(0), '37891');
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.tap(find.text('Pair & Start'));
    await tester.pumpAndSettle();

    expect(find.text('Manual Wireless Pairing'), findsNothing);
  });

  testWidgets('engine setup shows Ready to Start when paired but daemon is stopped',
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
      isWirelessEngineRunning: false,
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

    await tester.tap(find.byTooltip('Engine Setup & Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Ready to Start'), findsOneWidget);
    expect(find.text('Start Engine'), findsOneWidget);

    await tester.tap(find.text('Re-pair'));
    await tester.pumpAndSettle();
    expect(callRepo.startWirelessPairingCalled, isTrue);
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

  testWidgets('360dp viewport renders Home, Setup, and expanded >1h recording without overflow in EN and AR',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    recRepo.storage['long_1'] = RecordingEntity(
      id: 'long_1',
      filePath: '/storage/long_1.m4a',
      timestamp: DateTime(2026, 12, 24, 3, 12),
      durationMs: 3902000, // 1:05:02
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
    await tester.tap(find.byTooltip('Engine Setup & Settings'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('مصري'));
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

  testWidgets('rapid double-tap on ARM opens only a single consent dialog',
      (WidgetTester tester) async {
    await tester.pumpWidget(const RecorddApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('ARM'));
    await tester.tap(find.text('ARM'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.text('Arm Call Recorder?'), findsOneWidget);
  });
}
