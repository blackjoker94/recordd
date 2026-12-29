import '../../features/call_recorder/domain/entity/call_state.dart';
import '../../features/call_recorder/domain/entity/recorder_settings.dart';
import '../../features/call_recorder/domain/entity/recording_entity.dart';
import '../utils/device_setup_guide.dart';

/// Complete English & colloquial Egyptian Arabic (`مصري`) UI strings.
/// Written in calm, plain human language for everyday non-technical users.
class AppStrings {
  const AppStrings._({required this.isArabic});

  final bool isArabic;

  factory AppStrings.of(bool isArabic) => AppStrings._(isArabic: isArabic);

  // ── Shared / General ──────────────────────────────────────────────────────
  String get retry => isArabic ? 'حاول تاني' : 'Retry';
  String get backTooltip => isArabic ? 'رجوع' : 'Back';
  String get cancel => isArabic ? 'إلغاء' : 'Cancel';
  String get done => isArabic ? 'تمام' : 'Done';
  String get continueAction => isArabic ? 'كمّل' : 'Continue';
  String get skip => isArabic ? 'تخطي' : 'Skip';
  String get close => isArabic ? 'إغلاق' : 'Close';
  String get fixAction => isArabic ? 'إصلاح' : 'Fix';
  String get unknownCaller => isArabic ? 'رقم غير معروف' : 'Unknown Caller';

  // ── Call State Pills ──────────────────────────────────────────────────────
  String callStateLabel(CallState callState) => switch (callState) {
        CallState.ringing => isArabic ? 'بيرن' : 'Ringing',
        CallState.offhook => isArabic ? 'في مكالمة' : 'In call',
        CallState.idle => isArabic ? 'مستعد' : 'Ready',
        CallState.unknown => isArabic ? 'غير معروف' : 'Unknown',
      };

  // ── Home / Call Recorder ──────────────────────────────────────────────────
  String get recordingsTooltip => isArabic ? 'التسجيلات' : 'Recordings';
  String get setupTooltip => isArabic ? 'الإعدادات' : 'Settings';

  String get triggerIdleLabel => isArabic ? 'تشغيل' : 'Turn On';
  String get triggerArmedLabel => isArabic ? 'شغّال' : 'Ready';
  String get triggerStopLabel => isArabic ? 'إيقاف' : 'Stop';

  String get triggerIdleSemantics =>
      isArabic ? 'تشغيل تسجيل المكالمات' : 'Tap to turn on call recording';
  String get triggerArmedSemantics => isArabic
      ? 'التسجيل شغّال ومنتظر مكالمة'
      : 'Recording is ready and waiting for a call';
  String get triggerStopSemantics =>
      isArabic ? 'إيقاف التسجيل' : 'Stop recording';

  String get statusIdleHeadline =>
      isArabic ? 'دوس لتشغيل التسجيل' : 'Tap to turn on recording';
  String get statusArmedHeadline =>
      isArabic ? 'شغّال • في انتظار مكالمة' : 'Ready • Listening for calls';
  String get statusRecordingWord => isArabic ? 'بيسجّل' : 'Recording';
  String get statusErrorHeadline =>
      isArabic ? 'مشكلة في التسجيل' : 'Recording issue';

  String get subIdle => isArabic
      ? 'مكالمتك الجاية هتتسجّل تلقائي'
      : 'Your next phone call will be recorded automatically';
  String get subArmedOem => isArabic
      ? 'هيحفظ تسجيل التليفون تلقائي بعد المكالمة'
      : 'Will auto-save from your phone recorder after calls';
  String get subArmedAuto => isArabic
      ? 'أول ما المكالمة تفتح هيبدأ التسجيل لوحده'
      : 'Recording starts automatically when a call connects';
  String get subArmedManual => isArabic
      ? 'دوس تسجيل من الإشعار لما المكالمة تفتح'
      : 'Tap Record in the notification when connected';
  String get subRecordingFallback =>
      isArabic ? 'دوس الزر لإيقاف التسجيل' : 'Tap button to stop recording';
  String get subErrorFallback =>
      isArabic ? 'حصلت مشكلة في التسجيل' : 'Recorder encountered an issue';

  String get speakerOn => isArabic ? 'السبيكر شغّال' : 'Speaker On';
  String get speakerOff => isArabic ? 'السبيكر مقفول' : 'Speaker Off';

