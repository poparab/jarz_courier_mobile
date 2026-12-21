import 'app_strings.dart';

/// English strings. Secondary locale — present for supervisors, QA and the
/// occasional expat manager, not for couriers.
class EnglishStrings extends AppStrings {
  const EnglishStrings();

  @override
  String get localeName => 'en';

  @override
  String get appTitle => 'Jarz Courier';

  // ── Common ─────────────────────────────────────────────────────────────
  @override
  String get commonOk => 'OK';
  @override
  String get commonCancel => 'Cancel';
  @override
  String get commonRetry => 'Try again';
  @override
  String get commonSave => 'Save';
  @override
  String get commonClose => 'Close';
  @override
  String get commonConfirm => 'Confirm';
  @override
  String get commonBack => 'Back';
  @override
  String get commonDone => 'Done';
  @override
  String get commonOptional => 'Optional';
  @override
  String get commonRequired => 'Required';
  @override
  String get commonNone => 'None';
  @override
  String get commonRefresh => 'Refresh';
  @override
  String get commonLoading => 'Loading…';
  @override
  String get commonErrorGeneric => 'Something went wrong. Try again.';

  @override
  String get commonErrorNotProvisioned =>
      'Your account is not set up as a courier yet. '
      'Ask a manager to add you as a courier for your branch.';
  @override
  String get commonErrorNoConnection => 'No internet';
  @override
  String get commonOffline => 'Offline — your work is saved and will send itself';
  @override
  String get commonSavedWillSend => 'Saved — will send when there is signal';
  @override
  String get commonSent => 'Sent';
  @override
  String get commonHoldToConfirm => 'Press and hold to confirm';

  @override
  String queuedActions(int count) => '$count waiting to be sent';

  @override
  String failedActions(int count) => '$count failed — tap to review';

  // ── Consent ────────────────────────────────────────────────────────────
  @override
  String get consentTitle => 'Location sharing';
  @override
  String get consentIntro =>
      'Before you start, you must agree to share your location. Read all of this:';
  @override
  String get consentPointOnlyOnDuty =>
      'Your location is shared ONLY while a duty session is active — after you start your shift in this app.';
  @override
  String get consentPointStopsAtEnd =>
      'The moment you end your shift, tracking stops completely. There is no tracking off shift.';
  @override
  String get consentPointWhatIsStored =>
      'What is stored: where you travel during a shift, and exactly where you stood when you delivered each order.';
  @override
  String get consentPointWhyDoorPin =>
      'This lets us pin the customer\'s door correctly, so the next delivery is faster.';
  @override
  String get consentAccept => 'I agree';
  @override
  String get consentDecline => 'I do not agree';
  @override
  String get consentDeclineExplain =>
      'Without agreeing you cannot use this app. Please speak to your manager.';

  // ── Auth ───────────────────────────────────────────────────────────────
  @override
  String get loginTitle => 'Sign in';
  @override
  String get loginSubtitle => 'Your phone number and PIN';
  @override
  String get loginPhoneLabel => 'Phone number';
  @override
  String get loginPinLabel => 'PIN';
  @override
  String get loginButton => 'Sign in';
  @override
  String get loginPhoneRequired => 'Enter your phone number';
  @override
  String get loginPinRequired => 'Enter your PIN';
  @override
  String get loginFailed => 'Wrong phone number or PIN';
  @override
  String get loginDeviceBoundElsewhere =>
      'Your account is bound to another phone. Ask your manager to unbind it.';
  @override
  String get loginNotACourier =>
      'This account is not registered as a courier. Speak to your manager.';
  @override
  String get logout => 'Sign out';
  @override
  String get logoutConfirm =>
      'Sure? If anything is still waiting to send, better to wait until it does.';

  // ── Duty ───────────────────────────────────────────────────────────────
  @override
  String get dutyStartTitle => 'Start shift';
  @override
  String get dutyBranchLabel => 'Branch';
  @override
  String get dutyVehicleLabel => 'Vehicle';
  @override
  String get dutyPlateLabel => 'Plate';
  @override
  String get dutyOpeningFloatLabel => 'Change you are carrying';
  @override
  String get dutyStartButton => 'Start shift';
  @override
  String get dutyEndTitle => 'End shift';
  @override
  String get dutyClosingCashLabel => 'Cash you have now';
  @override
  String get dutyEndButton => 'End shift';
  @override
  String get dutyEndConfirm =>
      'This ends your shift and stops tracking. Sure?';
  @override
  String get dutyNotStartedTitle => 'No shift open';
  @override
  String get dutyNotStartedBody => 'Start your shift to see your orders.';
  @override
  String get dutyBlockedByTrackingTitle => 'Tracking is not healthy';
  @override
  String get dutyBlockedByTrackingBody =>
      'You cannot start a shift while tracking is broken. Fix the problems below.';
  @override
  String get dutyOpenTrackingHealth => 'Check tracking';
  @override
  String dutyOpenSince(String time) => 'On shift since $time';

