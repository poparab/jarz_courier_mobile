import 'app_strings.dart';

/// Egyptian-Arabic strings. This is the primary locale, not a translation.
///
/// Register: spoken Egyptian, not Modern Standard. A courier reads "الأوردر"
/// and "الكاش", not "الطلبية" and "النقدية". Where the Desk term differs, the
/// courier's word wins here.
class ArabicStrings extends AppStrings {
  const ArabicStrings();

  @override
  String get localeName => 'ar';

  @override
  String get appTitle => 'جارز مندوب';

  // ── Common ─────────────────────────────────────────────────────────────
  @override
  String get commonOk => 'تمام';
  @override
  String get commonCancel => 'إلغاء';
  @override
  String get commonRetry => 'حاول تاني';
  @override
  String get commonSave => 'حفظ';
  @override
  String get commonClose => 'إغلاق';
  @override
  String get commonConfirm => 'تأكيد';
  @override
  String get commonBack => 'رجوع';
  @override
  String get commonDone => 'خلصت';
  @override
  String get commonOptional => 'اختياري';
  @override
  String get commonRequired => 'مطلوب';
  @override
  String get commonNone => 'لا شيء';
  @override
  String get commonRefresh => 'تحديث';
  @override
  String get commonLoading => 'بيحمّل…';
  @override
  String get commonErrorGeneric => 'في حاجة غلط. جرّب تاني.';

  @override
  String get commonErrorNotProvisioned =>
      'حسابك لسه مش مضاف كمندوب. '
      'كلّم المدير يضيفك كمندوب على الفرع بتاعك.';
  @override
  String get commonErrorNoConnection => 'مافيش إنترنت';
  @override
  String get commonOffline => 'أوفلاين — الشغل محفوظ وهيتبعت لوحده';
  @override
  String get commonSavedWillSend => 'اتسجل — هيتبعت أول ما يجي نت';
  @override
  String get commonSent => 'اتبعت';
  @override
  String get commonHoldToConfirm => 'دوس مطوّل للتأكيد';

  @override
  String queuedActions(int count) => 'في $count حاجة مستنية تتبعت';

  @override
  String failedActions(int count) => '$count حاجة مانفعتش — دوس للمراجعة';

  // ── Consent ────────────────────────────────────────────────────────────
  @override
  String get consentTitle => 'مشاركة الموقع';
  @override
  String get consentIntro =>
      'قبل ما تبدأ، لازم توافق على مشاركة موقعك. اقرا ده كله:';
  @override
  String get consentPointOnlyOnDuty =>
      'موقعك بيتشارك وإنت في الشيفت بس — بعد ما تبدأ الشيفت من الأبليكيشن.';
  @override
  String get consentPointStopsAtEnd =>
      'أول ما تقفل الشيفت التتبع بيوقف تمامًا. مافيش أي تتبع بعد الشيفت.';
  @override
  String get consentPointWhatIsStored =>
      'اللي بيتسجل: مكانك وإنت ماشي في الشيفت، ومكانك بالظبط وقت تسليم كل أوردر.';
  @override
  String get consentPointWhyDoorPin =>
      'ده بيساعد نحدد باب العميل صح، فالمرة الجاية توصل أسرع.';
  @override
  String get consentAccept => 'موافق';
  @override
  String get consentDecline => 'مش موافق';
  @override
  String get consentDeclineExplain =>
      'من غير الموافقة مش هتقدر تستخدم الأبليكيشن. كلّم مديرك.';

