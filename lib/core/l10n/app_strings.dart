import '../../features/call_recorder/domain/entity/call_state.dart';
import '../../features/call_recorder/domain/entity/recorder_settings.dart';
import '../../features/call_recorder/domain/entity/recording_entity.dart';

/// Complete English & colloquial Egyptian Arabic (`مصري`) UI strings.
class AppStrings {
  const AppStrings._({required this.isArabic});

  final bool isArabic;

  factory AppStrings.of(bool isArabic) => AppStrings._(isArabic: isArabic);

  // ── Shared / General ──────────────────────────────────────────────────────
  String get retry => isArabic ? 'حاول تاني' : 'Retry';
  String get backTooltip => isArabic ? 'رجوع' : 'Back';
  String get cancel => isArabic ? 'إلغاء' : 'Cancel';
  String get unknownCaller => isArabic ? 'رقم غير معروف' : 'Unknown Caller';

  // ── Call State Pills ──────────────────────────────────────────────────────
  String callStateLabel(CallState callState) => switch (callState) {
        CallState.ringing => isArabic ? 'بيرن' : 'Ringing',
        CallState.offhook => isArabic ? 'في مكالمة' : 'In call',
        CallState.idle => isArabic ? 'مستعد' : 'Idle',
        CallState.unknown => isArabic ? 'غير معروف' : 'Unknown',
      };

  // ── Home / Call Recorder ──────────────────────────────────────────────────
  String get recordingsTooltip => isArabic ? 'التسجيلات' : 'Recordings';
  String get setupTooltip =>
      isArabic ? 'إعدادات المحرك والتجهيز' : 'Engine Setup & Settings';

  String get triggerIdleLabel => isArabic ? 'تفعيل' : 'ARM';
  String get triggerArmedLabel => isArabic ? 'مفعّل' : 'ARMED';
  String get triggerStopLabel => isArabic ? 'إيقاف' : 'STOP';

  String get triggerIdleSemantics =>
      isArabic ? 'تفعيل مسجّل المكالمات' : 'Tap to arm call recorder';
  String get triggerArmedSemantics => isArabic
      ? 'المسجّل مفعّل ومنتظر مكالمة'
      : 'Recorder armed and waiting for call';
  String get triggerStopSemantics =>
      isArabic ? 'إيقاف التسجيل' : 'Stop recording';

  String get statusIdleHeadline =>
      isArabic ? 'دوس لتفعيل المسجّل' : 'Tap to arm recorder';
  String get statusArmedHeadline =>
      isArabic ? 'مفعّل • في انتظار مكالمة' : 'Armed • Waiting for call';
  String get statusRecordingWord => isArabic ? 'بيسجّل' : 'Recording';
  String get statusErrorHeadline =>
      isArabic ? 'خطأ في المسجّل' : 'Recorder error';

  String get subIdle => isArabic
      ? 'فعّل قبل أو أثناء المكالمة.\nشغّال في الخلفية على أندرويد 10–15+.'
      : 'Arm before or during a call.\nRuns in background on Android 10–15+.';
  String get subArmedOem => isArabic
      ? 'في انتظار انتهاء المكالمة للاستيراد التلقائي'
      : 'Waiting for call end to auto-import from OEM folder';
  String get subArmedAuto => isArabic
      ? 'في انتظار مكالمة واردة أو صادرة'
      : 'Listening for incoming or outgoing call connect';
  String get subArmedManual => isArabic
      ? 'دوس تسجيل من الإشعار لما المكالمة تفتح'
      : 'Tap Record in the notification when connected';
  String get subRecordingFallback =>
      isArabic ? 'دوس الزر لإيقاف التسجيل' : 'Tap button to stop recording';
  String get subErrorFallback =>
      isArabic ? 'حصل خطأ في المسجّل' : 'Recorder encountered an error';

  String get speakerOn => isArabic ? 'السبيكر شغّال' : 'Speaker On';
  String get speakerOff => isArabic ? 'السبيكر مقفول' : 'Speaker Off';

  String get helperActiveChip => isArabic ? 'المساعد شغّال' : 'Helper Active';
  String get wirelessActiveChip =>
      isArabic ? 'ديجيتال • صوتين' : 'Digital 2-Way';

  String get silencedFallbackNote => isArabic
      ? 'لو المايك اتكتم، السبيكر هيشتغل تلقائي'
      : 'If mic is muted, speaker enables automatically';

