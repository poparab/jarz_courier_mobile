import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'strings_ar.dart';
import 'strings_en.dart';

/// Hand-written localisation.
///
/// No ARB, no `gen-l10n`, no build step. This app has a couple of hundred strings
/// and the codegen'd alternative buys nothing here while adding a generated file
/// that must be regenerated before `flutter analyze` will pass.
///
/// The important property is compile-time completeness: every string is an
/// abstract getter, so adding one to this class *fails the build* until both
/// Arabic and English are supplied. A missing Arabic string would otherwise show
/// up as English text in front of a courier who cannot read it.
///
/// **Arabic is the primary locale** — [supportedLocales] lists `ar` first, and
/// `ar` is what an unrecognised device locale resolves to.
abstract class AppStrings {
  const AppStrings();

  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  static const LocalizationsDelegate<AppStrings> delegate =
      _AppStringsDelegate();

  static AppStrings of(BuildContext context) {
    return Localizations.of<AppStrings>(context, AppStrings) ??
        const ArabicStrings();
  }

  static AppStrings forLocale(Locale locale) {
    return switch (locale.languageCode) {
      'en' => const EnglishStrings(),
      _ => const ArabicStrings(),
    };
  }

  /// Locale this instance speaks. Used for `intl` number/date formatting so a
  /// currency amount is not formatted with English digits in an Arabic UI.
  String get localeName;

  // ── App ────────────────────────────────────────────────────────────────
  String get appTitle;

  // ── Common ─────────────────────────────────────────────────────────────
  String get commonOk;
  String get commonCancel;
  String get commonRetry;
  String get commonSave;
  String get commonClose;
  String get commonConfirm;
  String get commonBack;
  String get commonDone;
  String get commonOptional;
  String get commonRequired;
  String get commonNone;
  String get commonRefresh;
  String get commonLoading;
  String get commonErrorGeneric;

  /// Shown on a 403: the login works but is not provisioned as a courier.
  /// Names the fix and who performs it, because the courier cannot do it.
  String get commonErrorNotProvisioned;
  String get commonErrorNoConnection;
  String get commonOffline;
  String get commonSavedWillSend;
  String get commonSent;
  String get commonHoldToConfirm;

  /// "3 actions waiting to be sent"
  String queuedActions(int count);

  /// "2 actions failed — tap to review"
  String failedActions(int count);

  // ── Consent (PDPL) ─────────────────────────────────────────────────────
  String get consentTitle;
  String get consentIntro;
  String get consentPointOnlyOnDuty;
  String get consentPointStopsAtEnd;
  String get consentPointWhatIsStored;
  String get consentPointWhyDoorPin;
  String get consentAccept;
  String get consentDecline;
  String get consentDeclineExplain;

  // ── Auth ───────────────────────────────────────────────────────────────
  String get loginTitle;
  String get loginSubtitle;
  String get loginPhoneLabel;
  String get loginPinLabel;
  String get loginButton;
  String get loginPhoneRequired;
  String get loginPinRequired;
  String get loginFailed;
  String get loginDeviceBoundElsewhere;
  String get loginNotACourier;
  String get logout;
  String get logoutConfirm;

  // ── Duty ───────────────────────────────────────────────────────────────
  String get dutyStartTitle;
  String get dutyBranchLabel;
  String get dutyVehicleLabel;
  String get dutyPlateLabel;
  String get dutyOpeningFloatLabel;
  String get dutyStartButton;
  String get dutyEndTitle;
  String get dutyClosingCashLabel;
  String get dutyEndButton;
  String get dutyEndConfirm;
  String get dutyNotStartedTitle;
  String get dutyNotStartedBody;
  String get dutyBlockedByTrackingTitle;
  String get dutyBlockedByTrackingBody;
  String get dutyOpenTrackingHealth;
  String dutyOpenSince(String time);

  // ── Run sheet ──────────────────────────────────────────────────────────
  String get runTitle;
  String get runEmpty;
  String get runEmptyHint;
  String runProgress(int done, int total);
  String get runToCollect;
  String get runStopNumber;

  // Route + arrival times (topic courier-route-eta).
  /// "ETA 7:18 PM · in 13 min" — [time] is already formatted, [minutes] >= 1.
  String stopEta(String time, int minutes);

  /// Same without the countdown, for an arrival that is due now.
  String stopEtaAt(String time);
  String stopLateBy(int minutes);
  String get timeAm;
  String get timePm;

  /// "13 min" / "1 h 5 min".
  String durationShort(int hours, int minutes);
  String distanceKm(String km);

  /// Header line: "Route 42 min · finish 7:47 PM · 18.3 km".
  String routeSummaryLine(String duration, String distance);
  String routeFinishAt(String time);
  String get routeApproximate;
  String routeSaving(int minutes);