  // ── Auth ───────────────────────────────────────────────────────────────
  @override
  String get loginTitle => 'تسجيل الدخول';
  @override
  String get loginSubtitle => 'رقم موبايلك والرقم السري';
  @override
  String get loginPhoneLabel => 'رقم الموبايل';
  @override
  String get loginPinLabel => 'الرقم السري';
  @override
  String get loginButton => 'دخول';
  @override
  String get loginPhoneRequired => 'اكتب رقم موبايلك';
  @override
  String get loginPinRequired => 'اكتب الرقم السري';
  @override
  String get loginFailed => 'الرقم أو الرقم السري غلط';
  @override
  String get loginDeviceBoundElsewhere =>
      'حسابك مربوط بموبايل تاني. كلّم مديرك يفكّه.';
  @override
  String get loginNotACourier =>
      'الحساب ده مش مسجّل كمندوب. كلّم مديرك.';
  @override
  String get logout => 'خروج';
  @override
  String get logoutConfirm =>
      'متأكد؟ لو في حاجة مستنية تتبعت الأفضل تستنى لما تتبعت.';

  // ── Duty ───────────────────────────────────────────────────────────────
  @override
  String get dutyStartTitle => 'ابدأ الشيفت';
  @override
  String get dutyBranchLabel => 'الفرع';
  @override
  String get dutyVehicleLabel => 'المركبة';
  @override
  String get dutyPlateLabel => 'رقم اللوحة';
  @override
  String get dutyOpeningFloatLabel => 'الفكة اللي معاك';
  @override
  String get dutyStartButton => 'ابدأ الشيفت';
  @override
  String get dutyEndTitle => 'اقفل الشيفت';
  @override
  String get dutyClosingCashLabel => 'الكاش اللي معاك دلوقتي';
  @override
  String get dutyEndButton => 'اقفل الشيفت';
  @override
  String get dutyEndConfirm =>
      'هتقفل الشيفت والتتبع هيوقف. متأكد؟';
  @override
  String get dutyNotStartedTitle => 'الشيفت مش مفتوح';
  @override
  String get dutyNotStartedBody =>
      'ابدأ الشيفت الأول عشان تشوف أوردراتك.';
  @override
  String get dutyBlockedByTrackingTitle => 'في مشكلة في التتبع';
  @override
  String get dutyBlockedByTrackingBody =>
      'مش هتقدر تبدأ الشيفت والتتبع مش شغال. صلّح المشاكل اللي تحت.';
  @override
  String get dutyOpenTrackingHealth => 'افحص التتبع';
  @override
  String dutyOpenSince(String time) => 'الشيفت مفتوح من $time';

  // ── Run sheet ──────────────────────────────────────────────────────────
  @override
  String get runTitle => 'أوردرات اليوم';
  @override
  String get runEmpty => 'مافيش أوردرات';
  @override
  String get runEmptyHint =>
      'لو المفروض في أوردرات، اسحب لتحت للتحديث أو كلّم الفرع.';
  @override
  String runProgress(int done, int total) => '$done من $total اتسلّم';
  @override
  String get runToCollect => 'المطلوب تحصيله';
  @override
  String get runStopNumber => 'ترتيب';
  @override
  String stopEta(String time, int minutes) => 'يوصل حوالي $time · بعد $minutes د';
  @override
  String stopEtaAt(String time) => 'يوصل حوالي $time';
  @override
  String stopLateBy(int minutes) => 'متأخر $minutes د';
  @override
  String get timeAm => 'ص';
  @override
  String get timePm => 'م';
  @override
  String durationShort(int hours, int minutes) {
    if (hours <= 0) return '$minutes د';
    if (minutes <= 0) return '$hours س';
    return '$hours س و$minutes د';
  }

  @override
  String distanceKm(String km) => '$km كم';
  @override
  String routeSummaryLine(String duration, String distance) =>
      'الرحلة $duration · $distance';
  @override
  String routeFinishAt(String time) => 'تخلص $time';
  @override
  String get routeApproximate => 'تقريبي';
  @override
  String routeSaving(int minutes) => 'الترتيب ده بيوفّر $minutes د';
  @override
  String get runNextStop => 'الأوردر الجاي';
  @override
  String get runOtherStops => 'كل الأوردرات';