  // ── Run sheet ──────────────────────────────────────────────────────────
  @override
  String get runTitle => 'Today\'s orders';
  @override
  String get runEmpty => 'No orders';
  @override
  String get runEmptyHint =>
      'If you expected orders, pull down to refresh or call the branch.';
  @override
  String runProgress(int done, int total) => '$done of $total delivered';
  @override
  String get runToCollect => 'To collect';
  @override
  String stopEta(String time, int minutes) => 'ETA $time · in $minutes min';
  @override
  String stopEtaAt(String time) => 'ETA $time';
  @override
  String stopLateBy(int minutes) => 'Late $minutes min';
  @override
  String get timeAm => 'AM';
  @override
  String get timePm => 'PM';
  @override
  String durationShort(int hours, int minutes) {
    if (hours <= 0) return '$minutes min';
    if (minutes <= 0) return '$hours h';
    return '$hours h $minutes min';
  }

  @override
  String distanceKm(String km) => '$km km';
  @override
  String routeSummaryLine(String duration, String distance) =>
      'Route $duration · $distance';
  @override
  String routeFinishAt(String time) => 'finish $time';
  @override
  String get routeApproximate => 'approx.';
  @override
  String routeSaving(int minutes) => 'This order saves $minutes min';
  @override
  String get runStopNumber => 'Stop';
  @override
  String get runNextStop => 'Next order';
  @override
  String get runOtherStops => 'All orders';

  // ── Status bar ─────────────────────────────────────────────────────────
  @override
  String get statusOnShift => 'On shift';
  @override
  String get statusOffShift => 'Off shift';
  @override
  String statusOrdersInHand(int count) =>
      count == 1 ? '1 order in hand' : '$count orders in hand';
  @override
  String dutyGreeting(String name) => 'Hi, $name';

  // ── Stop ───────────────────────────────────────────────────────────────
  @override
  String get stopTitle => 'Order';
  @override
  String get stopCall => 'Call';
  @override
  String get stopWhatsapp => 'WhatsApp';
  @override
  String get stopNavigate => 'Navigate';
  @override
  String get stopAmountToCollect => 'Collect';
  @override
  String get stopItems => 'Items';
  @override
  String get stopAddress => 'Address';
  @override
  String get stopLandmark => 'Landmark';
  @override
  String get stopNotes => 'Notes';
  @override
  String get stopArrived => 'Arrived';
  @override
  String get stopStartDelivery => 'Start delivery';
  @override
  String get stopStopSharing => 'Stop sharing';
  @override
  String get stopSharingLive => 'Customer can see you on the map';
  @override
  String get stopConfirmStartTitle => 'Start delivery to this customer?';
  @override
  String get stopConfirmStartBody =>
      'They will see you moving on a live map until you deliver. Only this '
      'customer can see you.';
  @override
  String get stopDelivered => 'Delivered';
  @override
  String get stopFailed => 'Failed';
  @override
  String get stopNoPhone => 'No phone number';
  @override
  String get stopNoPin => 'No pin for this address';
  @override
  String get stopNoDialer => 'Cannot open the dialler';
  @override
  String get stopNoWhatsapp => 'WhatsApp is not installed';
  @override
  String get stopNoMapsApp => 'No maps app installed';
  @override
  String get stopConfirmArrivedTitle => 'Confirm arrival';
  @override
  String get stopConfirmArrivedBody =>
      'This records that you are at the customer\'s door now.';
  @override
  String get stopConfirmFailedTitle => 'Delivery failed';
  @override
  String get stopAlreadyArrived => 'Arrival recorded';
  @override
  String get stopAlreadyDelivered => 'Delivered';
  @override
  String stopAttempt(int number) => 'Attempt $number';
  @override
  String get stopPaid => 'Paid';
  @override
  String get stopUnpaid => 'Collect on delivery';

  // ── Failure ────────────────────────────────────────────────────────────
  @override
  String get failureTitle => 'Why did it fail?';
  @override
  String get failureChooseReason => 'Choose a reason';
  @override
  String get failureNotesLabel => 'More detail';
  @override
  String get failureSubmit => 'Record';
  @override
  String get failureReasonsUnavailable =>
      'Reasons could not be loaded. This needs internet at least once.';

