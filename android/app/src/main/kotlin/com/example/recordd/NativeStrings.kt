package com.example.recordd

import android.content.Context
import java.util.Locale

/**
 * Plain, human-friendly English and colloquial Egyptian Arabic strings
 * for native Android notifications, Quick Settings tile, and warnings.
 */
object NativeStrings {

    fun isArabic(context: Context): Boolean {
        val saved = RecorderPreferences(context).appLanguage
        if (!saved.isNullOrBlank()) {
            return saved.equals("ar", ignoreCase = true)
        }
        return Locale.getDefault().language.equals("ar", ignoreCase = true)
    }

    /** Converts Eastern Arabic (٠–٩) and Extended Arabic-Indic (۰–۹) digits to ASCII 0–9. */
    fun normalizeDigits(input: String): String {
        val sb = StringBuilder(input.length)
        for (ch in input) {
            when (ch) {
                in '\u0660'..'\u0669' -> sb.append(('0'.code + (ch.code - 0x0660)).toChar())
                in '\u06F0'..'\u06F9' -> sb.append(('0'.code + (ch.code - 0x06F0)).toChar())
                else -> sb.append(ch)
            }
        }
        return sb.toString()
    }

    // ── RecordingService channels ────────────────────────────────────────────
    fun statusChannelName(ctx: Context): String =
        if (isArabic(ctx)) "حالة تسجيل المكالمات" else "Call Recording Status"

    fun statusChannelDesc(ctx: Context): String =
        if (isArabic(ctx)) "بيوضّح لما recordd يكون جاهز أو بيسجّل مكالمة"
        else "Shows when recordd is ready or recording a call"

    fun promptChannelName(ctx: Context): String =
        if (isArabic(ctx)) "تنبيهات تسجيل المكالمات" else "Call Recording Prompts"

    fun promptChannelDesc(ctx: Context): String =
        if (isArabic(ctx)) "بيخليك تبدأ التسجيل من شاشة المكالمة بسهولة"
        else "Lets you start recording right when a call connects"

    // ── RecordingService notifications & actions ─────────────────────────────
    fun notifRecordingTitle(ctx: Context): String =
        if (isArabic(ctx)) "recordd — بيسجّل المكالمة" else "recordd — Recording call"

    fun notifRecordingSilenced(ctx: Context): String =
        if (isArabic(ctx)) "تحذير: صوت الطرف التاني ممكن يكون مكتوم"
        else "Warning: other voice may be muted by Android"

    fun notifRecordingDigital(ctx: Context): String =
        if (isArabic(ctx)) "بيسجّل صوت الطرفين بوضوح (HD)"
        else "Recording both voices clearly (HD)"

    fun notifRecordingBasic(ctx: Context): String =
        if (isArabic(ctx)) "بيسجّل صوت المكالمة"
        else "Recording call audio"

    fun notifReadyTitle(ctx: Context): String =
        if (isArabic(ctx)) "recordd — جاهز للمكالمات" else "recordd — Ready for calls"

    fun notifReadyOem(ctx: Context): String =
        if (isArabic(ctx)) "مستني المكالمة تخلص عشان يحفظ تسجيل التليفون"
        else "Will save from your phone recorder after calls"

    fun notifReadyOnDevice(ctx: Context): String =
        if (isArabic(ctx)) "جاهز لتسجيل مكالمتك الجاية"
        else "Ready to record your next call"

    fun notifReadyHybrid(ctx: Context): String =
        if (isArabic(ctx)) "جاهز لتسجيل مكالماتك تلقائي"
        else "Ready to record calls automatically"

    fun actionStop(ctx: Context): String = if (isArabic(ctx)) "إيقاف" else "Stop"
    fun actionTurnOff(ctx: Context): String = if (isArabic(ctx)) "إيقاف" else "Turn Off"
    fun actionSpeakerOn(ctx: Context): String =
        if (isArabic(ctx)) "تشغيل السبيكر" else "Speaker On"

    fun actionSpeakerOff(ctx: Context): String =
        if (isArabic(ctx)) "إقفال السبيكر" else "Speaker Off"

    fun actionRecordCall(ctx: Context): String =
        if (isArabic(ctx)) "سجّل المكالمة" else "Record Call"

    fun promptActiveCallLabel(ctx: Context): String =
        if (isArabic(ctx)) "مكالمة شغّالة" else "Active call"

    fun promptRecordTitle(ctx: Context, caller: String): String =
        if (isArabic(ctx)) "تسجّل المكالمة مع $caller؟" else "Record call with $caller?"

    fun promptRecordBody(ctx: Context): String =
        if (isArabic(ctx)) "دوس عشان تبدأ تسجيل المكالمة (تأكد من موافقة الطرف التاني)."
        else "Tap Record to start capturing (make sure everyone consents)."

    // ── RecordingService warnings ────────────────────────────────────────────
    fun warnBgServiceFailed(ctx: Context): String =
        if (isArabic(ctx)) "مش قادر يشغّل التسجيل في الخلفية. افتح التطبيق واسمح بالأذونات."
        else "Could not start background recording. Open the app and allow permissions."