  /// Heading over the first stop still to do.
  String get runNextStop;

  /// Heading over the rest of the list.
  String get runOtherStops;

  // ── Status bar (duty • tracking • orders) ──────────────────────────────
  String get statusOnShift;
  String get statusOffShift;

  /// "3 orders in hand"
  String statusOrdersInHand(int count);

  /// Greeting on the start-of-shift card: "Hi, Ahmed".
  String dutyGreeting(String name);

  // ── Stop detail ────────────────────────────────────────────────────────
  String get stopTitle;
  String get stopCall;
  String get stopWhatsapp;
  String get stopNavigate;
  String get stopAmountToCollect;
  String get stopItems;
  String get stopAddress;
  String get stopLandmark;
  String get stopNotes;
  String get stopArrived;

  /// Trip leg. The courier is setting off toward this one customer, which is
  /// what opens that customer's live map — see services/delivery_leg.
  String get stopStartDelivery;
  String get stopStopSharing;
  String get stopSharingLive;
  String get stopConfirmStartTitle;
  String get stopConfirmStartBody;
  String get stopDelivered;
  String get stopFailed;
  String get stopNoPhone;
  String get stopNoPin;
  String get stopNoDialer;
  String get stopNoWhatsapp;
  String get stopNoMapsApp;
  String get stopConfirmArrivedTitle;
  String get stopConfirmArrivedBody;
  String get stopConfirmFailedTitle;
  String get stopAlreadyArrived;
  String get stopAlreadyDelivered;
  String stopAttempt(int number);
  String get stopPaid;
  String get stopUnpaid;

  // ── Failure reasons ────────────────────────────────────────────────────
  String get failureTitle;
  String get failureChooseReason;
  String get failureNotesLabel;
  String get failureSubmit;
  String get failureReasonsUnavailable;

  // ── POD ────────────────────────────────────────────────────────────────
  String get podTitle;
  String get podPhotoSection;
  String get podTakePhoto;
  String get podRetakePhoto;
  String get podSignatureSection;
  String get podClearSignature;
  String get podOtpSection;
  String get podOtpHint;
  String get podRecipientLabel;
  String get podCollectedLabel;
  String get podLocationSection;
  String get podLocationCapturing;
  String get podLocationMissing;
  String get podLocationRetry;
  String podLocationAccuracy(int metres);
  String get podLocationWeak;
  String get podLocationMocked;
  String get podSubmit;
  String get podNothingCaptured;
  String podPhotoSize(int kilobytes);
  String get podCameraUnavailable;

  // ── Delivery code + location gate ──────────────────────────────────────
  String get deliveryCodeTitle;
  String get deliveryCodeBody;
  String get deliveryCodeLabel;
  String get deliveryCodeConfirm;
  String get deliveryCodeIncomplete;
  String get deliveryCodeWrongFallback;
  String get deliveryCodeLockedTitle;
  String get deliveryCodeLockedBody;
  String get gateStaleTitle;
  String get gateStaleBody;
  String get gateStaleIphoneHint;
  String get gateRefreshAndRetry;
  String get gateSendLocationNow;
  String get gateOpenOwnTracks;
  String get gateTooFarTitle;
  String get gateTooFarBody;
  String get gateMismatchTitle;
  String get gateMismatchBody;
  String get gateMockTitle;
  String get gateMockBody;
  String get gateLocationUnavailable;
  String get gateLocationSent;
  String get gateLocationNotUploaded;

  // Customer pin feedback (courier-pin-feedback)
  String pinFarQuestion(int metres);
  String get pinFarYes;
  String get pinFarNo;
  String get pinWrongLink;
  String get pinWrongFlagged;
  String get pinNoFixNote;

  // Failed-delivery photo
  String get failedPhotoSection;
  String get failedPhotoRequired;
  String get failedPhotoTake;
  String get failedPhotoRetake;
  String get failedPhotoRefused;
  String get gateRunBanner;

  // ── Cash ───────────────────────────────────────────────────────────────
  String get cashTitle;
  String get cashCollectedToday;
  String get cashExpectedTotal;
  String get cashOpeningFloat;
  String get cashDeclareDeposit;
  String get cashAmountLabel;
  String get cashMethodLabel;
  String get cashMethodCash;
  String get cashMethodInstapay;
  String get cashReferenceLabel;
  String get cashReferenceHintCash;
  String get cashReferenceHintInstapay;
  String get cashPhotoLabel;
  String get cashDeclareSubmit;
  String get cashAmountInvalid;
  String get cashDeclaredPending;
  String get cashNoDeposits;
  String get cashStatusPending;
  String get cashStatusConfirmed;
  String get cashStatusRejected;