  // ── POD ────────────────────────────────────────────────────────────────
  @override
  String get podTitle => 'Proof of delivery';
  @override
  String get podPhotoSection => 'Photo';
  @override
  String get podTakePhoto => 'Take photo';
  @override
  String get podRetakePhoto => 'Retake';
  @override
  String get podSignatureSection => 'Signature';
  @override
  String get podClearSignature => 'Clear';
  @override
  String get podOtpSection => 'OTP';
  @override
  String get podOtpHint => 'The code sent to the customer';
  @override
  String get podRecipientLabel => 'Who received it';
  @override
  String get podCollectedLabel => 'Amount collected';
  @override
  String get podLocationSection => 'Location';
  @override
  String get podLocationCapturing => 'Getting location…';
  @override
  String get podLocationMissing => 'Could not get a location';
  @override
  String get podLocationRetry => 'Get location again';
  @override
  String podLocationAccuracy(int metres) => 'Accurate to about ${metres}m';
  @override
  String get podLocationWeak =>
      'The fix is weak. If you can, step out from under cover and try again.';
  @override
  String get podLocationMocked =>
      'This location came from a mock provider. It will be stored but not trusted.';
  @override
  String get podSubmit => 'Confirm delivery';
  @override
  String get podNothingCaptured => 'Take a photo or capture a signature first';
  @override
  String podPhotoSize(int kilobytes) => 'Photo is ${kilobytes}KB';
  @override
  String get podCameraUnavailable => 'Camera is not available';

  // ── Delivery code + location gate ──────────────────────────────────────
  @override
  String get deliveryCodeTitle => 'Delivery code from the customer';

  @override
  String get deliveryCodeBody => 'Ask the customer for the 4-digit code they received and type it here.';

  @override
  String get deliveryCodeLabel => '4-digit code';

  @override
  String get deliveryCodeConfirm => 'Confirm delivery';

  @override
  String get deliveryCodeIncomplete => 'Enter all 4 digits';

  @override
  String get deliveryCodeWrongFallback => 'That code is not right. Check it with the customer and try again.';

  @override
  String get deliveryCodeLockedTitle => 'Too many wrong codes';

  @override
  String get deliveryCodeLockedBody => 'Too many wrong codes, call the branch; staff will close this order.';

  @override
  String get gateStaleTitle => 'Your location is not updating';

  @override
  String get gateStaleBody => 'The server has no recent location from your phone, so it cannot confirm you are at the customer.';

  @override
  String get gateStaleIphoneHint => 'Open OwnTracks and make sure it is running, then send your location.';

  @override
  String get gateRefreshAndRetry => 'Refresh my location and try again';

  @override
  String get gateSendLocationNow => 'Send my location now';

  @override
  String get gateOpenOwnTracks => 'Open OwnTracks';

  @override
  String get gateTooFarTitle => 'You are too far from the customer';

  @override
  String get gateTooFarBody => 'Move closer to the customer and try again.';

  @override
  String get gateMismatchTitle => 'Your location does not match';

  @override
  String get gateMismatchBody => 'The location from your phone and your tracked location disagree. Refresh your location and try again.';

  @override
  String get gateMockTitle => 'Fake location detected';

  @override
  String get gateMockBody => 'Turn off any mock-location app on this phone, then try again.';

  @override
  String get gateLocationUnavailable => 'Could not get your location. Make sure location is on, then try again.';

  @override
  String get gateLocationSent => 'Location sent';

  @override
  String pinFarQuestion(int metres) =>
      'You are about $metres m from the saved location. Is the customer at a different place?';

  @override
  String get pinFarYes => 'The customer is here — save this spot';

  @override
  String get pinFarNo => 'No, just deliver';

  @override
  String get pinWrongLink => "Customer's location is wrong?";

  @override
  String get pinWrongFlagged => 'Location flagged for review';

  @override
  String get pinNoFixNote =>
      'Delivered, but we could not save this spot — no clear GPS fix.';

  @override
  String get failedPhotoSection => 'Photo of the door or parcel';

  @override
  String get failedPhotoRequired => 'A photo is required to record this';

  @override
  String get failedPhotoTake => 'Take photo';

  @override
  String get failedPhotoRetake => 'Retake photo';

  @override
  String get failedPhotoRefused =>
      'A photo is required for a failed delivery. Take one and record it again.';

  @override
  String get gateLocationNotUploaded => 'Got your location but could not send it. Check your signal.';