  // ── Status bar ─────────────────────────────────────────────────────────
  @override
  String get statusOnShift => 'في الشيفت';
  @override
  String get statusOffShift => 'خارج الشيفت';
  @override
  String statusOrdersInHand(int count) => 'معاك $count أوردر';
  @override
  String dutyGreeting(String name) => 'أهلاً، $name';

  // ── Stop ───────────────────────────────────────────────────────────────
  @override
  String get stopTitle => 'الأوردر';
  @override
  String get stopCall => 'اتصل';
  @override
  String get stopWhatsapp => 'واتساب';
  @override
  String get stopNavigate => 'الطريق';
  @override
  String get stopAmountToCollect => 'تحصّل';
  @override
  String get stopItems => 'الأوردر';
  @override
  String get stopAddress => 'العنوان';
  @override
  String get stopLandmark => 'علامة مميزة';
  @override
  String get stopNotes => 'ملاحظات';
  @override
  String get stopArrived => 'وصلت';
  @override
  String get stopStartDelivery => 'ابدأ التوصيل';
  @override
  String get stopStopSharing => 'أوقف المشاركة';
  @override
  String get stopSharingLive => 'العميل شايفك على الخريطة';
  @override
  String get stopConfirmStartTitle => 'تبدأ التوصيل للعميل ده؟';
  @override
  String get stopConfirmStartBody =>
      'هيشوفك على الخريطة وانت في الطريق لحد ما تسلّم. العميل ده بس هو اللي '
      'هيشوفك.';
  @override
  String get stopDelivered => 'سلّمت';
  @override
  String get stopFailed => 'مانفعش';
  @override
  String get stopNoPhone => 'مافيش رقم تليفون';
  @override
  String get stopNoPin => 'مافيش موقع محدد للعنوان';
  @override
  String get stopNoDialer => 'مش قادر يفتح التليفون';
  @override
  String get stopNoWhatsapp => 'واتساب مش متسطّب';
  @override
  String get stopNoMapsApp => 'مافيش تطبيق خرايط متسطّب';
  @override
  String get stopConfirmArrivedTitle => 'تأكيد الوصول';
  @override
  String get stopConfirmArrivedBody =>
      'هنسجّل إنك وصلت لباب العميل دلوقتي.';
  @override
  String get stopConfirmFailedTitle => 'الأوردر مانفعش';
  @override
  String get stopAlreadyArrived => 'مسجّل إنك وصلت';
  @override
  String get stopAlreadyDelivered => 'اتسلّم';
  @override
  String stopAttempt(int number) => 'محاولة رقم $number';
  @override
  String get stopPaid => 'مدفوع';
  @override
  String get stopUnpaid => 'بيتحصّل';

  // ── Failure ────────────────────────────────────────────────────────────
  @override
  String get failureTitle => 'سبب إن الأوردر مانفعش';
  @override
  String get failureChooseReason => 'اختار السبب';
  @override
  String get failureNotesLabel => 'تفاصيل زيادة';
  @override
  String get failureSubmit => 'سجّل';
  @override
  String get failureReasonsUnavailable =>
      'مش قادر يجيب الأسباب. لازم نت مرة واحدة على الأقل.';

  // ── POD ────────────────────────────────────────────────────────────────
  @override
  String get podTitle => 'إثبات التسليم';
  @override
  String get podPhotoSection => 'صورة';
  @override
  String get podTakePhoto => 'صوّر';
  @override
  String get podRetakePhoto => 'صوّر تاني';
  @override
  String get podSignatureSection => 'توقيع';
  @override
  String get podClearSignature => 'امسح';
  @override
  String get podOtpSection => 'كود التأكيد';
  @override
  String get podOtpHint => 'الكود اللي جه للعميل';
  @override
  String get podRecipientLabel => 'اسم اللي استلم';
  @override
  String get podCollectedLabel => 'المبلغ اللي حصّلته';
  @override
  String get podLocationSection => 'الموقع';
  @override
  String get podLocationCapturing => 'بياخد الموقع…';
  @override
  String get podLocationMissing => 'مش قادر يجيب الموقع';
  @override
  String get podLocationRetry => 'جيب الموقع تاني';
  @override
  String podLocationAccuracy(int metres) => 'دقة حوالي $metres متر';
  @override
  String get podLocationWeak =>
      'الموقع مش دقيق. لو تقدر اطلع من تحت السقف وجرّب تاني.';
  @override
  String get podLocationMocked =>
      'الموقع ده من برنامج تزييف موقع. هيتسجل لكن مش هيتحسب.';
  @override
  String get podSubmit => 'أكّد التسليم';
  @override
  String get podNothingCaptured => 'صوّر أو خد توقيع الأول';
  @override
  String podPhotoSize(int kilobytes) => 'الصورة $kilobytes ك.ب';
  @override
  String get podCameraUnavailable => 'الكاميرا مش شغالة';

