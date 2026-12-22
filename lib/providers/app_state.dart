import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';
import '../models/customer.dart';
import '../models/fruit_batch.dart';
import '../models/fruit_catalog_item.dart';
import '../models/labor_payment.dart';
import '../models/non_stock_bill_record.dart';
import '../models/sale.dart';
import '../models/sale_return.dart';
import '../models/shop_settings.dart';
import '../models/vendor.dart';
import '../models/vendor_settlement.dart';
import '../services/app_log_service.dart';
import '../services/cross_device_sync_service.dart';
import '../services/database_service.dart';
import '../services/device_id_service.dart';
import '../services/firebase_license_service.dart';
import '../services/firebase_sync_service.dart';
import '../services/google_drive_backup_service.dart';
import '../services/license_service.dart';
import '../services/receipt_renderer.dart';
import '../services/settings_service.dart';

class AppState extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;
  final SettingsService _settingsService = SettingsService();
  final DeviceIdService _deviceIdService = DeviceIdService();
  late final FirebaseSyncService _firebaseSyncService =
      FirebaseSyncService(_db, _settingsService);
  late final GoogleDriveBackupService _googleDriveService =
      GoogleDriveBackupService(_db, _settingsService);
  late final CrossDeviceSyncService _crossDeviceSyncService =
      CrossDeviceSyncService(_db, _settingsService);
  Timer? _autoRefreshTimer;
  Timer? _crossSyncPollTimer;

  bool _isLoading = true;
  bool _isLocked = false;
  bool _isSyncingCloud = false;
  bool _isCrossSyncBusy = false;
  CrossDeviceRoomInfo? _crossDeviceRoomInfo;
  int _billsSinceLastFirebaseSync = 0;
  String? _pendingPosAction;

  void requestPosAction(String action) {
    _pendingPosAction = action;
    notifyListeners();
  }

  String? consumePendingPosAction() {
    final action = _pendingPosAction;
    _pendingPosAction = null;
    return action;
  }
  bool _licenseExpiryNotified = false;
  String _deviceId = '';
  String _appSignatureSha1 = '';
  LicenseVerificationResult _licenseResult =
      const LicenseVerificationResult(status: LicenseStatus.none);
  ShopSettings _settings = const ShopSettings();
  List<FruitCatalogItem> _fruits = [];
  List<Vendor> _vendors = [];
  List<FruitBatch> _allBatches = [];
  List<Customer> _customers = [];
  List<Sale> _recentSales = [];
  List<Sale> _allRecentSales = [];
  List<FruitBatch> _purchasedBatches = [];
  List<SaleReturn> _recentReturns = [];
  List<LaborPayment> _recentLaborPayments = [];
  List<VendorUnsettledSummary> _vendorSummaries = [];
  DailyReportSummary? _todaySummary;
  double _totalCustomerOutstanding = 0.0;

  bool get isLoading => _isLoading;
  bool get isLocked => _isLocked;
  bool get isSyncingCloud => _isSyncingCloud;
  CrossDeviceRoomInfo? get crossDeviceRoomInfo => _crossDeviceRoomInfo;
  String get deviceId => _deviceId;
  String get appSignatureSha1 => _appSignatureSha1;
  String? get firebaseProjectId => FirebaseSyncService.activeProjectId;
  String? get cloudAccountEmail =>
      FirebaseSyncService.currentAuthUser?.email ??
      GoogleDriveBackupService.sharedCurrentUser?.email;
  LicenseVerificationResult get licenseResult => _licenseResult;
  bool get isFullAccess => _licenseResult.isFullAccess;
  bool get isFreeTier => !_licenseResult.isFullAccess;
  bool get isPhoneSignedIn =>
      _settings.phoneSignInCompleted &&
      _settings.signedInPhone.trim().isNotEmpty;
  GoogleDriveBackupService get googleDriveService => _googleDriveService;
  ShopSettings get settings => _settings;
  AppStrings get strings => AppStrings(_settings.language);
  List<FruitCatalogItem> get fruits => _fruits;
  List<Vendor> get vendors => _vendors;
  List<FruitBatch> get allBatches => _allBatches;
  List<FruitBatch> get availableBatches =>
      _allBatches.where((b) => b.hasRemainingStock).toList();
  List<Customer> get customers => _customers;
  List<Sale> get recentSales => _recentSales;
  List<Sale> get allRecentSales => _allRecentSales;
  List<FruitBatch> get purchasedBatches => _purchasedBatches;
  List<SaleReturn> get recentReturns => _recentReturns;
  List<LaborPayment> get recentLaborPayments => _recentLaborPayments;
  List<VendorUnsettledSummary> get vendorSummaries => _vendorSummaries;
  DailyReportSummary? get todaySummary => _todaySummary;
  double get totalCustomerOutstanding => _totalCustomerOutstanding;

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();
    await AppLogService.instance.initialize();
    _deviceId = await _deviceIdService.getDeviceId();
    _appSignatureSha1 = await _deviceIdService.getAppSignatureSha1();
    _settings = await _settingsService.loadSettings();
    _recomputeLicense();
    _isLocked = isFullAccess &&
        _settings.appLockEnabled &&
        _settings.appLockPin.trim().isNotEmpty;
    await refreshAll();
    _configureAutoRefreshTimer();
    _configureCrossSyncPollTimer();
    final fbReady = await FirebaseSyncService.ensureInitialized();
    AppLogService.instance.info(
      'System',
      'App started (v1.2.4)',
      details:
          'DeviceID: $_deviceId | Plan: ${isFullAccess ? 'Full Access' : 'Free Tier'} | Firebase: ${fbReady ? (firebaseProjectId ?? 'Connected') : 'Not configured'}${_appSignatureSha1.isNotEmpty ? ' | SHA-1: $_appSignatureSha1' : ''}',
    );
    _isLoading = false;
    notifyListeners();
    _notifyLicenseExpiryIfSoon();
    // Quietly sync license status with Firebase on startup (auto-unlocks issued/upgraded plans & enforces revocations)
    if (isPhoneSignedIn) {
      unawaited(checkCloudLicenseSilently());
      if (isFullAccess && _settings.crossDeviceSyncEnabled) {
        unawaited(_pollCrossDeviceSilently());
      }
    }
  }

  void _notifyLicenseExpiryIfSoon() {
    if (_licenseExpiryNotified) return;
    if (!isFullAccess) return;
    final daysLeft = _licenseResult.daysRemaining;
    if (daysLeft < 0 || daysLeft > 3) return;
    _licenseExpiryNotified = true;
    final exp = _licenseResult.expiryDate;
    final expStr = exp != null
        ? '${exp.year}-${exp.month.toString().padLeft(2, '0')}-${exp.day.toString().padLeft(2, '0')}'
        : '';
    final isSi = _settings.language == AppLanguage.si;
    final title = isSi
        ? 'බලපත්‍රය ඉක්මනින් කල් ඉකුත් වේ'
        : 'License Expiring Soon';
    final body = daysLeft == 0
        ? (isSi
            ? 'ඔබගේ Full Access බලපත්‍රය අද ($expStr) කල් ඉකුත් වේ. කරුණාකර අලුත් කරන්න.'
            : 'Your Full Access license expires TODAY ($expStr). Please renew to avoid interruption.')
        : (isSi
            ? 'ඔබගේ Full Access බලපත්‍රය තව දින $daysLeft කින් ($expStr) කල් ඉකුත් වේ.'
            : 'Your Full Access license expires in $daysLeft day${daysLeft == 1 ? '' : 's'} ($expStr). Please renew soon.');
    AppLogService.instance.warn(
      'License',
      'License expiry reminder ($daysLeft day(s) left)',
      details: body,
    );
    unawaited(
      _deviceIdService.showNotification(
        title: title,
        body: body,
        id: 2100,
        channel: 'license',
      ),
    );
  }

  /// Syncs license state with Firebase `pos_licenses/{deviceId}` in background:
  /// - Auto-unlocks Full Access if admin issued or upgraded a plan.
  /// - Reverts to Free Tier if admin revoked/removed the plan.
  /// - Never disrupts local offline license when offline.
  Future<bool> checkCloudLicenseSilently() async {
    final lookup = await FirebaseLicenseService.lookupLicenseForDevice(
      deviceId: _deviceId,
    );
    if (!lookup.reachable) return false;
    final cloud = lookup.record;
    if (cloud == null) return false;

    if (cloud.isRevoked) {
      if (_settings.licenseKey.isNotEmpty) {
        await revokeLocalLicense();
      }
      return false;
    }

    if (cloud.licenseKey.trim().isEmpty) return false;
    final verified = LicenseService.verifyLicenseKey(
      deviceId: _deviceId,
      licenseKey: cloud.licenseKey,
    );
    if (!verified.isFullAccess) return false;

    final nextKey = verified.normalizedKey ?? cloud.licenseKey.trim();
    if (_settings.licenseKey.trim() == nextKey && isFullAccess) {
      return true;
    }

    _settings = _settings.copyWith(licenseKey: nextKey);
    _recomputeLicense();
    await _settingsService.saveSettings(_settings);
    _configureAutoRefreshTimer();
    _configureCrossSyncPollTimer();
    AppLogService.instance.info(
      'LicenseCloud',
      'Synced active license from Firebase',
      details: 'DeviceID: $_deviceId | Plan: ${cloud.planLabel} | Days left: ${_licenseResult.daysRemaining}',
    );
    notifyListeners();
    _notifyLicenseExpiryIfSoon();
    return true;
  }

  Future<void> revokeLocalLicense() async {
    _settings = _settings.copyWith(
      licenseKey: '',
      phones: _settings.phones.isNotEmpty ? [_settings.phones.first] : const [],
      autoRefreshSeconds: 0,
      appLockEnabled: false,
      crossDeviceSyncEnabled: false,
      darkMode: false,
      amoledMode: false,
      themeColorHex: '#1B7F4B',
      buttonRadius: 10,
    );
    _isLocked = false;
    _recomputeLicense();
    await _settingsService.saveSettings(_settings);
    _configureAutoRefreshTimer();
    _configureCrossSyncPollTimer();
    AppLogService.instance.warn(
      'LicenseCloud',
      'License plan removed/revoked by admin — reverted to Free Tier',
      details: 'DeviceID: $_deviceId',
    );
    notifyListeners();
  }

  void _recomputeLicense() {
    _licenseResult = LicenseService.verifyLicenseKey(
      deviceId: _deviceId,
      licenseKey: _settings.licenseKey,
    );
    ReceiptRenderer.activeIsFullAccess = _licenseResult.isFullAccess;
  }

  void _configureAutoRefreshTimer() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
    if (!isFullAccess) return;
    final seconds = _settings.autoRefreshSeconds;
    if (seconds > 0) {
      _autoRefreshTimer = Timer.periodic(
        Duration(seconds: seconds),
        (_) => refreshAll(),
      );
    }
  }

  void _configureCrossSyncPollTimer() {
    _crossSyncPollTimer?.cancel();
    _crossSyncPollTimer = null;
    if (!isFullAccess || !_settings.crossDeviceSyncEnabled || !isPhoneSignedIn) {
      return;
    }
    _crossSyncPollTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_pollCrossDeviceSilently()),
    );
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _crossSyncPollTimer?.cancel();
    super.dispose();
  }

  Future<void> refreshAll() async {
    await _db.reconcileAllCustomerBills();
    _fruits = await _db.getFruitCatalog();
    _vendors = await _db.getVendors();
    _allBatches = await _db.getBatches();
    _customers = await _db.getCustomers();
    _recentSales = await _db.getSales(limit: 50, excludeReturned: true);
    _allRecentSales = await _db.getSales(limit: 50, excludeReturned: false);
    _purchasedBatches = await _db.getPurchasedBatches();
    _recentReturns = await _db.getSaleReturns(limit: 50);
    _recentLaborPayments = await _db.getLaborPayments(limit: 50);
    _vendorSummaries = await _db.getVendorUnsettledSummaries();
    _todaySummary = await _db.getDailySummary(DateTime.now());
    _totalCustomerOutstanding = await _db.getTotalCustomerOutstanding();
    notifyListeners();
  }

  Future<void> reloadSettingsAndData() async {
    _settings = await _settingsService.loadSettings();
    _recomputeLicense();
    _configureAutoRefreshTimer();
    await refreshAll();
  }

  // -------------------- PHONE SIGN-IN & LICENSING --------------------

  Future<LicenseVerificationResult> completePhoneSignIn({
    required String phone,
    String licenseKey = '',
  }) async {
    final trimmedPhone = phone.trim();
    String effectiveKey = licenseKey.trim();
    String cloudStatusOverride = '';
    int cloudPlanDays = 0;
    String cloudPlanLabel = '';
    bool markTrialUsed = false;

    final prefs = await SharedPreferences.getInstance();
    final localTrialUsed = prefs.getBool('free_trial_used') ?? false;

    // If user left License Key empty (new user or reinstall), check Firebase DB first:
    // 1. Existing valid key -> auto-activate.
    // 2. Revoked / trial already used -> Free Tier.
    // 3. Brand-new user -> automatically grant 7-Day Free Trial once!
    if (effectiveKey.isEmpty) {
      final lookup = await FirebaseLicenseService.lookupLicenseForDevice(
        deviceId: _deviceId,
      );
      final cloud = lookup.record;

      if (cloud != null && cloud.isRevoked) {
        await prefs.setBool('free_trial_used', true);
      } else if (cloud != null && cloud.licenseKey.trim().isNotEmpty) {
        final cloudCheck = LicenseService.verifyLicenseKey(
          deviceId: _deviceId,
          licenseKey: cloud.licenseKey,
        );
        if (cloudCheck.isFullAccess) {
          effectiveKey = cloudCheck.normalizedKey ?? cloud.licenseKey.trim();
          cloudStatusOverride = cloud.status;
          cloudPlanDays = cloud.planDays;
          cloudPlanLabel = cloud.planLabel;
          markTrialUsed = cloud.trialUsed;
          if (cloud.trialUsed) await prefs.setBool('free_trial_used', true);
          AppLogService.instance.info(
            'LicenseCloud',
            'Found valid license in Firebase during Phone Sign-In',
            details: 'DeviceID: $_deviceId | Phone: $trimmedPhone',
          );
        } else {
          // Existing cloud key expired -> trial already used
          await prefs.setBool('free_trial_used', true);
          markTrialUsed = true;
        }
      } else {
        // No active key in Firebase -> eligible for automatic 7-Day Free Trial ONLY if brand new!
        final cloudTrialUsed = cloud?.trialUsed ?? false;
        final eligibleForAutoTrial = !localTrialUsed &&
            !cloudTrialUsed &&
            (lookup.notFound ||
                (cloud != null && !cloud.isRevoked) ||
                (!lookup.reachable && _settings.licenseKey.isEmpty));
        if (eligibleForAutoTrial) {
          effectiveKey = LicenseService.generateAutoTrialKey(
            deviceId: _deviceId,
          );
          cloudStatusOverride = 'trial';
          cloudPlanDays = LicenseService.freeTrialDays;
          cloudPlanLabel = '7-Day Free Trial';
          markTrialUsed = true;
          await prefs.setBool('free_trial_used', true);
          AppLogService.instance.info(
            'License',
            'Automatically activated 7-Day Free Trial for new user',
            details: 'DeviceID: $_deviceId | Phone: $trimmedPhone',
          );
        }
      }
    }

    if (effectiveKey.isNotEmpty) {
      final result = LicenseService.verifyLicenseKey(
        deviceId: _deviceId,
        licenseKey: effectiveKey,
      );
      if (!result.isFullAccess) {
        AppLogService.instance.warn(
          'License',
          'Sign-in license rejected (${result.status.name})',
          details: 'Phone: $trimmedPhone | DeviceID: $_deviceId',
        );
        return result;
      }
      final normalizedKey = result.normalizedKey ?? effectiveKey.trim();
      final updatedPhones = _mergeSignInPhone(_settings.phones, trimmedPhone);
      _settings = _settings.copyWith(
        signedInPhone: trimmedPhone,
        phoneSignInCompleted: true,
        licenseKey: normalizedKey,
        phones: updatedPhones,
      );
      _recomputeLicense();
      await _settingsService.saveSettings(_settings);
      _configureAutoRefreshTimer();

      final expStr = result.expiryDate != null
          ? '${result.expiryDate!.year.toString().padLeft(4, '0')}-${result.expiryDate!.month.toString().padLeft(2, '0')}-${result.expiryDate!.day.toString().padLeft(2, '0')}'
          : '';
      unawaited(FirebaseLicenseService.upsertLicenseRecord(
        deviceId: _deviceId,
        phone: trimmedPhone,
        licenseKey: normalizedKey,
        expiryDate: expStr,
        statusOverride: cloudStatusOverride,
        planDays: cloudPlanDays,
        planLabel: cloudPlanLabel,
        trialUsed: markTrialUsed || localTrialUsed,
      ));

      AppLogService.instance.info(
        'License',
        'Full Access activated',
        details:
            'Phone: $trimmedPhone | Days left: ${_licenseResult.daysRemaining}',
      );
      notifyListeners();
      return _licenseResult;
    }

    // No license key & trial already used/revoked -> Free Tier
    final updatedPhones = _mergeSignInPhone(_settings.phones, trimmedPhone);
    _settings = _settings.copyWith(
      signedInPhone: trimmedPhone,
      phoneSignInCompleted: true,
      licenseKey: '',
      phones: updatedPhones.isNotEmpty ? [updatedPhones.first] : const [],
      autoRefreshSeconds: 0,
      appLockEnabled: false,
    );
    _isLocked = false;
    _recomputeLicense();
    await _settingsService.saveSettings(_settings);
    _configureAutoRefreshTimer();
    unawaited(FirebaseLicenseService.upsertLicenseRecord(
      deviceId: _deviceId,
      phone: trimmedPhone,
      licenseKey: '',
      trialUsed: true,
    ));
    AppLogService.instance.info(
      'License',
      'Signed in with Free Tier mode',
      details: 'Phone: $trimmedPhone',
    );
    notifyListeners();
    return _licenseResult;
  }

  Future<LicenseVerificationResult> activateLicenseKey(String licenseKey) async {
    final result = LicenseService.verifyLicenseKey(
      deviceId: _deviceId,
      licenseKey: licenseKey,
    );
    if (!result.isFullAccess) {
      return result;
    }
    final normalizedKey = result.normalizedKey ?? licenseKey.trim();
    _settings = _settings.copyWith(
      licenseKey: normalizedKey,
    );
    _recomputeLicense();
    await _settingsService.saveSettings(_settings);
    _configureAutoRefreshTimer();
    final expStr = result.expiryDate != null
        ? '${result.expiryDate!.year.toString().padLeft(4, '0')}-${result.expiryDate!.month.toString().padLeft(2, '0')}-${result.expiryDate!.day.toString().padLeft(2, '0')}'
        : '';
    unawaited(FirebaseLicenseService.upsertLicenseRecord(
      deviceId: _deviceId,
      phone: _settings.signedInPhone,
      licenseKey: normalizedKey,
      expiryDate: expStr,
    ));
    notifyListeners();
    return _licenseResult;
  }

  Future<bool> openLicenseRequestSms() {
    final body =
        'Fruit Wholesale POS License Request\nDevice ID: $_deviceId${_settings.signedInPhone.isNotEmpty ? '\nPhone: ${_settings.signedInPhone}' : ''}';
    return _deviceIdService.openSms(
      phone: LicenseService.licenseSmsNumber,
      body: body,
    );
  }

  List<String> _mergeSignInPhone(List<String> current, String phone) {
    if (phone.isEmpty) return current;
    if (current.isEmpty ||
        (current.length == 1 && current.first == '077 123 4567')) {
      return [phone];
    }
    return current;
  }

  // -------------------- CLOUD SYNC & BACKUP (FULL ACCESS ONLY) --------------------

  Future<String?> connectGoogleCloudAccount() async {
    if (!isFullAccess) {
      throw StateError('Cloud sync requires Full Access.');
    }
    final account = await _googleDriveService.signIn();
    if (account == null) return null;
    if (await FirebaseSyncService.ensureInitialized()) {
      await FirebaseSyncService.ensureAuthenticatedUser(interactive: true);
    }
    notifyListeners();
    return account.email;
  }

  Future<void> disconnectGoogleCloudAccount() async {
    await _googleDriveService.signOut();
    notifyListeners();
  }

  Future<FirebaseRuntimeConfig?> importFirebaseGoogleServicesJson() async {
    if (!isFullAccess) {
      throw StateError('Firebase cloud sync requires Full Access.');
    }
    final config =
        await FirebaseSyncService.pickAndConfigureGoogleServicesJson();
    notifyListeners();
    return config;
  }

  Future<DateTime> syncToFirebaseNow() async {
    if (!isFullAccess) {
      throw StateError('Firebase cloud sync requires Full Access.');
    }
    _isSyncingCloud = true;
    notifyListeners();
    try {
      final syncedAt = await _firebaseSyncService.syncToFirebase(
        phone: _settings.signedInPhone,
        deviceId: _deviceId,
      );
      _settings = _settings.copyWith(
        lastFirebaseSyncAt: syncedAt.toIso8601String(),
      );
      await _settingsService.saveSettings(_settings);
      return syncedAt;
    } finally {
      _isSyncingCloud = false;
      notifyListeners();
    }
  }

  Future<DateTime?> restoreFromFirebaseNow() async {
    if (!isFullAccess) {
      throw StateError('Firebase cloud restore requires Full Access.');
    }
    _isSyncingCloud = true;
    notifyListeners();
    try {
      final restoredAt = await _firebaseSyncService.restoreFromFirebase(
        phone: _settings.signedInPhone,
        deviceId: _deviceId,
      );
      await reloadSettingsAndData();
      return restoredAt;
    } finally {
      _isSyncingCloud = false;
      notifyListeners();
    }
  }

  Future<DriveBackupFile> backupToGoogleDriveNow() async {
    if (!isFullAccess) {
      throw StateError('Google Drive cloud backup requires Full Access.');
    }
    _isSyncingCloud = true;
    notifyListeners();
    try {
      final file = await _googleDriveService.uploadBackup();
      _settings = _settings.copyWith(
        lastGoogleDriveBackupAt:
            (file.modifiedTime ?? DateTime.now()).toIso8601String(),
      );
      await _settingsService.saveSettings(_settings);
      return file;
    } finally {
      _isSyncingCloud = false;
      notifyListeners();
    }
  }

  Future<List<DriveBackupFile>> listGoogleDriveBackups() async {
    if (!isFullAccess) {
      throw StateError('Google Drive cloud restore requires Full Access.');
    }
    return _googleDriveService.listBackups();
  }

  Future<void> restoreFromGoogleDrive(String fileId) async {
    if (!isFullAccess) {
      throw StateError('Google Drive cloud restore requires Full Access.');
    }
    _isSyncingCloud = true;
    notifyListeners();
    try {
      await _googleDriveService.restoreBackup(fileId);
      await reloadSettingsAndData();
    } finally {
      _isSyncingCloud = false;
      notifyListeners();
    }
  }

  void _triggerBackgroundFirebaseSync({bool includeCrossDevice = true}) {
    if (!isFullAccess) return;
    if (_settings.firebaseAutoSyncEnabled) {
      unawaited(
        _firebaseSyncService
            .syncToFirebase(
              phone: _settings.signedInPhone,
              deviceId: _deviceId,
              interactiveAuth: false,
            )
            .then((syncedAt) async {
              _settings = _settings.copyWith(
                lastFirebaseSyncAt: syncedAt.toIso8601String(),
              );
              await _settingsService.saveSettings(_settings);
              notifyListeners();
            })
            .catchError((Object e, StackTrace st) {
              AppLogService.instance.warn(
                'Firebase',
                'Background auto-sync skipped/failed',
                details: '$e',
              );
            }),
      );
    }
    if (includeCrossDevice &&
        _settings.crossDeviceSyncEnabled &&
        isPhoneSignedIn) {
      _triggerBackgroundCrossDevicePush();
    }
  }

  // -------------------- CROSS-DEVICE SYNC (SAME PHONE NUMBER) --------------------

  void _triggerBackgroundCrossDevicePush() {
    if (!isFullAccess ||
        !_settings.crossDeviceSyncEnabled ||
        !isPhoneSignedIn ||
        _isCrossSyncBusy) {
      return;
    }
    _isCrossSyncBusy = true;
    unawaited(
      _crossDeviceSyncService
          .pushSnapshot(
            phone: _settings.signedInPhone,
            deviceId: _deviceId,
            claimMainDevice: _settings.isMainDevice,
          )
          .then((outcome) async {
            _crossDeviceRoomInfo = outcome.roomInfo;
            _settings = _settings.copyWith(
              isMainDevice: outcome.isMainDevice,
              lastCrossDeviceSyncAt: outcome.syncedAt,
            );
            await _settingsService.saveSettings(_settings);
            notifyListeners();
          })
          .catchError((Object e, StackTrace st) {
            AppLogService.instance.warn(
              'CrossSync',
              'Background cross-device push failed',
              details: '$e',
            );
          })
          .whenComplete(() => _isCrossSyncBusy = false),
    );
  }

  Future<void> _pollCrossDeviceSilently() async {
    if (!isFullAccess ||
        !_settings.crossDeviceSyncEnabled ||
        !isPhoneSignedIn ||
        _isCrossSyncBusy) {
      return;
    }
    _isCrossSyncBusy = true;
    try {
      final outcome = await _crossDeviceSyncService.smartSync(
        phone: _settings.signedInPhone,
        deviceId: _deviceId,
        currentIsMain: _settings.isMainDevice,
        lastSyncedAt: _settings.lastCrossDeviceSyncAt,
        pullOnlyIfNewer: true,
      );
      _crossDeviceRoomInfo = outcome.roomInfo;
      if (outcome.action == 'pulled') {
        await reloadSettingsAndData();
        _settings = _settings.copyWith(
          isMainDevice: outcome.isMainDevice,
          lastCrossDeviceSyncAt: outcome.syncedAt,
        );
        await _settingsService.saveSettings(_settings);
        notifyListeners();
      } else if (outcome.isMainDevice != _settings.isMainDevice) {
        _settings = _settings.copyWith(isMainDevice: outcome.isMainDevice);
        await _settingsService.saveSettings(_settings);
        notifyListeners();
      }
    } catch (e) {
      AppLogService.instance.warn(
        'CrossSync',
        'Background cross-device poll skipped',
        details: '$e',
      );
    } finally {
      _isCrossSyncBusy = false;
    }
  }

  Future<CrossDeviceSyncOutcome> setCrossDeviceSyncEnabled(bool enabled) async {
    if (!isFullAccess) {
      throw StateError('Cross-Device Sync requires Full Access.');
    }
    if (!enabled) {
      _settings = _settings.copyWith(crossDeviceSyncEnabled: false);
      await _settingsService.saveSettings(_settings);
      _configureCrossSyncPollTimer();
      notifyListeners();
      return CrossDeviceSyncOutcome(
        action: 'up_to_date',
        isMainDevice: _settings.isMainDevice,
        syncedAt: _settings.lastCrossDeviceSyncAt,
        roomInfo: _crossDeviceRoomInfo,
      );
    }

    _isSyncingCloud = true;
    _isCrossSyncBusy = true;
    notifyListeners();
    try {
      final outcome = await _crossDeviceSyncService.enableAndSync(
        phone: _settings.signedInPhone,
        deviceId: _deviceId,
      );
      _crossDeviceRoomInfo = outcome.roomInfo;
      if (outcome.action == 'pulled') {
        await reloadSettingsAndData();
      }
      _settings = _settings.copyWith(
        crossDeviceSyncEnabled: true,
        isMainDevice: outcome.isMainDevice,
        lastCrossDeviceSyncAt: outcome.syncedAt,
      );
      await _settingsService.saveSettings(_settings);
      _configureCrossSyncPollTimer();
      return outcome;
    } finally {
      _isSyncingCloud = false;
      _isCrossSyncBusy = false;
      notifyListeners();
    }
  }

  Future<CrossDeviceSyncOutcome> setAsMainDevice() async {
    if (!isFullAccess) {
      throw StateError('Cross-Device Sync requires Full Access.');
    }
    _isSyncingCloud = true;
    _isCrossSyncBusy = true;
    notifyListeners();
    try {
      final outcome = await _crossDeviceSyncService.pushSnapshot(
        phone: _settings.signedInPhone,
        deviceId: _deviceId,
        claimMainDevice: true,
      );
      _crossDeviceRoomInfo = outcome.roomInfo;
      _settings = _settings.copyWith(
        crossDeviceSyncEnabled: true,
        isMainDevice: true,
        lastCrossDeviceSyncAt: outcome.syncedAt,
      );
      await _settingsService.saveSettings(_settings);
      _configureCrossSyncPollTimer();
      return outcome;
    } finally {
      _isSyncingCloud = false;
      _isCrossSyncBusy = false;
      notifyListeners();
    }
  }

  Future<CrossDeviceSyncOutcome> syncCrossDeviceNow() async {
    if (!isFullAccess) {
      throw StateError('Cross-Device Sync requires Full Access.');
    }
    _isSyncingCloud = true;
    _isCrossSyncBusy = true;
    notifyListeners();
    try {
      final outcome = await _crossDeviceSyncService.smartSync(
        phone: _settings.signedInPhone,
        deviceId: _deviceId,
        currentIsMain: _settings.isMainDevice,
        lastSyncedAt: _settings.lastCrossDeviceSyncAt,
      );
      _crossDeviceRoomInfo = outcome.roomInfo;
      if (outcome.action == 'pulled') {
        await reloadSettingsAndData();
      }
      _settings = _settings.copyWith(
        isMainDevice: outcome.isMainDevice,
        lastCrossDeviceSyncAt: outcome.syncedAt,
      );
      await _settingsService.saveSettings(_settings);
      return outcome;
    } finally {
      _isSyncingCloud = false;
      _isCrossSyncBusy = false;
      notifyListeners();
    }
  }

  Future<void> refreshCrossDeviceStatus() async {
    if (!isFullAccess || !isPhoneSignedIn) return;
    try {
      final info = await _crossDeviceSyncService.fetchRoomInfo(
        phone: _settings.signedInPhone,
      );
      _crossDeviceRoomInfo = info;
      if (info != null && info.mainDeviceId.isNotEmpty) {
        final normId = LicenseService.normalizeDeviceId(_deviceId);
        final isMain = info.mainDeviceId == normId;
        if (isMain != _settings.isMainDevice) {
          _settings = _settings.copyWith(isMainDevice: isMain);
          await _settingsService.saveSettings(_settings);
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  // -------------------- APP LOCK --------------------

  int _failedPinAttempts = 0;
  DateTime? _pinLockoutUntil;

  int get pinLockoutRemainingSeconds {
    if (_pinLockoutUntil == null) return 0;
    final diff = _pinLockoutUntil!.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff + 1 : 0;
  }

  int get failedPinAttempts => _failedPinAttempts;

  bool verifyPin(String entered) {
    if (pinLockoutRemainingSeconds > 0) {
      return false;
    }
    if (ShopSettings.verifyStoredPin(entered, _settings.appLockPin)) {
      _isLocked = false;
      _failedPinAttempts = 0;
      _pinLockoutUntil = null;
      // Auto-migrate legacy plaintext 4-digit PIN to salted SHA-256 hash
      if (!_settings.appLockPin.startsWith(ShopSettings.pinHashPrefix)) {
        _settings = _settings.copyWith(
          appLockPin: ShopSettings.hashPin(entered),
        );
        unawaited(_settingsService.saveSettings(_settings));
      }
      notifyListeners();
      return true;
    }
    _failedPinAttempts++;
    if (_failedPinAttempts >= 5) {
      _pinLockoutUntil = DateTime.now().add(const Duration(seconds: 30));
      _failedPinAttempts = 0;
    }
    notifyListeners();
    return false;
  }

  void lockApp() {
    if (isFullAccess &&
        _settings.appLockEnabled &&
        ShopSettings.isPinConfigured(_settings.appLockPin)) {
      _isLocked = true;
      notifyListeners();
    }
  }

  // -------------------- SETTINGS --------------------

  Future<void> acceptUserAgreement() async {
    _settings = _settings.copyWith(userAgreementAccepted: true);
    await _settingsService.saveSettings(_settings);
    notifyListeners();
  }

  /// Clears all shop sales/stock/payment history after POS License admin approval (Full Access only).
  Future<void> clearShopSalesHistory(ClearHistoryRequestRecord approvedReq) async {
    if (!isFullAccess) {
      throw StateError('Clear Shop Sale History requires Full Access.');
    }
    if (!approvedReq.isApproved) {
      throw StateError('Admin approval from POS License app is required first.');
    }
    await _db.clearShopSalesHistory();
    await FirebaseLicenseService.markClearHistoryCompleted(
      deviceId: _deviceId,
      current: approvedReq,
    );
    await refreshAll();
    AppLogService.instance.warn(
      'ClearHistory',
      'Shop sales history cleared (Admin Approved)',
      details: 'DeviceID: $_deviceId',
    );
    _triggerBackgroundFirebaseSync(includeCrossDevice: true);
  }

  Future<void> updateSettings(ShopSettings updated) async {
    final prev = _settings;
    ShopSettings effective = updated;
    if (!isFullAccess) {
      final singlePhone = effective.phones
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .take(1)
          .toList();
      effective = effective.copyWith(
        phones: singlePhone,
        autoRefreshSeconds: 0,
        appLockEnabled: false,
        firebaseAutoSyncEnabled: false,
        crossDeviceSyncEnabled: false,
        darkMode: false,
        amoledMode: false,
        themeColorHex: '#1B7F4B',
        buttonRadius: 10,
      );
    }
    final sharedProfileChanged = prev.shopNameSi != effective.shopNameSi ||
        prev.shopNameEn != effective.shopNameEn ||
        prev.address != effective.address ||
        prev.phones.join('|') != effective.phones.join('|') ||
        prev.commissionPercent != effective.commissionPercent ||
        prev.receiptFooterSi != effective.receiptFooterSi ||
        prev.receiptFooterEn != effective.receiptFooterEn ||
        prev.showBrandingFooter != effective.showBrandingFooter ||
        prev.bankName != effective.bankName ||
        prev.bankAccountName != effective.bankAccountName ||
        prev.bankAccountNumber != effective.bankAccountNumber ||
        prev.bankBranch != effective.bankBranch ||
        prev.showBankDetailsOnBill != effective.showBankDetailsOnBill;

    _settings = effective;
    _recomputeLicense();
    if (!isFullAccess || !effective.appLockEnabled) {
      _isLocked = false;
    }
    await _settingsService.saveSettings(effective);
    _configureAutoRefreshTimer();
    _configureCrossSyncPollTimer();
    notifyListeners();
    _triggerBackgroundFirebaseSync(includeCrossDevice: sharedProfileChanged);
  }

  Future<void> toggleLanguage() async {
    final nextLang = _settings.language == AppLanguage.si
        ? AppLanguage.en
        : AppLanguage.si;
    await updateSettings(_settings.copyWith(language: nextLang));
  }

  /// Cycles Day -> Dark -> AMOLED -> Day (Full Access Only).
  Future<void> toggleDarkMode() async {
    if (!isFullAccess) return;
    if (!_settings.darkMode) {
      await updateSettings(_settings.copyWith(darkMode: true, amoledMode: false));
    } else if (!_settings.amoledMode) {
      await updateSettings(_settings.copyWith(darkMode: true, amoledMode: true));
    } else {
      await updateSettings(_settings.copyWith(darkMode: false, amoledMode: false));
    }
  }

  Future<String> saveBrandingImage({
    required String sourcePath,
    required String targetName,
  }) {
    return _settingsService.persistBrandingImage(
      sourcePath: sourcePath,
      targetFileName: targetName,
    );
  }

  // -------------------- FRUIT CATALOG --------------------

  Future<void> addFruit({
    required String nameSi,
    required String nameEn,
  }) async {
    await _db.insertFruit(nameSi: nameSi, nameEn: nameEn);
    await refreshAll();
    _triggerBackgroundCrossDevicePush();
  }

  Future<void> updateFruit(FruitCatalogItem item) async {
    await _db.updateFruit(item);
    await refreshAll();
    _triggerBackgroundCrossDevicePush();
  }

  Future<void> deleteFruit(int id) async {
    await _db.deleteFruit(id);
    await refreshAll();
    _triggerBackgroundCrossDevicePush();
  }

  // -------------------- VENDOR & BATCH ACTIONS --------------------

  Future<void> addVendor({
    required String name,
    required String phone,
    required String area,
  }) async {
    await _db.insertVendor(Vendor(
      name: name.trim(),
      phone: phone.trim(),
      area: area.trim(),
      createdAt: DateTime.now(),
    ));
    await refreshAll();
    _triggerBackgroundFirebaseSync();
  }

  Future<void> updateVendor(Vendor vendor) async {
    await _db.updateVendor(vendor);
    await refreshAll();
    _triggerBackgroundFirebaseSync();
  }

  Future<String> getNextBatchCode({
    StockSource source = StockSource.vendor,
    String? vendorName,
  }) =>
      _db.generateNextBatchCode(source: source, vendorName: vendorName);

  Future<void> addBatch({
    required String batchCode,
    required int vendorId,
    required String fruitName,
    String quality = '',
    required StockUnit stockUnit,
    StockSource stockSource = StockSource.vendor,
    double purchaseUnitCost = 0.0,
    double purchaseTotalCost = 0.0,
    String supplierName = '',
    required double quantity,
    String notes = '',
  }) async {
    final isBoxes = stockUnit == StockUnit.boxes;
    final computedTotal = purchaseTotalCost > 0
        ? purchaseTotalCost
        : double.parse((purchaseUnitCost * quantity).toStringAsFixed(2));
    await _db.insertBatch(FruitBatch(
      batchCode: batchCode.trim(),
      vendorId: vendorId,
      fruitName: fruitName.trim(),
      quality: quality.trim(),
      stockUnit: stockUnit,
      stockSource: stockSource,
      purchaseUnitCost:
          stockSource == StockSource.purchased ? purchaseUnitCost : 0.0,
      purchaseTotalCost:
          stockSource == StockSource.purchased ? computedTotal : 0.0,
      supplierName:
          stockSource == StockSource.purchased ? supplierName.trim() : '',
      initialWeightKg: isBoxes ? 0.0 : quantity,
      remainingWeightKg: isBoxes ? 0.0 : quantity,
      initialCrates: isBoxes ? quantity.round() : 0,
      remainingCrates: isBoxes ? quantity.round() : 0,
      notes: notes.trim(),
      receivedAt: DateTime.now(),
    ));
    await refreshAll();
    _triggerBackgroundFirebaseSync();
  }

  Future<void> updateBatch(FruitBatch batch) async {
    await _db.updateBatch(batch);
    await refreshAll();
    _triggerBackgroundFirebaseSync();
  }

  Future<void> closeBatch(int batchId) async {
    await _db.closeBatch(batchId);
    await refreshAll();
    _triggerBackgroundFirebaseSync();
  }

  Future<void> markBatchAsDamage({
    required int batchId,
    String damageNotes = '',
  }) async {
    await _db.markBatchAsDamage(batchId: batchId, damageNotes: damageNotes);
    await refreshAll();
    _triggerBackgroundFirebaseSync();
  }

  Future<void> clearOrRemoveBatch(int batchId) async {
    await _db.clearOrRemoveBatch(batchId);
    await refreshAll();
    _triggerBackgroundFirebaseSync();
  }

  Future<List<FruitBatch>> getUnsettledDamagedBatchesForVendor(int vendorId) =>
      _db.getUnsettledDamagedBatchesForVendor(vendorId);

  Future<List<SaleItem>> getUnsettledSaleItemsForVendor(int vendorId) =>
      _db.getUnsettledSaleItemsForVendor(vendorId);

  bool vendorHasAnyStock(int vendorId) =>
      _allBatches.any((b) => b.vendorId == vendorId);

  List<Vendor> get vendorsWithStocks {
    final vendorIdsWithStock = _allBatches.map((b) => b.vendorId).toSet();
    return _vendors
        .where((v) => v.id != null && vendorIdsWithStock.contains(v.id))
        .toList();
  }

  Future<List<LaborPayment>> getUnsettledVendorLaborCharges(int vendorId) =>
      _db.getUnsettledVendorLaborCharges(vendorId);

  Future<VendorSettlement> settleVendor({
    required Vendor vendor,
    FruitBatch? batch,
    required double laborCharge,
    required double transportCharge,
    String paymentMethod = 'cash',
    String notes = '',
    List<SaleItem>? editedItems,
    Set<int>? onlyItemIds,
  }) async {
    if (!isFullAccess) {
      throw StateError('Vendor Settlement requires Full Access.');
    }
    final settlement = await _db.settleVendor(
      vendor: vendor,
      batch: batch,
      laborCharge: laborCharge,
      transportCharge: transportCharge,
      paymentMethod: paymentMethod,
      notes: notes,
      editedItems: editedItems,
      onlyItemIds: onlyItemIds,
    );
    await refreshAll();
    _triggerBackgroundFirebaseSync();
    return settlement;
  }

  // -------------------- CUSTOMER & CREDIT ACTIONS --------------------

  Future<Customer> addCustomer({
    required String name,
    required String phone,
    required String shopName,
    required double creditLimit,
  }) async {
    final created = Customer(
      name: name.trim(),
      phone: phone.trim(),
      shopName: shopName.trim(),
      creditLimit: creditLimit,
      createdAt: DateTime.now(),
    );
    final id = await _db.insertCustomer(created);
    await refreshAll();
    _triggerBackgroundFirebaseSync();
    return _customers.firstWhere(
      (c) => c.id == id,
      orElse: () => created.copyWith(id: id),
    );
  }

  Future<void> updateCustomer(Customer customer) async {
    await _db.updateCustomer(customer);
    await refreshAll();
    _triggerBackgroundFirebaseSync();
  }

  Future<void> deleteCustomer(int customerId) async {
    if (!isFullAccess) {
      throw StateError('Removing customers requires Full Access.');
    }
    await _db.deleteCustomer(customerId);
    await refreshAll();
    _triggerBackgroundFirebaseSync();
  }

  Future<OldCreditEntry> recordOldCreditEntry({
    required Customer customer,
    required double amount,
    String notes = '',
    DateTime? recordedAt,
  }) async {
    if (!isFullAccess) {
      throw StateError('Old Credit History requires Full Access.');
    }
    final entry = await _db.recordOldCreditEntry(
      customer: customer,
      amount: amount,
      notes: notes,
      recordedAt: recordedAt,
    );
    await refreshAll();
    _triggerBackgroundFirebaseSync();
    return entry;
  }

  Future<List<OldCreditEntry>> getOldCreditEntries({int? customerId}) =>
      _db.getOldCreditEntries(customerId: customerId);

  Future<CreditPayment> recordCreditPayment({
    required Customer customer,
    required double amount,
    String notes = '',
  }) async {
    final payment = await _db.recordCreditPayment(
      customer: customer,
      amount: amount,
      notes: notes,
    );
    await refreshAll();
    _triggerBackgroundFirebaseSync();
    return payment;
  }

  Future<LaborPayment> recordLaborPayment({
    required String workerName,
    required double amount,
    String paymentMethod = 'cash',
    String category = 'other',
    int? vendorId,
    String vendorName = '',
    String notes = '',
  }) async {
    if (!isFullAccess) {
      throw StateError('Quick Payments require Full Access.');
    }
    final payment = await _db.insertLaborPayment(
      workerName: workerName,
      amount: amount,
      paymentMethod: paymentMethod,
      category: category,
      vendorId: vendorId,
      vendorName: vendorName,
      notes: notes,
    );
    await refreshAll();
    _triggerBackgroundFirebaseSync();
    return payment;
  }

  Future<NonStockBillRecord> saveNonStockBill(NonStockBillRecord record) async {
    final saved = await _db.insertNonStockBill(record);
    _triggerBackgroundFirebaseSync();
    return saved;
  }

  Future<List<NonStockBillRecord>> getNonStockBills({DateTime? date}) =>
      _db.getNonStockBills(date: date);

  Future<void> deleteNonStockBill(int id) async {
    await _db.deleteNonStockBill(id);
    _triggerBackgroundFirebaseSync();
  }

  // -------------------- POS SALE & RETURN ACTIONS --------------------

  Future<Sale> completeSale({
    Customer? customer,
    required String walkInName,
    required PaymentMode paymentMode,
    required List<SaleItem> items,
    required double paidAmount,
    bool isCheque = false,
    String chequeNo = '',
    bool includePreviousBalance = false,
    double laborCharge = 0.0,
    double transportCharge = 0.0,
    double discount = 0.0,
    String notes = '',
  }) async {
    final effectiveLabor = isFullAccess ? laborCharge : 0.0;
    final effectiveTransport = isFullAccess ? transportCharge : 0.0;
    final invoiceNo = await _db.generateNextInvoiceNo();
    final itemsTotal = items.fold<double>(0.0, (sum, i) => sum + i.lineTotal);
    final grossTotal = itemsTotal + effectiveLabor + effectiveTransport;
    final effectiveDiscount = discount.clamp(0.0, grossTotal);
    final total = double.parse(
      (grossTotal - effectiveDiscount).clamp(0.0, double.infinity).toStringAsFixed(2),
    );
    final commissionTotal =
        items.fold<double>(0.0, (sum, i) => sum + i.commissionAmount);

    final effectiveMode =
        (paymentMode == PaymentMode.bank && !isFullAccess)
            ? PaymentMode.cash
            : paymentMode;
    final double actualPaid;
    final double balance;
    switch (effectiveMode) {
      case PaymentMode.cash:
      case PaymentMode.bank:
        actualPaid = total;
        balance = 0.0;
        break;
      case PaymentMode.credit:
        actualPaid = 0.0;
        balance = total;
        break;
      case PaymentMode.partial:
        actualPaid = paidAmount.clamp(0.0, total);
        balance = (total - actualPaid).clamp(0.0, total);
        break;
    }

    final effectiveCheque =
        isFullAccess && effectiveMode == PaymentMode.credit && isCheque;
    final effectiveIncludePrev =
        customer != null && includePreviousBalance && customer.outstandingBalance > 0.001;
    final prevBalSnapshot =
        effectiveIncludePrev ? customer.outstandingBalance : 0.0;

    final sale = Sale(
      invoiceNo: invoiceNo,
      customerId: customer?.id,
      customerName: customer?.displayLabel ?? walkInName,
      paymentMode: effectiveMode,
      isCheque: effectiveCheque,
      chequeNo: effectiveCheque ? chequeNo.trim() : '',
      includePreviousBalance: effectiveIncludePrev,
      previousCustomerBalance: prevBalSnapshot,
      laborCharge: effectiveLabor,
      transportCharge: effectiveTransport,
      discount: effectiveDiscount,
      totalAmount: total,
      paidAmount: actualPaid,
      balanceAmount: balance,
      commissionTotal: commissionTotal,
      notes: notes,
      createdAt: DateTime.now(),
      items: items,
    );

    final saved = await _db.createSale(sale);
    await refreshAll();
    final isSi = _settings.language == AppLanguage.si;
    unawaited(
      _deviceIdService.showNotification(
        title: isSi
            ? 'බිල්පත නිකුත් විය: ${saved.invoiceNo}'
            : 'Bill Released: ${saved.invoiceNo}',
        body:
            '${saved.customerName} • Rs. ${saved.totalAmount.toStringAsFixed(2)} (${saved.paymentMode.dbValue.toUpperCase()})',
        id: 3000 + ((saved.id ?? 0) % 500),
        channel: 'bills',
      ),
    );
    if (isFullAccess && _settings.firebaseAutoSyncEnabled) {
      _billsSinceLastFirebaseSync++;
      final interval = _settings.firebaseSyncBillInterval.clamp(1, 1000);
      if (_billsSinceLastFirebaseSync >= interval) {
        _billsSinceLastFirebaseSync = 0;
        _triggerBackgroundFirebaseSync(includeCrossDevice: false);
      }
    }
    if (isFullAccess && _settings.crossDeviceSyncEnabled) {
      _triggerBackgroundCrossDevicePush();
    }
    return saved;
  }

  Future<SaleReturn> createSaleReturn({
    required Sale sale,
    required SaleItem item,
    required double weightKg,
    required int crates,
    required ReturnRefundMode refundMode,
    required bool restockBatch,
    String reason = '',
  }) async {
    final ret = await _db.createSaleReturn(
      sale: sale,
      item: item,
      weightKg: weightKg,
      crates: crates,
      refundMode: refundMode,
      restockBatch: restockBatch,
      commissionPercent: _settings.commissionPercent,
      reason: reason,
    );
    await refreshAll();
    _triggerBackgroundFirebaseSync();
    return ret;
  }
}