  String get permissionsBannerLabel => isArabic
      ? 'محتاج أذونات المكالمات والمايك للتسجيل.'
      : 'Phone & microphone permissions required.';
  String get grantAction => isArabic ? 'سماح' : 'Grant';
  String get setupAction => isArabic ? 'تجهيز' : 'Setup';

  String pendingStepsBanner(int count) {
    if (isArabic) {
      return count == 1
          ? 'باقي خطوة واحدة لأفضل تسجيل بدون روت'
          : 'باقي $count خطوات موصى بها لأفضل تسجيل بدون روت';
    }
    return '$count recommended step${count == 1 ? '' : 's'} left for best non-root capture';
  }

  String lastCallLabel(String caller) =>
      isArabic ? 'آخر مكالمة • $caller' : 'Last call • $caller';

  // ── Strategy / Mode Labels ────────────────────────────────────────────────
  String strategyChipLabel(RecordingStrategy strategy) => switch (strategy) {
        RecordingStrategy.hybrid => isArabic ? 'الوضع الهجين' : 'Hybrid Mode',
        RecordingStrategy.onDeviceOnly => isArabic ? 'التطبيق' : 'On-Device',
        RecordingStrategy.oemOnly => isArabic ? 'تسجيل الجهاز' : 'OEM Import',
      };

  String strategyShortLabel(RecordingStrategy strategy) => switch (strategy) {
        RecordingStrategy.hybrid => isArabic ? 'هجين' : 'Hybrid',
        RecordingStrategy.onDeviceOnly => isArabic ? 'التطبيق' : 'On-Device',
        RecordingStrategy.oemOnly => isArabic ? 'الجهاز' : 'OEM Only',
      };

  String audioSourceLabel(AudioSourceMode mode) => switch (mode) {
        AudioSourceMode.auto => isArabic ? 'تلقائي' : 'Auto',
        AudioSourceMode.digitalDual =>
          isArabic ? 'مسار مزدوج (الطرفين)' : 'Dual Track (2-Way)',
        AudioSourceMode.voiceRecognition =>
          isArabic ? 'تعرّف على الصوت' : 'Voice Recognition',
        AudioSourceMode.voiceCommunication =>
          isArabic ? 'اتصال صوتي' : 'Voice Communication',
        AudioSourceMode.voiceCall => isArabic ? 'مكالمة' : 'Voice Call',
        AudioSourceMode.camcorder => isArabic ? 'كاميرا' : 'Camcorder',
        AudioSourceMode.mic => isArabic ? 'المايك' : 'Mic',
      };

  String speakerFallbackLabel(SpeakerFallbackMode mode) => switch (mode) {
        SpeakerFallbackMode.off => isArabic ? 'مقفول' : 'Off',
        SpeakerFallbackMode.whenSilenced =>
          isArabic ? 'تلقائي عند الكتم' : 'Auto when muted',
        SpeakerFallbackMode.always => isArabic ? 'دايماً' : 'Always',
      };

  // ── Consent Modal ─────────────────────────────────────────────────────────
  String get consentTitle =>
      isArabic ? 'تفعيل مسجّل المكالمات؟' : 'Arm Call Recorder?';
  String get consentBody => isArabic
      ? 'هيفضل recordd مستعد ويبدأ التسجيل تلقائي أول ما المكالمة الجاية تتفتح.'
      : 'recordd will stand by and begin capturing audio automatically when your next call connects.';
  String get consentLegalNote => isArabic
      ? 'أنت مسؤول عن الالتزام بقوانين تسجيل المكالمات في بلدك وإبلاغ الطرف التاني عند اللزوم.'
      : 'You are responsible for following local call-recording consent laws and notifying other parties when required.';
  String get consentDecline => isArabic ? 'مش دلوقتي' : 'Not now';
  String get consentConfirm => isArabic ? 'تأكيد وتفعيل' : 'Confirm & Arm';