  // ── Delivery code + location gate ──────────────────────────────────────
  @override
  String get deliveryCodeTitle => 'كود التسليم بتاع العميل';

  @override
  String get deliveryCodeBody => 'اطلب من العميل الكود المكوّن من 4 أرقام اللي وصله واكتبه هنا.';

  @override
  String get deliveryCodeLabel => 'الكود (4 أرقام)';

  @override
  String get deliveryCodeConfirm => 'تأكيد التسليم';

  @override
  String get deliveryCodeIncomplete => 'اكتب الـ 4 أرقام كلها';

  @override
  String get deliveryCodeWrongFallback => 'الكود غلط. راجعه مع العميل وجرّب تاني.';

  @override
  String get deliveryCodeLockedTitle => 'محاولات غلط كتير';

  @override
  String get deliveryCodeLockedBody => 'محاولات الكود الغلط كتير، كلّم الفرع؛ الموظفين هيقفلوا الأوردر ده.';

  @override
  String get gateStaleTitle => 'موقعك مش بيتحدّث';

  @override
  String get gateStaleBody => 'السيرفر مش لاقي موقع حديث من تليفونك، فمش قادر يتأكد إنك عند العميل.';

  @override
  String get gateStaleIphoneHint => 'افتح OwnTracks وتأكد إنه شغال، وبعدين ابعت موقعك.';

  @override
  String get gateRefreshAndRetry => 'حدّث موقعي وجرّب تاني';

  @override
  String get gateSendLocationNow => 'ابعت موقعي دلوقتي';

  @override
  String get gateOpenOwnTracks => 'افتح OwnTracks';

  @override
  String get gateTooFarTitle => 'إنت بعيد عن العميل';

  @override
  String get gateTooFarBody => 'قرّب من مكان العميل وجرّب تاني.';

  @override
  String get gateMismatchTitle => 'موقعك مش متطابق';

  @override
  String get gateMismatchBody => 'موقع تليفونك مختلف عن موقعك المتتبَّع. حدّث موقعك وجرّب تاني.';

  @override
  String get gateMockTitle => 'اتكشف موقع وهمي';

  @override
  String get gateMockBody => 'اقفل أي تطبيق بيزوّر الموقع على التليفون ده، وبعدين جرّب تاني.';

  @override
  String get gateLocationUnavailable => 'مقدرناش نجيب موقعك. اتأكد إن الموقع شغال وجرّب تاني.';

  @override
  String get gateLocationSent => 'الموقع اتبعت';

  @override
  String pinFarQuestion(int metres) =>
      'إنت بعيد حوالي $metres متر عن الموقع المسجّل. هل العميل في مكان تاني؟';

  @override
  String get pinFarYes => 'العميل هنا — احفظ المكان ده';

  @override
  String get pinFarNo => 'لأ، سلّم وخلاص';

  @override
  String get pinWrongLink => 'موقع العميل غلط؟';

  @override
  String get pinWrongFlagged => 'اتبلّغ عن الموقع للمراجعة';