  String get helperActiveChip => isArabic ? 'صوت واضح مفعّل' : 'Audio Helper On';
  String get wirelessActiveChip =>
      isArabic ? 'HD الطرفين شغّال' : 'HD 2-Way Active';

  String get healthPillHdActive => isArabic
      ? 'HD الطرفين شغّال • دوس للفحص'
      : 'HD 2-Way Active • Tap to check';
  String get healthPillPhoneRecorder => isArabic
      ? 'تسجيل التليفون مربوط • دوس للفحص'
      : 'Phone Recorder Linked • Tap to check';
  String get healthPillReady => isArabic
      ? 'كل حاجة جاهزة • دوس للفحص'
      : 'All set • Tap to check';
  String healthPillNeedsStep(int count) {
    if (isArabic) {
      return count == 1
          ? 'باقي خطوة واحدة سهلة • دوس هنا'
          : 'باقي $count خطوات سهلة • دوس هنا';
    }
    return '$count quick step${count == 1 ? '' : 's'} left • Tap to check';
  }

  String plainAudioSourceLabel(String rawSource) {
    final upper = rawSource.toUpperCase();
    if (upper.startsWith('DIGITAL')) {
      return isArabic ? 'صوت HD للطرفين' : 'HD 2-Way';
    }
    if (upper.contains('OEM')) {
      return isArabic ? 'تسجيل التليفون' : 'Phone Recorder';
    }
    return isArabic ? 'تسجيل التطبيق' : 'App Recording';
  }

  String get silencedFallbackNote => isArabic
      ? 'لو المايك اتكتم، السبيكر هيشتغل تلقائي'
      : 'If mic is muted, speaker turns on automatically';

  String get permissionsBannerLabel => isArabic
      ? 'محتاج أذونات المكالمات والمايك عشان يسجّل.'
      : 'Phone & microphone access needed to record calls.';
  String get grantAction => isArabic ? 'سماح' : 'Allow';
  String get setupAction => isArabic ? 'تجهيز' : 'Set Up';

  String get rebootWirelessTitle => isArabic
      ? 'التليفون اتعمله ريستارت — دوس عشان تعيد تشغيل تسجيل HD'
      : 'Phone restarted — tap to reactivate HD recording';
  String get rebootStandardTitle => isArabic
      ? 'التليفون اتعمله ريستارت — دوس عشان تشغّل التسجيل تاني'
      : 'Phone restarted — tap to turn recording back on';
  String get reactivateAction => isArabic ? 'إعادة تشغيل' : 'Reactivate';

  String pendingStepsBanner(int count) {
    if (isArabic) {
      return count == 1
          ? 'باقي خطوة واحدة لأفضل صوت واضح'
          : 'باقي $count خطوات سهلة لأفضل صوت واضح';
    }
    return '$count quick step${count == 1 ? '' : 's'} left for clearest call audio';
  }

  String lastCallLabel(String caller) =>
      isArabic ? 'آخر مكالمة • $caller' : 'Last call • $caller';

  // ── Strategy / Mode Labels ────────────────────────────────────────────────
  String strategyChipLabel(RecordingStrategy strategy) => switch (strategy) {
        RecordingStrategy.hybrid => isArabic ? 'تلقائي ذكي' : 'Smart Auto',
        RecordingStrategy.onDeviceOnly => isArabic ? 'التطبيق' : 'App Recording',
        RecordingStrategy.oemOnly => isArabic ? 'تسجيل التليفون' : 'Phone Recorder',
      };