  // ── Recordings Library ────────────────────────────────────────────────────
  String get recordingsTitle => isArabic ? 'التسجيلات' : 'Recordings';
  String get syncOem => isArabic ? 'مزامنة الجهاز' : 'Sync OEM';
  String get filterAll => isArabic ? 'الكل' : 'All';
  String get filterOem => isArabic ? 'تسجيل الجهاز' : 'OEM Native';
  String get filterOnDevice => isArabic ? 'التطبيق' : 'On-Device';
  String get badgeOemNative => isArabic ? 'تسجيل أصلي' : 'OEM Native';
  String get badgeOnDevice => isArabic ? 'التطبيق' : 'On-Device';
  String get badgeSilenced => isArabic ? 'صوت مكتوم' : 'Silenced';
  String get deleteAction => isArabic ? 'مسح' : 'Delete';
  String get shareAction => isArabic ? 'مشاركة' : 'Share';
  String get emptyRecordings =>
      isArabic ? 'مفيش تسجيلات لسه.' : 'No recordings yet.';
  String get emptyFilteredRecordings => isArabic
      ? 'مفيش تسجيلات مطابقة للفلتر ده.'
      : 'No recordings match this filter.';
  String get deleteDialogTitle =>
      isArabic ? 'مسح التسجيل؟' : 'Delete Recording?';
  String get deleteDialogBody => isArabic
      ? 'الملف الصوتي هيتمسح نهائياً من الجهاز.'
      : 'This will permanently delete the audio file.';
  String get fileNotFoundMessage => isArabic
      ? 'ملف الصوت مش موجود على الجهاز.'
      : 'Audio file not found on device.';
  String get playbackErrorMessage => isArabic
      ? 'مش قادر يشغّل ملف الصوت ده.'
      : 'Unable to play this audio file.';
  String get searchRecordingsHint => isArabic
      ? 'ابحث بالاسم أو الرقم...'
      : 'Search by caller or number...';
  String get clearSearchTooltip => isArabic ? 'مسح البحث' : 'Clear search';
  String get emptySearchRecordings => isArabic
      ? 'مفيش تسجيلات مطابقة للبحث ده.'
      : 'No recordings match your search.';
  String recordingsCountLabel(int count) {
    if (isArabic) {
      if (count == 1) return 'تسجيل واحد';
      if (count == 2) return 'تسجيلين';
      return count <= 10 ? '$count تسجيلات' : '$count تسجيل';
    }
    return '$count recording${count == 1 ? '' : 's'}';
  }
  String get renameAction => isArabic ? 'تعديل الاسم' : 'Rename';
  String get renameDialogTitle =>
      isArabic ? 'تعديل اسم المتصل' : 'Edit Caller Label';
  String get renameFieldHint =>
      isArabic ? 'اكتب اسم أو وصف للمكالمة' : 'Enter caller name or label';
  String get saveAction => isArabic ? 'حفظ' : 'Save';
  String get recordingRenamedNotice =>
      isArabic ? 'تم تحديث اسم المتصل.' : 'Caller label updated.';
  String get recordingDeletedNotice =>
      isArabic ? 'تم مسح التسجيل.' : 'Recording deleted.';
  String get rewindTooltip => isArabic ? 'رجوع ١٠ ثواني' : 'Rewind 10 seconds';
  String get forwardTooltip =>
      isArabic ? 'تقديم ١٠ ثواني' : 'Forward 10 seconds';
  String get speedTooltip => isArabic ? 'سرعة التشغيل' : 'Playback speed';
  String shareText(String name, String formattedDate) => isArabic
      ? 'تسجيل مكالمة مع $name يوم $formattedDate'
      : 'Call recording with $name on $formattedDate';