  @override
  String get pinNoFixNote =>
      'التسليم اتسجّل، بس معرفناش نحفظ المكان — مفيش إشارة GPS واضحة.';

  @override
  String get failedPhotoSection => 'صورة للباب أو الشحنة';

  @override
  String get failedPhotoRequired => 'لازم صورة عشان تسجّل';

  @override
  String get failedPhotoTake => 'صوّر';

  @override
  String get failedPhotoRetake => 'صوّر تاني';

  @override
  String get failedPhotoRefused =>
      'لازم صورة للأوردر اللي مانفعش. صوّر وسجّل تاني.';

  @override
  String get gateLocationNotUploaded => 'جبنا موقعك بس معرفناش نبعته. شوف الإشارة.';

  @override
  String get gateRunBanner => 'الموقع مش بيتحدّث — أزرار التسليم هتترفض';

  // ── Cash ───────────────────────────────────────────────────────────────
  @override
  String get cashTitle => 'الكاش';
  @override
  String get cashCollectedToday => 'حصّلت النهاردة';
  @override
  String get cashExpectedTotal => 'المفروض تحصّل';
  @override
  String get cashOpeningFloat => 'الفكة اللي بدأت بيها';
  @override
  String get cashDeclareDeposit => 'سجّل تسليم كاش';
  @override
  String get cashAmountLabel => 'المبلغ';
  @override
  String get cashMethodLabel => 'الطريقة';
  @override
  String get cashMethodCash => 'كاش باليد';
  @override
  String get cashMethodInstapay => 'إنستاباي';
  @override
  String get cashReferenceLabel => 'المرجع';
  @override
  String get cashReferenceHintCash => 'اسم اللي سلّمته الكاش';
  @override
  String get cashReferenceHintInstapay => 'رقم العملية';
  @override
  String get cashPhotoLabel => 'صورة الإيصال';
  @override
  String get cashDeclareSubmit => 'سجّل التسليم';
  @override
  String get cashAmountInvalid => 'اكتب مبلغ صحيح';
  @override
  String get cashDeclaredPending =>
      'اتسجل. مستني المدير يأكّد.';
  @override
  String get cashNoDeposits => 'مافيش تسليمات';
  @override
  String get cashStatusPending => 'مستني التأكيد';
  @override
  String get cashStatusConfirmed => 'مؤكد';
  @override
  String get cashStatusRejected => 'مرفوض';

  // ── Account ────────────────────────────────────────────────────────────
  @override
  String get accountTitle => 'حسابي';
  @override
  String get accountUnsettled => 'الرصيد غير المسدد';
  @override
  String get accountCollectedToday => 'حصّلت النهاردة';
  @override
  String get accountFeesEarned => 'مستحقاتك';
  @override
  String get accountDeductions => 'الاستقطاعات';
  @override
  String get accountSettlementHistory => 'سجل التسويات';
  @override
  String get accountReadOnlyNote =>
      'الأرقام دي من النظام. لو في حاجة غلط كلّم مديرك.';
  @override
  String get accountNoHistory => 'مافيش تسويات';