  String strategyShortLabel(RecordingStrategy strategy) => switch (strategy) {
        RecordingStrategy.hybrid => isArabic ? 'ذكي' : 'Auto',
        RecordingStrategy.onDeviceOnly => isArabic ? 'التطبيق' : 'App',
        RecordingStrategy.oemOnly => isArabic ? 'التليفون' : 'Phone',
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
      isArabic ? 'تشغيل تسجيل المكالمات؟' : 'Turn On Call Recording?';
  String get consentBody => isArabic
      ? 'هيفضل recordd جاهز ويسجّل الطرفين تلقائي أول ما مكالمتك الجاية تبدأ.'
      : 'recordd will stay ready and record both sides automatically when your next call starts.';
  String get consentLegalNote => isArabic
      ? 'أنت مسؤول عن الالتزام بقوانين تسجيل المكالمات في بلدك وإبلاغ الطرف التاني عند اللزوم.'
      : 'You are responsible for following local call-recording consent laws and notifying other parties when required.';
  String get consentDontAskAgain =>
      isArabic ? 'متسألنيش تاني' : "Don't ask me again";
  String get consentDecline => isArabic ? 'مش دلوقتي' : 'Not now';
  String get consentConfirm => isArabic ? 'تشغيل' : 'Turn On';

  // ── Recordings Library ────────────────────────────────────────────────────
  String get recordingsTitle => isArabic ? 'التسجيلات' : 'Recordings';
  String get syncOem => isArabic ? 'مزامنة' : 'Sync';
  String get filterAll => isArabic ? 'الكل' : 'All';
  String get filterOem => isArabic ? 'تسجيل التليفون' : 'Phone Recorder';
  String get filterOnDevice => isArabic ? 'التطبيق' : 'App Recording';
  String get badgeOemNative => isArabic ? 'تسجيل التليفون' : 'Phone Recorder';
  String get badgeOnDevice => isArabic ? 'تسجيل التطبيق' : 'App Recording';
  String get badgeSilenced => isArabic ? 'صوت مكتوم' : 'Muted';
  String get silencedFixTitle => isArabic
      ? 'صوت الطرف التاني مش واضح؟'
      : "Other caller wasn't heard clearly?";
  String get silencedFixBody => isArabic
      ? 'أندرويد كتم الصوت في المكالمة دي. شغّل تسجيل HD أو السبيكر التلقائي.'
      : 'Android muted the call audio. Try HD Two-Way or Speaker Fallback.';
  String get silencedFixBtn => isArabic ? 'تحسين الصوت' : 'Improve Audio';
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
      : 'Permissions denied. Allow Phone & Mic access in App Info if needed.';
  String get wifiRequiredBanner => isArabic
      ? 'اتصل بالواي فاي الأول (محتاجه وقت الإعداد بس).'
      : 'Connect to Wi-Fi first (only needed during setup).';
  String get developerOptionsRequiredBanner => isArabic
      ? 'افتح خيارات المطوّر الأول باتباع الخطوات.'
      : 'Unlock Developer Options first by following the steps.';
  String get wirelessDebuggingNeededBanner => isArabic
      ? 'فعّل Wireless Debugging في خيارات المطوّر وارجع للتطبيق.'
      : 'Turn on Wireless Debugging in Developer Options and come back.';
  String get notificationPermissionRequiredBanner => isArabic
      ? 'اسمح بالإشعارات عشان تقدر تكتب كود الإقران بسهولة.'
      : 'Allow notifications so you can type the 6-digit code easily.';
  String get rebootRestoredBanner => isArabic
      ? 'تمام! تسجيل HD رجع اشتغل تلقائي.'
      : 'All set! HD 2-Way recording is back on.';
  String get wirelessPairingStartedBanner => isArabic
      ? 'افتح "إقران الجهاز برمز الإقران" واكتب الـ ٦ أرقام في الإشعار.'
      : 'Tap "Pair device with pairing code" and type the 6 digits in the notification.';
  String get wirelessEngineStartedBanner => isArabic
      ? 'التسجيل HD شغّال! تقدر تقفل تصحيح الأخطاء اللاسلكي دلوقتي.'
      : 'HD 2-Way is active! You can turn off Wireless Debugging now.';
  String get wirelessPairedNotStartedBanner => isArabic
      ? 'تم الربط! فعّل Wireless Debugging ودوس تشغيل.'
      : 'Paired! Turn on Wireless Debugging and tap Start.';
  String get wirelessEngineStoppedBanner => isArabic
      ? 'تم إيقاف تسجيل HD.'
      : 'HD Two-Way recording stopped.';
  String get wirelessInvalidInputBanner => isArabic
      ? 'اكتب رقم منفذ صحيح (1–65535) وكود مكوّن من ٦ أرقام.'
      : 'Enter a valid pairing port (1–65535) and 6-digit code.';
  String oemFolderLinkedBanner(String label) => isArabic
      ? 'تم ربط فولدر التليفون: $label'
      : 'Linked phone recorder folder: $label';
  String get oemSyncEmptyBanner => isArabic
      ? 'مفيش تسجيلات جديدة في التليفون.'
      : 'No new phone recordings found.';
  String oemSyncImportedBanner(int count) {
    if (isArabic) {
      if (count == 1) return 'تم حفظ تسجيل واحد من التليفون.';
      if (count == 2) return 'تم حفظ تسجيلين من التليفون.';
      return count <= 10
          ? 'تم حفظ $count تسجيلات من التليفون.'
          : 'تم حفظ $count تسجيل من التليفون.';
    }
    return 'Saved $count phone recording${count == 1 ? '' : 's'}.';
  }
  String recordingSavedBanner({
    required bool isOem,
    required bool wasSilenced,
    required bool isLive,
  }) {
    if (isOem) {
      return isArabic
          ? (isLive
              ? 'تم حفظ تسجيل التليفون تلقائي.'
              : 'تم حفظ تسجيل التليفون.')
          : (isLive
              ? 'Auto-saved from your phone recorder.'
              : 'Saved from your phone recorder.');
    }
    if (wasSilenced) {
      return isArabic
          ? 'تم الحفظ (تحذير: صوت الطرف التاني ممكن يكون مكتوم).'
          : (isLive
              ? 'Saved (warning: other voice may be muted).'
              : 'Saved (warning: audio may be muted).');
    }
    return isArabic
        ? 'تم حفظ التسجيل.'
        : (isLive ? 'Call recording saved.' : 'Recording saved.');
  }
  String get genericErrorBanner => isArabic
      ? 'حصلت مشكلة. حاول تاني.'
      : 'Something went wrong. Please try again.';

  // ── Onboarding Wizard (4 Steps) ───────────────────────────────────────────
  String onboardingStepLabel(int step, int total) =>
      isArabic ? 'خطوة $step من $total' : 'Step $step of $total';

  String get onboardingWelcomeTitle =>
      isArabic ? 'أهلاً بيك في recordd' : 'Welcome to recordd';
  String get onboardingWelcomeBody => isArabic
      ? 'سجّل مكالماتك بوضوح تام وفي خطوات بسيطة — بدون روت أو تطبيقات إضافية.'
      : 'Record phone calls clearly in a few easy steps — no root or extra apps needed.';
  String get onboardingGetStarted => isArabic ? 'يلا نبدأ' : 'Get Started';

  String get onboardingPermsTitle =>
      isArabic ? 'السماح بالأذونات الأساسية' : 'Allow essential permissions';
  String get onboardingPermsBody => isArabic
      ? 'بنحتاج الأذونات دي بس عشان نعرف وقت المكالمة، نسجّل الصوت، ونعرض اسم المتصل.'
      : 'We only need these to know when calls start, record audio, and show caller names.';
  String get onboardingPermPhoneTitle =>
      isArabic ? 'المكالمات والمايك' : 'Phone & Microphone';
  String get onboardingPermPhoneDesc => isArabic
      ? 'لمعرفة بداية ونهاية المكالمة وتسجيل الصوت'
      : 'Detects when calls connect and captures audio';
  String get onboardingPermNotifTitle =>
      isArabic ? 'الإشعارات' : 'Notifications';
  String get onboardingPermNotifDesc => isArabic
      ? 'عشان يظهرلك حالة التسجيل وتتحكم فيه بسهولة'
      : 'Shows recording status and quick controls';
  String get onboardingPermContactsTitle =>
      isArabic ? 'جهات الاتصال وسجل المكالمات' : 'Contacts & Call Log';
  String get onboardingPermContactsDesc => isArabic
      ? 'لعرض اسم ورقم المتصل في التسجيلات'
      : 'Shows caller names and numbers cleanly';
  String get onboardingAllowPermsBtn =>
      isArabic ? 'السماح بالأذونات' : 'Allow Permissions';
  String get onboardingPermsGranted =>
      isArabic ? 'تم السماح بالأذونات!' : 'Permissions allowed!';

  String get onboardingModeTitle =>
      isArabic ? 'اختار طريقة التسجيل' : 'Choose how to record calls';
  String get onboardingModeSubtitle => isArabic
      ? 'اختار الأنسب لتليفونك. تقدر تغيّرها في أي وقت من الإعدادات.'
      : 'Pick the option that fits your phone best. You can switch anytime in Settings.';
  String get modeOemTitle =>
      isArabic ? 'مسجّل التليفون الأصلي' : 'Phone Built-in Recorder';
  String get modeOemBadge => isArabic ? 'الأسهل' : 'Easiest';
  String get modeOemDesc => isArabic
      ? 'اربط فولدر تسجيلات التليفون بدوسة واحدة — شغّال بعد الريستارت ومع البلوتوث'
      : "Link your phone's recording folder in 1 tap — works after restarts and with Bluetooth";
  String get modeHdTitle =>
      isArabic ? 'تسجيل HD للطرفين' : 'HD Two-Way Recording';
  String get modeHdBadge => isArabic ? 'أعلى جودة' : 'Best Quality';
  String get modeHdDesc => isArabic
      ? 'بيسجّل صوت الطرفين بوضوح من غير سبيكر، حتى على البلوتوث'
      : 'Captures both voices clearly without speakerphone, even on Bluetooth';
  String get modeBasicTitle =>
      isArabic ? 'بداية سريعة (عادي)' : 'Quick Start (Basic)';
  String get modeBasicDesc => isArabic
      ? 'شغّال فوراً بدون إعداد — هيشغّل السبيكر تلقائي لو أندرويد كتم الصوت'
      : 'Works right away — uses speaker automatically if Android mutes the call';

  String get onboardingFinishTitle =>
      isArabic ? 'آخر خطوة عشان يفضل شغّال' : 'One last step to stay reliable';
  String get onboardingFinishBody => isArabic
      ? 'اسمح للتطبيق يشتغل في الخلفية بدون قيود البطارية عشان المكالمة متتقطعش.'
      : "Let recordd stay active in the background so Android doesn't stop it mid-call.";
  String get onboardingDontAskConsent => isArabic
      ? 'متسألنيش تأكيد قبل كل تشغيل'
      : "Don't ask before every turn-on";
  String get onboardingFinishBtn =>
      isArabic ? 'إنهاء وتشغيل' : 'Finish & Turn On';
  String get onboardingFinishLater => isArabic ? 'بعدين' : 'Maybe Later';

  // ── Guided Wireless Setup Sheet ───────────────────────────────────────────
  String get wirelessSheetTitle =>
      isArabic ? 'إعداد تسجيل HD للطرفين' : 'Set Up HD Two-Way';
  String get wirelessSheetSubtitle => isArabic
      ? 'ربط لاسلكي لمرة واحدة على تليفونك'
      : 'One-time wireless pairing on your phone';
  String get wirelessGateWifiTitle =>
      isArabic ? 'اتصال الواي فاي' : 'Wi-Fi Connected';
  String get wirelessGateWifiReady =>
      isArabic ? 'جاهز للإقران اللاسلكي' : 'Ready for wireless pairing';
  String get wirelessGateWifiOff => isArabic
      ? 'اتصل بأي شبكة واي فاي مؤقتاً (محتاجه وقت الإعداد بس)'
      : 'Connect to any Wi-Fi network (only needed during setup)';
  String get wirelessOpenWifiBtn => isArabic ? 'فتح الواي فاي' : 'Open Wi-Fi';
  String get wirelessReadyPill => isArabic ? 'جاهز' : 'Ready';
  String get wirelessStepBadge2 => isArabic ? 'خطوة 2' : 'Step 2';
  String get wirelessStepBadge3 => isArabic ? 'خطوة 3' : 'Step 3';
  String get wirelessUnlockDevTitle =>
      isArabic ? 'تفعيل خيارات المطوّر' : 'Unlock Developer Options';
  String get wirelessOpenAboutPhoneBtn =>
      isArabic ? 'فتح حول الهاتف' : 'Open About Phone';
  String get wirelessPairAndStartTitle =>
      isArabic ? 'إقران وتشغيل' : 'Pair & Start';
  String get wirelessPairSteps => isArabic
      ? '١. فعّل Wireless debugging\n٢. دوس Pair device with pairing code\n٣. اكتب الكود المكوّن من ٦ أرقام في الإشعار'
      : '1. Turn on Wireless debugging\n2. Tap Pair device with pairing code\n3. Enter the 6-digit code in recordd';
  String get wirelessOpenDevAndPairBtn => isArabic
      ? 'فتح خيارات المطوّر وبدء الإقران'
      : 'Open Developer Options & Start Pairing';
  String get wirelessEnterManualLink =>
      isArabic ? 'إدخال الكود يدوياً' : 'Enter code manually';
  String get wirelessResumeTitle =>
      isArabic ? 'إعادة تشغيل تسجيل HD' : 'Reactivate HD Two-Way';
  String get wirelessResumeSteps => isArabic
      ? '١. فعّل Wireless debugging\n٢. ارجع للتطبيق — هيشتغل تلقائي'
      : '1. Turn on Wireless debugging\n2. Come right back — it starts automatically';
  String get wirelessOpenDebuggingBtn =>
      isArabic ? 'فتح تصحيح الأخطاء اللاسلكي' : 'Open Wireless Debugging';
  String get wirelessStartNowBtn => isArabic ? 'تشغيل الآن' : 'Start Now';
  String get wirelessActiveTitle =>
      isArabic ? 'تسجيل HD للطرفين شغّال!' : 'HD Two-Way is active!';
  String get wirelessActiveBody => isArabic
      ? 'مبروك! تقدر تقفل Wireless debugging دلوقتي لو تحب.'
      : 'All set! You can safely turn off Wireless debugging now.';

  String developerOptionsGuide(DeviceBrandFamily brand) {
    if (isArabic) {
      return switch (brand) {
        DeviceBrandFamily.samsung =>
          '١. دوس "فتح حول الهاتف"\n٢. دوس معلومات البرنامج (Software information)\n٣. دوس رقم الإصدار (Build number) ٧ مرات',
        DeviceBrandFamily.xiaomi =>
          '١. دوس "فتح حول الهاتف"\n٢. دوس إصدار النظام (OS version / MIUI) ٧ مرات\n٣. ارجع للتطبيق',
        DeviceBrandFamily.oppoOnePlusRealme =>
          '١. دوس "فتح حول الهاتف"\n٢. دوس الإصدار (Version)\n٣. دوس رقم الإصدار (Build number) ٧ مرات',
        DeviceBrandFamily.vivo =>
          '١. دوس "فتح حول الهاتف"\n٢. دوس معلومات البرنامج (Software information)\n٣. دوس رقم الإصدار (Build number) ٧ مرات',
        DeviceBrandFamily.huaweiHonor =>
          '١. دوس "فتح حول الهاتف"\n٢. دوس رقم الإصدار (Build number) ٧ مرات',
        DeviceBrandFamily.infinixTecno =>
          '١. دوس "فتح حول الهاتف"\n٢. دوس رقم الإصدار (Build number) ٧ مرات',
        DeviceBrandFamily.generic =>
          '١. دوس "فتح حول الهاتف"\n٢. ابحث عن رقم الإصدار (Build number)\n٣. دوس عليه ٧ مرات لحد ما تتفعّل خيارات المطوّر',
      };
    }
    return switch (brand) {
      DeviceBrandFamily.samsung =>
        '1. Tap Open About Phone below\n2. Tap Software information\n3. Tap Build number 7 times',
      DeviceBrandFamily.xiaomi =>
        '1. Tap Open About Phone below\n2. Tap OS version (or MIUI version) 7 times\n3. Come back to recordd',
      DeviceBrandFamily.oppoOnePlusRealme =>
        '1. Tap Open About Phone below\n2. Tap Version\n3. Tap Build number 7 times',
      DeviceBrandFamily.vivo =>
        '1. Tap Open About Phone below\n2. Tap Software information\n3. Tap Build number 7 times',
      DeviceBrandFamily.huaweiHonor =>
        '1. Tap Open About Phone below\n2. Tap Build number 7 times',
      DeviceBrandFamily.infinixTecno =>
        '1. Tap Open About Phone below\n2. Tap Build number 7 times',
      DeviceBrandFamily.generic =>
        '1. Tap Open About Phone below\n2. Find Build number\n3. Tap it 7 times until Developer Options unlocks',
    };
  }

  // ── Setup Health Check Sheet ──────────────────────────────────────────────
  String get healthSheetTitle => isArabic ? 'فحص التجهيز' : 'Setup Health Check';
  String get healthSheetSubtitle => isArabic
      ? 'تأكد إن كل حاجة جاهزة قبل مكالمتك المهمة'
      : 'Make sure everything is ready before an important call';
  String get healthRowCore => isArabic ? 'المكالمات والمايك' : 'Phone & Mic';
  String get healthRowCoreDesc => isArabic
      ? 'لمعرفة وقت المكالمة وتسجيل الصوت'
      : 'Detects calls and captures audio';
  String get healthRowNotif => isArabic ? 'الإشعارات' : 'Notifications';
  String get healthRowNotifDesc => isArabic
      ? 'للتحكم في التسجيل وحفظه في الخلفية'
      : 'Controls recording and keeps it reliable';
  String get healthRowAudio =>
      isArabic ? 'صوت واضح للطرفين' : 'Clear Two-Way Audio';
  String get healthRowAudioDesc => isArabic
      ? 'تسجيل HD أو مسجّل التليفون أو المساعد'
      : 'HD Two-Way, Phone Recorder, or Helper';
  String get healthRowBattery =>
      isArabic ? 'البطارية بدون قيود' : 'Background Battery';
  String get healthRowBatteryDesc => isArabic
      ? 'عشان أندرويد ميقفلش التسجيل'
      : 'Prevents Android from stopping recording';
  String get healthTestTip => isArabic
      ? 'نصيحة: جرّب مكالمة سريعة مع حد قريب منك واتأكد إن الصوتين واضحين.'
      : 'Tip: Make a quick test call to confirm both voices sound clear.';

  // ── Simplified Settings Screen ────────────────────────────────────────────
  String get engineSetupTitle => isArabic ? 'الإعدادات' : 'Settings';
  String get languageLabel => isArabic ? 'اللغة' : 'Language';
  String get languageEnglish => 'English';
  String get languageArabic => 'مصري';
  String get quickSetupGuideBtn =>
      isArabic ? 'دليل التجهيز السريع' : 'Quick Setup Guide';
  String get checkMySetupBtn => isArabic ? 'فحص التجهيز' : 'Check My Setup';

  String deviceMeta(String androidRelease, int sdkInt, RecordingStrategy mode) {
    final modeText = strategyShortLabel(mode);
    return isArabic
        ? 'أندرويد $androidRelease (API $sdkInt) • $modeText'
        : 'Android $androidRelease (API $sdkInt) • $modeText';
  }

  String get sectionNonRootSetup =>
      isArabic ? 'طرق التسجيل' : 'RECORDING SETUP';
  String get wirelessEngineTitle =>
      isArabic ? 'تسجيل HD للطرفين' : 'HD Two-Way Recording';
  String get wirelessEngineSubtitle =>
      isArabic ? 'صوت واضح للطرفين، حتى على البلوتوث' : 'Clear voices, even on Bluetooth';
  String get wirelessActiveBadge => isArabic ? 'شغّال' : 'Active';
  String get wirelessPausedBadge => isArabic ? 'متوقف' : 'Paused';
  String get wirelessPairingBadge =>
      isArabic ? 'جاري الإقران...' : 'Pairing...';
  String get wirelessReadyToStartBadge =>
      isArabic ? 'جاهز للتشغيل' : 'Needs Start';
  String get wirelessNotPairedBadge =>
      isArabic ? 'غير مُعد' : 'Set Up';
  String get wirelessAndroid11Badge => isArabic ? 'أندرويد 11+' : 'Android 11+';
  String get wirelessPairBtn => isArabic ? 'ابدأ الإعداد' : 'Set Up';
  String get wirelessManualCodeBtn =>
      isArabic ? 'إدخال الكود يدوياً' : 'Enter code manually';
  String get wirelessStartBtn => isArabic ? 'إعادة تشغيل' : 'Reactivate';
  String get wirelessStopBtn => isArabic ? 'إيقاف' : 'Stop';
  String get wirelessDevOptionsBtn =>
      isArabic ? 'خيارات المطوّر' : 'Developer Options';
  String get wirelessRepairBtn => isArabic ? 'إعادة الإقران' : 'Re-pair';
  String get wirelessUnsupportedGuide => isArabic
      ? 'تسجيل HD اللاسلكي متاح على أندرويد 11 أو أحدث. استخدم مساعد صوت المكالمة في الإعدادات المتقدمة.'
      : 'Wireless HD setup requires Android 11+. Use Call Audio Helper in Advanced Settings instead.';
  String get wirelessToggleTitle => isArabic
      ? 'تفضيل تسجيل HD للطرفين تلقائياً'
      : 'Prefer HD Two-Way Recording automatically';
  String get wirelessBluetoothActiveNote => isArabic
      ? 'تسجيل HD شغّال! الصوتين بيتسجّلوا بوضوح على السماعة العادية والبلوتوث.'
      : 'HD Two-Way is active — both voices are captured clearly, including on Bluetooth headsets.';
  String get manualPairingTitle =>
      isArabic ? 'إدخال كود الإقران يدوياً' : 'Enter Pairing Code Manually';
  String get manualPairingSubtitle => isArabic
      ? 'اكتب رقم المنفذ (Port) والكود المكوّن من ٦ أرقام اللي ظاهرين على شاشة الإقران.'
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
  String get grantedBadge => isArabic ? 'مسموح' : 'Allowed';
  String get permissionsBatteryTitle => isArabic
      ? 'الأذونات والبطارية في الخلفية'
      : 'Permissions & Background Battery';
  String permissionsBatterySubtitle(int pending) => pending == 0
      ? (isArabic ? 'كل حاجة جاهزة وتعمل في الخلفية' : 'All set to stay active')
      : (isArabic
          ? 'باقي $pending خطوة عشان يفضل شغّال'
          : '$pending step${pending == 1 ? '' : 's'} left to stay active');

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
      isArabic ? 'بطارية بدون قيود' : 'Background Battery';
  String get batterySubtitle =>
      isArabic ? 'لمنع إغلاق التطبيق في الخلفية' : 'Prevents stopping mid-call';
  String get allowedBadge => isArabic ? 'مسموح' : 'Allowed';
  String get allowBtn => isArabic ? 'سماح' : 'Allow';

  String get sectionOemImport =>
      isArabic ? 'مسجّل التليفون الأصلي' : 'PHONE BUILT-IN RECORDER';
  String get oemCardTitle =>
      isArabic ? 'مسجّل التليفون الأصلي' : 'Phone Built-in Recorder';
  String oemCardAutoSavesSubtitle(String folder) => isArabic
      ? 'بيحفظ تلقائي من $folder'
      : 'Auto-saves from $folder';
  String get linkedBadge => isArabic ? 'مربوط' : 'Linked';
  String get notLinkedBadge => isArabic ? 'غير مربوط' : 'Not linked';
  String get changeFolderBtn => isArabic ? 'تغيير الفولدر' : 'Change Folder';
  String get linkFolderBtn => isArabic ? 'ربط الفولدر' : 'Link Folder';
  String get syncNowBtn => isArabic ? 'مزامنة الآن' : 'Sync Now';
  String get unlinkBtn => isArabic ? 'فك الربط' : 'Unlink';
  String get recordingStrategyLabel =>
      isArabic ? 'طريقة التسجيل' : 'Recording Strategy';

  String get sectionDailyPrefs =>
      isArabic ? 'تفضيلات يومية' : 'Daily Preferences';
  String get sectionAudioTuning =>
      isArabic ? 'ضبط متقدم للصوت' : 'ADVANCED AUDIO';
  String get advancedSettingsTitle =>
      isArabic ? 'إعدادات متقدمة' : 'Advanced Settings';
  String get advancedSettingsSubtitle => isArabic
      ? 'مصدر الصوت، السبيكر، تقوية الصوت ومعلومات الجهاز'
      : 'Audio source, speaker fallback, voice boost & device info';
  String get autoRecordTitle => isArabic
      ? 'تسجيل تلقائي أول ما المكالمة تفتح'
      : 'Auto-record when call connects';
  String get askConsentTitle => isArabic
      ? 'تأكيد الموافقة قبل التشغيل'
      : 'Ask consent before turning on';
  String get audioSourceTitle => isArabic ? 'مصدر الصوت' : 'Audio Source';
  String get speakerFallbackTitle =>
      isArabic ? 'تحويل للسبيكر' : 'Speaker Fallback';
  String get voiceBoostTitle =>
      isArabic ? 'تقوية الصوت (Auto-Gain)' : 'Voice Boost (Auto-Gain)';

  String get nonRootBluetoothNote => isArabic
      ? 'بدون تسجيل HD، أندرويد يمنع تسجيل صوت الطرف التاني على البلوتوث أو السماعات السلك؛ استخدم السبيكر التلقائي أو فعّل تسجيل HD.'
      : 'Without HD Two-Way, Android restricts remote audio on Bluetooth or wired headsets; use Speaker Fallback or enable HD Two-Way.';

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