  // ── Localized Banners & Notices ───────────────────────────────────────────
  String get permissionsRequiredBanner => isArabic
      ? 'لازم تسمح بأذونات المكالمات والمايك الأول.'
      : 'Phone and microphone permissions are required.';
  String get permissionsDeniedBanner => isArabic
      ? 'الأذونات اترفضت. فعّل المكالمات والمايك من معلومات التطبيق لو لزم.'
      : 'Permissions denied. Grant Phone & Mic access in App Info if needed.';
  String get wirelessPairingStartedBanner => isArabic
      ? 'وضع الإقران شغّال — افتح "إقران الجهاز برمز الإقران" واكتب الكود المكوّن من ٦ أرقام في الإشعار.'
      : 'Pairing active — tap "Pair device with pairing code" and enter the 6-digit code in the notification.';
  String get wirelessEngineStartedBanner => isArabic
      ? 'تم تشغيل محرك الصوت الرقمي — صوت الطرفين بيتسجّل بدقة.'
      : 'Digital 2-Way Engine active — both voices captured digitally.';
  String get wirelessPairedNotStartedBanner => isArabic
      ? 'تم الإقران بنجاح! فعّل تصحيح الأخطاء اللاسلكي ودوس تشغيل المحرك.'
      : 'Paired. Turn on Wireless Debugging and tap Start Engine.';
  String get wirelessEngineStoppedBanner => isArabic
      ? 'تم إيقاف محرك الصوت الرقمي.'
      : 'Digital 2-Way Engine stopped.';
  String get wirelessInvalidInputBanner => isArabic
      ? 'اكتب رقم منفذ صحيح (1–65535) وكود إقران مكوّن من ٦ أرقام.'
      : 'Enter a valid pairing port (1–65535) and 6-digit pairing code.';
  String oemFolderLinkedBanner(String label) => isArabic
      ? 'تم ربط فولدر الجهاز: $label'
      : 'Linked OEM folder: $label';
  String get oemSyncEmptyBanner => isArabic
      ? 'مفيش تسجيلات جديدة من الجهاز.'
      : 'No new OEM call recordings found.';
  String oemSyncImportedBanner(int count) {
    if (isArabic) {
      if (count == 1) return 'تم استيراد تسجيل واحد من الجهاز.';
      if (count == 2) return 'تم استيراد تسجيلين من الجهاز.';
      return count <= 10
          ? 'تم استيراد $count تسجيلات من الجهاز.'
          : 'تم استيراد $count تسجيل من الجهاز.';
    }
    return 'Imported $count OEM native recording${count == 1 ? '' : 's'}.';
  }
  String recordingSavedBanner({
    required bool isOem,
    required bool wasSilenced,
    required bool isLive,
  }) {
    if (isOem) {
      return isArabic
          ? (isLive
              ? 'تم استيراد تسجيل الجهاز تلقائي.'
              : 'تم استيراد تسجيل الجهاز.')
          : (isLive
              ? 'Auto-imported OEM native recording.'
              : 'Imported OEM native recording.');
    }
    if (wasSilenced) {
      return isArabic
          ? 'تم حفظ التسجيل (تحذير: أندرويد كتم المايك).'
          : (isLive
              ? 'Recording saved (warning: mic muted by Android).'
              : 'Recording saved (warning: OS muted mic).');
    }
    return isArabic
        ? 'تم حفظ التسجيل.'
        : (isLive ? 'Call recording saved.' : 'Recording saved.');
  }
  String get genericErrorBanner => isArabic
      ? 'حصل خطأ غير متوقع. حاول تاني.'
      : 'Something went wrong. Please try again.';

  // ── Engine Setup & Settings ───────────────────────────────────────────────
  String get engineSetupTitle => isArabic ? 'إعدادات المحرك' : 'Engine Setup';
  String get languageLabel => isArabic ? 'اللغة' : 'Language';
  String get languageEnglish => 'English';
  String get languageArabic => 'مصري';

  String deviceMeta(String androidRelease, int sdkInt, RecordingStrategy mode) {
    final modeText = strategyShortLabel(mode);
    return isArabic
        ? 'أندرويد $androidRelease (API $sdkInt) • بدون روت $modeText'
        : 'Android $androidRelease (API $sdkInt) • Non-root $modeText';
  }