  // ── Tracking + health ──────────────────────────────────────────────────
  @override
  String get trackingRunning => 'التتبع شغال';
  @override
  String get trackingStopped => 'التتبع واقف';
  @override
  String get trackingNotificationTitle => 'جارز — الشيفت شغال';
  @override
  String get trackingNotificationBody =>
      'موقعك بيتشارك مع الفرع طول الشيفت';
  @override
  String get healthTitle => 'فحص التتبع';
  @override
  String get healthAllGood => 'كل حاجة تمام';
  @override
  String healthProblemCount(int count) => 'في $count مشكلة';
  @override
  String get healthCheckLocationPermission => 'إذن الموقع';
  @override
  String get healthCheckLocationServices => 'خدمة الموقع (GPS)';
  @override
  String get healthCheckNotificationPermission => 'إذن الإشعارات';
  @override
  String get healthCheckBatteryExemption => 'استثناء من توفير البطارية';
  @override
  String get healthCheckAutostart => 'التشغيل التلقائي';
  @override
  String get healthCheckLastPing => 'آخر إشارة موقع';
  @override
  String get healthCheckQueue => 'الحاجات المستنية';
  @override
  String get healthCheckStorage => 'التخزين';
  @override
  String get healthFix => 'صلّح';
  @override
  String get healthOpenSettings => 'افتح الإعدادات';
  @override
  String get healthGrant => 'اسمح';
  @override
  String get healthNeverPinged => 'لسه مافيش إشارة';
  @override
  String healthLastPingAgo(String ago) => 'آخر إشارة $ago';
  @override
  String get healthStalePing =>
      'مافيش إشارة موقع من فترة. اتأكد إن الموبايل مش بيقفل الأبليكيشن.';
  @override
  String get healthQueueEphemeral =>
      'التخزين مش شغال. لو الأبليكيشن اتقفل الشغل المستني هيضيع.';
  @override
  String get healthAutostartHint =>
      'الموبايل بتاعك بيقفل الأبليكيشنات لوحده. فعّل التشغيل التلقائي لجارز.';
  @override
  String get healthOemUnknown =>
      'مش لاقي شاشة التشغيل التلقائي للموبايل ده. دوّر عليها في إعدادات البطارية.';

  @override
  String get iphoneSetupTitle => 'تتبع الموقع على الآيفون';
  @override
  String get iphoneSetupIntro =>
      'سفاري مش بيقدر يبعت موقعك في الخلفية. نزّل برنامج OwnTracks المجاني، '
      'وبعدين استورد إعداداتك بضغطة واحدة.';
  @override
  String get iphoneSetupInstall => 'تنزيل OwnTracks';
  @override
  String get iphoneSetupImport => 'استيراد إعداداتي في OwnTracks';
  @override
  String get iphoneSetupCopyLink => 'نسخ رابط الإعداد';
  @override
  String get iphoneSetupLinkCopied => 'الرابط اتنسخ';
  @override
  String get iphoneSetupChecklistTitle => 'وبعدين راجع إعدادات الآيفون';
  @override
  String get iphoneSetupStepAlways =>
      'OwnTracks ← الموقع ← دائمًا (مش "أثناء الاستخدام")';
  @override
  String get iphoneSetupStepPrecise => 'OwnTracks ← الموقع ← الموقع الدقيق شغّال';
  @override
  String get iphoneSetupStepBackgroundRefresh =>
      'عام ← تحديث التطبيقات في الخلفية ← OwnTracks شغّال';
  @override
  String get iphoneSetupStepLowPower =>
      'البطارية ← نمط الطاقة المنخفضة مقفول طول الشيفت';
  @override
  String get iphoneSetupStepHomeScreen =>
      'في سفاري: مشاركة ← إضافة إلى الشاشة الرئيسية، وافتح البرنامج من هناك';
  @override
  String get iphoneSetupFailed => 'مقدرناش نحمّل إعداد الآيفون. جرّب تاني.';
  @override
  String get iphoneStatusTitle => 'شغّال ولا لأ؟';
  @override
  String get iphoneStatusNever => 'السيرفر ما وصلهوش أي موقع من تليفونك لسه';
  @override
  String iphoneStatusHeardAgo(int seconds) => seconds < 90
      ? 'آخر موقع وصل من $seconds ثانية'
      : 'آخر موقع وصل من ${(seconds / 60).round()} دقيقة';
  @override
  String get iphoneStatusModeMove => 'وضع التتبع: مستمر';
  @override
  String get iphoneStatusModeSignificant => 'وضع التتبع: توفير بطارية';
  @override
  String get iphoneStatusModeUnknown => 'وضع التتبع: لسه ما اتبلغش';
  @override
  String iphoneStatusStops(int open, int pinned) =>
      '$open أوردر خارج، $pinned منهم عليهم دبوس على الخريطة';
  @override
  String get iphoneStatusDutyOpen => 'الشيفت مفتوح';
  @override
  String get iphoneStatusDutyClosed => 'مفيش شيفت مفتوح';