  @override
  String get gateRunBanner => 'Location not updating — the delivery buttons will be refused';

  // ── Cash ───────────────────────────────────────────────────────────────
  @override
  String get cashTitle => 'Cash';
  @override
  String get cashCollectedToday => 'Collected today';
  @override
  String get cashExpectedTotal => 'Expected to collect';
  @override
  String get cashOpeningFloat => 'Opening float';
  @override
  String get cashDeclareDeposit => 'Declare a hand-over';
  @override
  String get cashAmountLabel => 'Amount';
  @override
  String get cashMethodLabel => 'Method';
  @override
  String get cashMethodCash => 'Cash by hand';
  @override
  String get cashMethodInstapay => 'InstaPay';
  @override
  String get cashReferenceLabel => 'Reference';
  @override
  String get cashReferenceHintCash => 'Who you handed the cash to';
  @override
  String get cashReferenceHintInstapay => 'Transaction reference';
  @override
  String get cashPhotoLabel => 'Receipt photo';
  @override
  String get cashDeclareSubmit => 'Declare';
  @override
  String get cashAmountInvalid => 'Enter a valid amount';
  @override
  String get cashDeclaredPending =>
      'Recorded. Waiting for a manager to confirm.';
  @override
  String get cashNoDeposits => 'No hand-overs';
  @override
  String get cashStatusPending => 'Waiting for confirmation';
  @override
  String get cashStatusConfirmed => 'Confirmed';
  @override
  String get cashStatusRejected => 'Rejected';

  // ── Account ────────────────────────────────────────────────────────────
  @override
  String get accountTitle => 'My account';
  @override
  String get accountUnsettled => 'Unsettled balance';
  @override
  String get accountCollectedToday => 'Collected today';
  @override
  String get accountFeesEarned => 'Fees earned';
  @override
  String get accountDeductions => 'Deductions';
  @override
  String get accountSettlementHistory => 'Settlement history';
  @override
  String get accountReadOnlyNote =>
      'These figures come from the system. If something looks wrong, speak to your manager.';
  @override
  String get accountNoHistory => 'No settlements yet';

  // ── Tracking + health ──────────────────────────────────────────────────
  @override
  String get trackingRunning => 'Tracking is on';
  @override
  String get trackingStopped => 'Tracking is off';
  @override
  String get trackingNotificationTitle => 'Jarz — on shift';
  @override
  String get trackingNotificationBody =>
      'Your location is shared with the branch while you are on shift';
  @override
  String get healthTitle => 'Tracking check';
  @override
  String get healthAllGood => 'Everything is fine';
  @override
  String healthProblemCount(int count) => '$count problem(s)';
  @override
  String get healthCheckLocationPermission => 'Location permission';
  @override
  String get healthCheckLocationServices => 'Location services (GPS)';
  @override
  String get healthCheckNotificationPermission => 'Notification permission';
  @override
  String get healthCheckBatteryExemption => 'Battery optimisation exemption';
  @override
  String get healthCheckAutostart => 'Autostart';
  @override
  String get healthCheckLastPing => 'Last location ping';
  @override
  String get healthCheckQueue => 'Waiting actions';
  @override
  String get healthCheckStorage => 'Storage';
  @override
  String get healthFix => 'Fix';
  @override
  String get healthOpenSettings => 'Open settings';
  @override
  String get healthGrant => 'Allow';
  @override
  String get healthNeverPinged => 'No ping yet';
  @override
  String healthLastPingAgo(String ago) => 'Last ping $ago';
  @override
  String get healthStalePing =>
      'No location ping for a while. Check that the phone is not killing the app.';
  @override
  String get healthQueueEphemeral =>
      'Storage is not working. If the app closes, waiting work will be lost.';
  @override
  String get healthAutostartHint =>
      'This phone kills apps by itself. Enable autostart for Jarz.';
  @override
  String get healthOemUnknown =>
      'No autostart screen found for this phone. Look under battery settings.';