  String get sectionNonRootSetup =>
      isArabic ? 'تجهيز المحرك بدون روت' : 'NON-ROOT ENGINE SETUP';
  String get wirelessEngineTitle => isArabic
      ? 'محرك الصوت الرقمي (الطرفين)'
      : 'Digital 2-Way Engine';
  String get wirelessEngineSubtitle => isArabic
      ? 'مدمج داخل التطبيق بدون روت أو تطبيق تاني'
      : 'Built-in Wireless Debugging capture — no second app needed';
  String get wirelessActiveBadge =>
      isArabic ? 'شغّال • صوتين' : 'Active • 2-Way';
  String get wirelessPairingBadge =>
      isArabic ? 'جاري الإقران...' : 'Pairing...';
  String get wirelessReadyToStartBadge =>
      isArabic ? 'جاهز للتشغيل' : 'Ready to Start';
  String get wirelessNotPairedBadge =>
      isArabic ? 'غير مقترن' : 'Not Paired';
  String get wirelessAndroid11Badge => isArabic ? 'أندرويد 11+' : 'Android 11+';
  String get wirelessPairBtn => isArabic ? 'إقران الجهاز' : 'Pair Device';
  String get wirelessManualCodeBtn =>
      isArabic ? 'إدخال الكود يدوياً' : 'Enter Code Manually';
  String get wirelessStartBtn => isArabic ? 'تشغيل المحرك' : 'Start Engine';
  String get wirelessStopBtn => isArabic ? 'إيقاف المحرك' : 'Stop Engine';
  String get wirelessDevOptionsBtn =>
      isArabic ? 'خيارات المطوّر' : 'Dev Options';
  String get wirelessRepairBtn => isArabic ? 'إعادة الإقران' : 'Re-pair';
  String get wirelessUnpairedGuide => isArabic
      ? '١. دوس "إقران الجهاز" لفتح خيارات المطوّر.\n٢. فعّل Wireless Debugging ← اختر "Pair device with pairing code".\n٣. اكتب الكود المكوّن من ٦ أرقام في إشعار recordd.'
      : '1. Tap Pair Device to open Developer Options.\n2. Turn on Wireless Debugging → Pair device with pairing code.\n3. Enter the 6-digit code in the Recordd notification.';
  String get wirelessPairingGuide => isArabic
      ? 'ابحثنا عن خدمة الإقران… افتح "Pair device with pairing code" واكتب الكود في الإشعار، أو دخّل المنفذ والكود يدوياً.'
      : 'Listening for Wireless Debugging… Tap "Pair device with pairing code" and reply in the notification, or enter port & code manually.';
  String get wirelessPairedStoppedGuide => isArabic
      ? 'بعد إعادة تشغيل الهاتف، فعّل Wireless Debugging ودوس "تشغيل المحرك".'
      : 'After a reboot, turn on Wireless Debugging and tap Start Engine.';
  String get wirelessUnsupportedGuide => isArabic
      ? 'الإقران اللاسلكي متاح على أندرويد 11 أو أحدث. استخدم مساعد صوت المكالمة بدلاً منه.'
      : 'Built-in Wireless Debugging requires Android 11+. Use Call Audio Helper below instead.';
  String get wirelessToggleTitle => isArabic
      ? 'استخدام المحرك الرقمي أولاً لتسجيل الطرفين'
      : 'Prefer built-in Digital 2-Way Engine';
  String get wirelessBluetoothActiveNote => isArabic
      ? 'المحرك الرقمي شغّال! الصوتين بيتسجّلوا ديجيتال بوضوح على السماعة العادية والبلوتوث.'
      : 'Digital 2-Way Engine is active — both voices are captured digitally, including on earpiece and Bluetooth headsets.';
  String get manualPairingTitle =>
      isArabic ? 'إقران يدوي بكود Wireless Debugging' : 'Manual Wireless Pairing';
  String get manualPairingSubtitle => isArabic
      ? 'اكتب رقم المنفذ (Port) والكود المكوّن من ٦ أرقام اللي ظاهرين في شاشة الإقران.'
      : 'Enter the pairing port and 6-digit code shown on the Android pairing screen.';
  String get manualPortLabel => isArabic ? 'رقم المنفذ (Port)' : 'Pairing Port';
  String get manualCodeLabel =>
      isArabic ? 'كود الإقران (٦ أرقام)' : '6-Digit Pairing Code';
  String get manualPairSubmitBtn => isArabic ? 'إقران وتشغيل' : 'Pair & Start';
  String get phoneMicTitle => isArabic ? 'المكالمات والمايك' : 'Phone & Mic';
  String get phoneMicSubtitle =>
      isArabic ? 'قراءة حالة المكالمة والتسجيل' : 'Call state and audio capture';
  String get phoneMicNotifSubtitle => isArabic
      ? 'حالة المكالمة، التسجيل والإشعارات'
      : 'Call state, audio capture & notifications';
  String get grantedBadge => isArabic ? 'مسموح' : 'Granted';

  String get helperTitle =>
      isArabic ? 'مساعد صوت المكالمة' : 'Call Audio Helper';
  String get helperSubtitle =>
      isArabic ? 'خدمة تسهيل الاستخدام' : 'Accessibility Service';
  String get requiredBadge => isArabic ? 'مطلوب' : 'Required';
  String get optionalBadge => isArabic ? 'اختياري' : 'Optional';
  String get activeBadge => isArabic ? 'شغّال' : 'Active';
  String get restrictedStep1 => isArabic
      ? '١. افتح معلومات التطبيق ← ⋮ ← السماح بالإعدادات المقيدة'
      : '1. Open App Info → ⋮ → Allow restricted settings';
  String get restrictedStep2 => isArabic
      ? '٢. فعّل recordd Call Audio Helper'
      : '2. Enable recordd Call Audio Helper';
  String get helperNormalGuide => isArabic
      ? 'فعّل "Recordd Call Audio Helper" لتقليل كتم المايك من النظام.'
      : 'Enable "recordd Call Audio Helper" to reduce OS mic muting.';
  String get appInfoBtn => isArabic ? 'معلومات التطبيق' : 'App Info';
  String get enableBtn => isArabic ? 'تفعيل' : 'Enable';