  // ── My account ─────────────────────────────────────────────────────────
  String get accountTitle;
  String get accountUnsettled;
  String get accountCollectedToday;
  String get accountFeesEarned;
  String get accountDeductions;
  String get accountSettlementHistory;
  String get accountReadOnlyNote;
  String get accountNoHistory;

  // ── Tracking + health ──────────────────────────────────────────────────
  String get trackingRunning;
  String get trackingStopped;
  String get trackingNotificationTitle;
  String get trackingNotificationBody;
  String get healthTitle;
  String get healthAllGood;
  String healthProblemCount(int count);
  String get healthCheckLocationPermission;
  String get healthCheckLocationServices;
  String get healthCheckNotificationPermission;
  String get healthCheckBatteryExemption;
  String get healthCheckAutostart;
  String get healthCheckLastPing;
  String get healthCheckQueue;
  String get healthCheckStorage;
  String get healthFix;
  String get healthOpenSettings;
  String get healthGrant;
  String get healthNeverPinged;
  String healthLastPingAgo(String ago);
  String get healthStalePing;
  String get healthQueueEphemeral;
  String get healthAutostartHint;
  String get healthOemUnknown;

  // ── iPhone tracking (web build) ────────────────────────────────────────
  String get iphoneSetupTitle;
  String get iphoneSetupIntro;
  String get iphoneSetupInstall;
  String get iphoneSetupImport;
  String get iphoneSetupCopyLink;
  String get iphoneSetupLinkCopied;
  String get iphoneSetupChecklistTitle;
  String get iphoneSetupStepAlways;
  String get iphoneSetupStepPrecise;
  String get iphoneSetupStepBackgroundRefresh;
  String get iphoneSetupStepLowPower;
  String get iphoneSetupStepHomeScreen;
  String get iphoneSetupFailed;
  String get iphoneStatusTitle;
  String get iphoneStatusNever;
  String iphoneStatusHeardAgo(int seconds);
  String get iphoneStatusModeMove;
  String get iphoneStatusModeSignificant;
  String get iphoneStatusModeUnknown;
  String iphoneStatusStops(int open, int pinned);
  String get iphoneStatusDutyOpen;
  String get iphoneStatusDutyClosed;

  // ── Pending actions ────────────────────────────────────────────────────
  String get pendingTitle;
  String get pendingEmpty;
  String get pendingRetryAll;
  String get pendingRetry;
  String get pendingDiscard;
  String get pendingDiscardConfirm;
  String pendingAttempts(int attempts, int max);

  // ── Settings ───────────────────────────────────────────────────────────
  String get settingsTitle;
  String get settingsLanguage;
  String get settingsLanguageArabic;
  String get settingsLanguageEnglish;
  String get settingsDeviceId;
  String get settingsAppVersion;
  String get settingsDiagnostics;

  // ── Forced update ──────────────────────────────────────────────────────
  String get updateRequiredTitle;
  String get updateRequiredBody;
  String updateBuildLine(String current, String required);
  String get updateDownloadButton;
  String get updateRecheckButton;
  String get updateOpenFailed;
  String get updateInstallHint;
  // iPhone wording: the update comes from the App Store / TestFlight, not an APK.
  String get updateRequiredBodyIos;
  String get updateDownloadButtonIos;
  String get updateInstallHintIos;

  // ── iPhone background location pre-prompt ───────────────────────────────
  String get iosLocationPromptTitle;
  String get iosLocationPromptBody;
  String get iosLocationPromptContinue;
  String get iosLocationPromptNotNow;

  // ── Relative time ──────────────────────────────────────────────────────
  String get timeJustNow;
  String timeMinutesAgo(int minutes);
  String timeHoursAgo(int hours);
  String timeDaysAgo(int days);
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppStrings.supportedLocales.any((l) => l.languageCode == locale.languageCode);

  /// [SynchronousFuture], not `async`.
  ///
  /// A real Future here means `Localizations` has nothing to hand out on the
  /// first frame, so the whole app renders empty until a microtask completes —
  /// a visible flash on a cheap handset, and in widget tests every finder comes
  /// back empty after a single `pumpWidget`. The strings are compiled-in
  /// constants; there is nothing to wait for.
  @override
  Future<AppStrings> load(Locale locale) =>
      SynchronousFuture<AppStrings>(AppStrings.forLocale(locale));

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}

/// `context.s.runTitle` reads better than `AppStrings.of(context).runTitle` at
/// the hundred call sites that need it.
extension AppStringsContext on BuildContext {
  AppStrings get s => AppStrings.of(this);
}