  @override
  String get iphoneSetupTitle => 'iPhone location tracking';
  @override
  String get iphoneSetupIntro =>
      'Safari cannot send your location in the background. Install the free '
      'OwnTracks app, then import your settings with one tap.';
  @override
  String get iphoneSetupInstall => 'Install OwnTracks';
  @override
  String get iphoneSetupImport => 'Import my settings into OwnTracks';
  @override
  String get iphoneSetupCopyLink => 'Copy setup link';
  @override
  String get iphoneSetupLinkCopied => 'Link copied';
  @override
  String get iphoneSetupChecklistTitle => 'Then check in iPhone Settings';
  @override
  String get iphoneSetupStepAlways =>
      'OwnTracks → Location → Always (not "While Using")';
  @override
  String get iphoneSetupStepPrecise => 'OwnTracks → Location → Precise Location ON';
  @override
  String get iphoneSetupStepBackgroundRefresh =>
      'General → Background App Refresh → OwnTracks ON';
  @override
  String get iphoneSetupStepLowPower =>
      'Battery → Low Power Mode OFF during your shift';
  @override
  String get iphoneSetupStepHomeScreen =>
      'In Safari, Share → Add to Home Screen, and open this app from there';
  @override
  String get iphoneSetupFailed => 'Could not load the iPhone setup. Try again.';
  @override
  String get iphoneStatusTitle => 'Is it working?';
  @override
  String get iphoneStatusNever => 'The server has never heard from your phone';
  @override
  String iphoneStatusHeardAgo(int seconds) => seconds < 90
      ? 'Last position received $seconds s ago'
      : 'Last position received ${(seconds / 60).round()} min ago';
  @override
  String get iphoneStatusModeMove => 'Tracking mode: continuous';
  @override
  String get iphoneStatusModeSignificant => 'Tracking mode: battery saving';
  @override
  String get iphoneStatusModeUnknown => 'Tracking mode: not reported yet';
  @override
  String iphoneStatusStops(int open, int pinned) =>
      '$open orders out, $pinned with a map pin';
  @override
  String get iphoneStatusDutyOpen => 'Shift is open';
  @override
  String get iphoneStatusDutyClosed => 'No open shift';

  // ── Pending actions ────────────────────────────────────────────────────
  @override
  String get pendingTitle => 'Waiting actions';
  @override
  String get pendingEmpty => 'Nothing waiting';
  @override
  String get pendingRetryAll => 'Try to send all';
  @override
  String get pendingRetry => 'Try again';
  @override
  String get pendingDiscard => 'Discard';
  @override
  String get pendingDiscardConfirm =>
      'Discarding means it will never be sent. Sure?';
  @override
  String pendingAttempts(int attempts, int max) => 'Attempt $attempts of $max';

  // ── Settings ───────────────────────────────────────────────────────────
  @override
  String get settingsTitle => 'Settings';
  @override
  String get settingsLanguage => 'Language';
  @override
  String get settingsLanguageArabic => 'العربية';
  @override
  String get settingsLanguageEnglish => 'English';
  @override
  String get settingsDeviceId => 'Device id';
  @override
  String get settingsAppVersion => 'App version';
  @override
  String get settingsDiagnostics => 'Diagnostics';

  // ── Forced update ──────────────────────────────────────────────────────
  @override
  String get updateRequiredTitle => 'Update required';
  @override
  String get updateRequiredBody =>
      'This version is out of date and can no longer run. Download and install the new version to carry on.';
  @override
  String updateBuildLine(String current, String required) =>
      'Your build: $current - required: $required';
  @override
  String get updateDownloadButton => 'Download update';
  @override
  String get updateRecheckButton => 'Check again';
  @override
  String get updateOpenFailed => 'Could not open the download link';
  @override
  String get updateInstallHint =>
      'Open the downloaded file and install it over the old app. If the phone asks to allow installs, allow it.';
  @override
  String get updateRequiredBodyIos =>
      'This version is out of date and can no longer run. Update the app from the App Store, then come back to carry on.';
  @override
  String get updateDownloadButtonIos => 'Update from the App Store';
  @override
  String get updateInstallHintIos =>
      'Open the App Store or TestFlight and tap Update. When it finishes, reopen this app and tap "Check again".';

  // ── iPhone background location pre-prompt ───────────────────────────────
  @override
  String get iosLocationPromptTitle => 'We need your location while you work';
  @override
  String get iosLocationPromptBody =>
      'Jarz Courier shares your location while you are on duty so the branch can see delivery progress and customers get accurate arrival times. '
      'Your iPhone will ask next. Choose "Allow While Using App", and "Always Allow" if it is offered, so tracking continues when you lock the screen or switch apps. '
      'Tracking stops as soon as you end your shift.';
  @override
  String get iosLocationPromptContinue => 'Continue';
  @override
  String get iosLocationPromptNotNow => 'Not now';

  // ── Relative time ──────────────────────────────────────────────────────
  @override
  String get timeJustNow => 'just now';
  @override
  String timeMinutesAgo(int minutes) => '${minutes}m ago';
  @override
  String timeHoursAgo(int hours) => '${hours}h ago';
  @override
  String timeDaysAgo(int days) => '${days}d ago';
}