  // ── Pending actions ────────────────────────────────────────────────────
  @override
  String get pendingTitle => 'حاجات مستنية';
  @override
  String get pendingEmpty => 'مافيش حاجة مستنية';
  @override
  String get pendingRetryAll => 'حاول تبعت الكل';
  @override
  String get pendingRetry => 'حاول تاني';
  @override
  String get pendingDiscard => 'امسح';
  @override
  String get pendingDiscardConfirm =>
      'لو مسحتها مش هتتبعت خلاص. متأكد؟';
  @override
  String pendingAttempts(int attempts, int max) => 'محاولة $attempts من $max';

  // ── Settings ───────────────────────────────────────────────────────────
  @override
  String get settingsTitle => 'الإعدادات';
  @override
  String get settingsLanguage => 'اللغة';
  @override
  String get settingsLanguageArabic => 'العربية';
  @override
  String get settingsLanguageEnglish => 'English';
  @override
  String get settingsDeviceId => 'رقم الجهاز';
  @override
  String get settingsAppVersion => 'إصدار الأبليكيشن';
  @override
  String get settingsDiagnostics => 'التشخيص';

  // ── Forced update ──────────────────────────────────────────────────────
  @override
  String get updateRequiredTitle => 'لازم تحدّث التطبيق';
  @override
  String get updateRequiredBody =>
      'النسخة دي قديمة ومش هتشتغل تاني. نزّل النسخة الجديدة وركّبها عشان تكمّل شغل.';
  @override
  String updateBuildLine(String current, String required) =>
      'نسختك: $current — المطلوب: $required';
  @override
  String get updateDownloadButton => 'نزّل التحديث';
  @override
  String get updateRecheckButton => 'اتأكد تاني';
  @override
  String get updateOpenFailed => 'مش قادر أفتح رابط التحميل';
  @override
  String get updateInstallHint =>
      'بعد التحميل افتح الملف وركّبه فوق التطبيق القديم. لو الموبايل سأل عن السماح بالتثبيت، وافق.';
  @override
  String get updateRequiredBodyIos =>
      'النسخة دي قديمة ومش هتشتغل تاني. حدّث التطبيق من App Store وبعدين ارجع كمّل شغل.';
  @override
  String get updateDownloadButtonIos => 'حدّث من App Store';
  @override
  String get updateInstallHintIos =>
      'افتح App Store أو TestFlight، دوس على تحديث، وبعد ما يخلص افتح التطبيق تاني واضغط «اتأكد تاني».';

  // ── iPhone background location pre-prompt ───────────────────────────────
  @override
  String get iosLocationPromptTitle => 'محتاجين موقعك وإنت شغال';
  @override
  String get iosLocationPromptBody =>
      'التطبيق بيشارك موقعك طول ما إنت على الشيفت عشان الفرع يتابع التوصيل والعميل يعرف هتوصله امتى. '
      'الآيفون هيسألك دلوقتي عن الموقع. اختار «السماح أثناء استخدام التطبيق» وبعدين «السماح دائمًا» '
      'لو ظهرت، عشان التتبع يكمّل لما تقفل الشاشة أو تفتح تطبيق تاني. '
      'التتبع بيقف أول ما تنهي الشيفت.';
  @override
  String get iosLocationPromptContinue => 'تمام، كمّل';
  @override
  String get iosLocationPromptNotNow => 'مش دلوقتي';

  // ── Relative time ──────────────────────────────────────────────────────
  @override
  String get timeJustNow => 'الآن';
  @override
  String timeMinutesAgo(int minutes) => 'منذ $minutes دقيقة';
  @override
  String timeHoursAgo(int hours) => 'منذ $hours ساعة';
  @override
  String timeDaysAgo(int days) => 'منذ $days يوم';
}