  String get batteryTitle =>
      isArabic ? 'بطارية بدون قيود' : 'Unrestricted Battery';
  String get batterySubtitle =>
      isArabic ? 'لمنع إغلاق التطبيق في الخلفية' : 'Prevent background kill';
  String get allowedBadge => isArabic ? 'مسموح' : 'Allowed';
  String get allowBtn => isArabic ? 'سماح' : 'Allow';

  String get sectionOemImport =>
      isArabic ? 'استيراد تسجيل الجهاز تلقائياً' : 'OEM NATIVE AUTO-IMPORT';
  String get linkedBadge => isArabic ? 'مربوط' : 'Linked';
  String get notLinkedBadge => isArabic ? 'غير مربوط' : 'Not linked';
  String get changeFolderBtn => isArabic ? 'تغيير الفولدر' : 'Change Folder';
  String get linkFolderBtn => isArabic ? 'ربط الفولدر' : 'Link Folder';
  String get syncNowBtn => isArabic ? 'مزامنة الآن' : 'Sync Now';
  String get unlinkBtn => isArabic ? 'فك الربط' : 'Unlink';
  String get recordingStrategyLabel =>
      isArabic ? 'طريقة التسجيل' : 'Recording Strategy';

  String get sectionAudioTuning =>
      isArabic ? 'ضبط محرك الصوت' : 'AUDIO ENGINE TUNING';
  String get autoRecordTitle => isArabic
      ? 'تسجيل تلقائي أول ما المكالمة تفتح'
      : 'Auto-record when call connects';
  String get askConsentTitle => isArabic
      ? 'تأكيد الموافقة قبل التفعيل'
      : 'Ask consent before arming';
  String get audioSourceTitle => isArabic ? 'مصدر الصوت' : 'Audio Source';
  String get speakerFallbackTitle =>
      isArabic ? 'تحويل للسبيكر' : 'Speaker Fallback';
  String get voiceBoostTitle =>
      isArabic ? 'تقوية الصوت (Auto-Gain)' : 'Voice Boost (Auto-Gain)';

  String get nonRootBluetoothNote => isArabic
      ? 'أندرويد بدون روت يمنع تسجيل صوت الطرف التاني عبر البلوتوث أو السماعات السلك؛ استخدم السماعة العادية أو السبيكر التلقائي لأفضل جودة.'
      : 'Non-root Android restricts capturing remote call audio over Bluetooth or wired headsets; use earpiece or speakerphone fallback for clearest two-way capture.';

  // ── Formatting Helpers ────────────────────────────────────────────────────
  static const List<String> _enMonths = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static const List<String> _arMonths = <String>[
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  /// Deterministic timestamp formatting without requiring `intl` locale init.
  /// Example EN: `Dec 24 • 3:12 AM`
  /// Example AR: `24 ديسمبر • 3:12 ص`
  String formatTimestamp(DateTime dt) {
    final monthIndex = (dt.month - 1).clamp(0, 11);
    final isAm = dt.hour < 12;
    final hour12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, '0');

    if (isArabic) {
      final period = isAm ? 'ص' : 'م';
      return '${dt.day} ${_arMonths[monthIndex]} • $hour12:$minute $period';
    }
    final period = isAm ? 'AM' : 'PM';
    return '${_enMonths[monthIndex]} ${dt.day} • $hour12:$minute $period';
  }

  /// Displays concise audio container metadata (`M4A • 16 kHz`, `WAV • 16 kHz`).
  static String audioFormatLabel(String filePath, RecordingSource source) {
    final dot = filePath.lastIndexOf('.');
    final ext = (dot >= 0 && dot < filePath.length - 1)
        ? filePath.substring(dot + 1).toUpperCase()
        : 'M4A';
    if (source == RecordingSource.onDevice) {
      return '$ext • 16 kHz';
    }
    return ext;
  }
}