    fun warnMicPermissionNeeded(ctx: Context): String =
        if (isArabic(ctx)) "لازم تسمح بإذن المايك عشان تسجّل المكالمات."
        else "Microphone permission is needed to record calls."

    fun warnOpenAppFirst(ctx: Context): String =
        if (isArabic(ctx)) "افتح recordd ودوس تشغيل الأول."
        else "Open recordd and tap Turn On first."

    fun warnPhonePermissionMissing(ctx: Context): String =
        if (isArabic(ctx)) "لازم تسمح بإذن المكالمات عشان التطبيق يعرف وقت الاتصال."
        else "Phone permission is needed to detect calls."

    fun warnStartFailed(ctx: Context, detail: String): String =
        if (isArabic(ctx)) "مقدرناش نبدأ التسجيل: $detail"
        else "Could not start recording: $detail"

    fun warnOsMutedMic(ctx: Context): String =
        if (isArabic(ctx)) "أندرويد كتم المايك. فعّل تسجيل HD أو شغّل السبيكر."
        else "Android muted the mic. Use HD Two-Way or turn on speakerphone."

    fun warnMicOnly(ctx: Context): String =
        if (isArabic(ctx)) "بيسجّل من المايك بس — فعّل تسجيل HD أو السبيكر عشان تسمع الطرف التاني."
        else "Mic only — use HD Two-Way or speakerphone to hear both sides."

    fun warnSwitchedToSpeaker(ctx: Context): String =
        if (isArabic(ctx)) "شغّلنا السبيكر تلقائي عشان أندرويد كتم المايك."
        else "Turned on speakerphone because Android muted the mic."

    fun warnOsMutedGeneric(ctx: Context): String =
        if (isArabic(ctx)) "أندرويد كتم المايك في المكالمة دي."
        else "Android muted call recording on this device."

    fun warnBluetoothBlocked(ctx: Context): String =
        if (isArabic(ctx)) "متوصّل سماعة/بلوتوث: فعّل تسجيل HD عشان صوت الطرف التاني يتسجّل."
        else "Headset/Bluetooth connected: turn on HD Two-Way to capture both voices."

    // ── WirelessPairingService ───────────────────────────────────────────────
    fun pairingChannelName(ctx: Context): String =
        if (isArabic(ctx)) "إعداد التسجيل عالي الجودة (HD)" else "HD Recording Setup"

    fun pairingChannelDesc(ctx: Context): String =
        if (isArabic(ctx)) "إشعارات ربط التسجيل الثنائي الواضح لمرة واحدة."
        else "Notifications for one-time HD Two-Way pairing."

    fun pairingSearchingTitle(ctx: Context): String =
        if (isArabic(ctx)) "مستنيين كود الإقران…" else "Waiting for pairing code…"

    fun pairingSearchingBody(ctx: Context): String =
        if (isArabic(ctx)) "دوس \"إقران الجهاز برمز الإقران\" من خيارات المطوّر."
        else "Tap \"Pair device with pairing code\" in Developer Options."

    fun pairingEnterCodeTitle(ctx: Context): String =
        if (isArabic(ctx)) "اكتب كود الـ ٦ أرقام" else "Enter the 6-digit code"

    fun pairingCodeFoundMsg(ctx: Context): String =
        if (isArabic(ctx)) "لقينا شاشة الإقران. اكتب الكود الـ ٦ أرقام هنا."
        else "Ready! Type the 6-digit code shown on your screen."

    fun pairingCodeEmptyMsg(ctx: Context): String =
        if (isArabic(ctx)) "اكتب الكود المكوّن من ٦ أرقام."
        else "Please enter the 6-digit pairing code."

    fun pairingCodeInputLabel(ctx: Context): String =
        if (isArabic(ctx)) "اكتب الكود (٦ أرقام)" else "Enter 6-digit code"

    fun pairingCodeReplyBtn(ctx: Context): String =
        if (isArabic(ctx)) "إدخال الكود" else "Enter Code"

    fun pairingVerifyingTitle(ctx: Context): String =
        if (isArabic(ctx)) "جاري الربط والتشغيل…" else "Connecting HD Two-Way…"

    fun pairingVerifyingBody(ctx: Context): String =
        if (isArabic(ctx)) "بنتأكد من الكود وبنشغّل التسجيل الواضح."
        else "Checking your code and starting clear two-way capture."

    fun pairingSuccessActive(ctx: Context): String =
        if (isArabic(ctx)) "التسجيل HD شغّال! تقدر تقفل تصحيح الأخطاء اللاسلكي دلوقتي."
        else "HD 2-Way is active! You can turn off Wireless Debugging now."

    fun pairingSuccessManualStart(ctx: Context): String =
        if (isArabic(ctx)) "تم الربط! افتح recordd ودوس تشغيل."
        else "Paired! Open recordd and tap Start."

    fun pairingTimeoutMsg(ctx: Context): String =
        if (isArabic(ctx)) "انتهى وقت الإقران. افتح التطبيق وجرّب تاني."
        else "Pairing timed out. Open recordd to try again."

    fun pairingUnsupportedMsg(ctx: Context): String =
        if (isArabic(ctx)) "الإقران اللاسلكي محتاج أندرويد 11 أو أحدث."
        else "Wireless pairing requires Android 11 or newer."

    fun pairingDiscoveryFailedMsg(ctx: Context): String =
        if (isArabic(ctx)) "مقدرناش نلاقي شاشة الإقران تلقائي. جرّب إدخال الكود يدوياً."
        else "Could not find pairing screen automatically. Try Enter code manually."

    fun pairingResultTitle(ctx: Context): String =
        if (isArabic(ctx)) "إعداد recordd" else "recordd Setup"

    fun actionCancel(ctx: Context): String = if (isArabic(ctx)) "إلغاء" else "Cancel"

    // ── BootCompletedReceiver ────────────────────────────────────────────────
    fun recoveryChannelName(ctx: Context): String =
        if (isArabic(ctx)) "تذكير إعادة التشغيل" else "Restart Reminder"

    fun recoveryChannelDesc(ctx: Context): String =
        if (isArabic(ctx)) "بيفكّرك تشغّل تسجيل المكالمات تاني بعد ريستارت التليفون."
        else "Reminds you to turn call recording back on after restarting your phone."

    fun recoveryTitle(ctx: Context): String =
        if (isArabic(ctx)) "التليفون اتعمله ريستارت" else "Your phone restarted"

    fun recoveryTitleUpdate(ctx: Context): String =
        if (isArabic(ctx)) "تم تحديث recordd" else "recordd was updated"

    fun recoveryBodyWireless(ctx: Context): String =
        if (isArabic(ctx)) "دوس هنا عشان تعيد تشغيل تسجيل HD الواضح."
        else "Tap to reactivate HD two-way call recording."

    fun recoveryBodyStandard(ctx: Context): String =
        if (isArabic(ctx)) "دوس هنا عشان تشغّل تسجيل المكالمات تاني."
        else "Tap to turn call recording back on."

    // ── MainActivity / ADB Error Messages ────────────────────────────────────
    fun errPhoneMicRequired(ctx: Context): String =
        if (isArabic(ctx)) "لازم تسمح بأذونات المكالمات والمايك الأول."
        else "Phone and microphone permissions are required."

    fun errMicRequired(ctx: Context): String =
        if (isArabic(ctx)) "إذن المايك مش مسموح."
        else "Microphone permission not granted."

    fun errWirelessAndroid11(ctx: Context): String =
        if (isArabic(ctx)) "الإقران اللاسلكي محتاج أندرويد 11 أو أحدث."
        else "Wireless Debugging requires Android 11 or newer."

    fun errNotifRequiredForPairing(ctx: Context): String =
        if (isArabic(ctx)) "اسمح بالإشعارات عشان تقدر تكتب كود الـ ٦ أرقام بسهولة."
        else "Notification permission is required to enter the 6-digit pairing code."

    fun errInvalidPortOrCode(ctx: Context): String =
        if (isArabic(ctx)) "اكتب رقم منفذ صحيح (1–65535) وكود مكوّن من ٦ أرقام."
        else "Enter a valid pairing port (1-65535) and 6-digit pairing code."

    fun errPairingRequiredFirst(ctx: Context): String =
        if (isArabic(ctx)) "اعمل إقران لاسلكي للتليفون الأول."
        else "Pair this device with Wireless Debugging first."

    fun errEnableWirelessDebugging(ctx: Context): String =
        if (isArabic(ctx)) "فعّل Wireless Debugging في خيارات المطوّر وجرّب تاني."
        else "Enable Wireless Debugging in Developer Options and try again."

    fun errInvalidPort(ctx: Context): String =
        if (isArabic(ctx)) "رقم المنفذ (Port) غير صحيح."
        else "Invalid pairing port."

    fun errPairingRejected(ctx: Context): String =
        if (isArabic(ctx)) "الكود اترفض. اتأكد من المنفذ والكود المكوّن من ٦ أرقام."
        else "Pairing rejected. Verify the 6-digit code and port."

    fun errPairingFailedCheckCode(ctx: Context): String =
        if (isArabic(ctx)) "الإقران فشل. راجع الكود وجرّب تاني."
        else "Pairing failed. Check code and try again."

    // ── Quick Settings Tile ──────────────────────────────────────────────────
    fun tileLabel(ctx: Context): String =
        if (isArabic(ctx)) "مسجّل المكالمات" else "Call Recorder"

    fun tileSubtitleRecording(ctx: Context): String =
        if (isArabic(ctx)) "بيسجّل" else "Recording"

    fun tileSubtitleReady(ctx: Context): String =
        if (isArabic(ctx)) "شغّال" else "Ready"

    fun tileSubtitleOff(ctx: Context): String =
        if (isArabic(ctx)) "مقفول" else "Off"
}
