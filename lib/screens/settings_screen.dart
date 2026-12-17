import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/shop_settings.dart';
import '../providers/app_state.dart';
import '../services/backup_service.dart';
import '../services/database_service.dart';
import '../services/firebase_license_service.dart';
import '../services/google_drive_backup_service.dart';
import '../services/receipt_renderer.dart';
import '../services/thermal_printer_service.dart';
import '../widgets/license_gate.dart';
import 'fruit_list_screen.dart';
import 'lock_screen.dart';
import 'logs_screen.dart';
import 'phone_signin_screen.dart';
import 'pre_setup_screen.dart';
import 'user_agreement_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _picker = ImagePicker();
  static final _dateFmt = DateFormat('yyyy-MM-dd');
  static final _timeFmt = DateFormat('yyyy-MM-dd HH:mm');
  String? _googleEmail;

  late TextEditingController _shopSiCtrl;
  late TextEditingController _shopEnCtrl;
  late TextEditingController _addressCtrl;
  late List<TextEditingController> _phoneCtrls;
  late TextEditingController _commCtrl;
  late TextEditingController _footerSiCtrl;
  late TextEditingController _footerEnCtrl;
  late TextEditingController _ipCtrl;
  late TextEditingController _portCtrl;
  late PaperWidth _paperWidth;
  late PrinterConnectionType _printerType;
  late String _btName;
  late String _btAddress;
  late String _usbName;
  late int _usbVendorId;
  late int _usbProductId;
  late int _logoScale;
  late bool _showShopDetailsOnBill;
  late double _footerFontSize;
  late bool _footerBold;
  late bool _footerItalic;
  late bool _footerUnderline;
  late int _printContrast;
  late int _autoRefreshSeconds;
  late String _themeColorHex;
  late int _buttonRadius;
  late int _recentBillsLimit;
  late int _firebaseSyncBillInterval;
  late TextEditingController _customHexCtrl;
  late TextEditingController _customBillIntervalCtrl;
  late TextEditingController _bankNameCtrl;
  late TextEditingController _bankAccNameCtrl;
  late TextEditingController _bankAccNoCtrl;
  late TextEditingController _bankBranchCtrl;
  late bool _showBankDetailsOnBill;
  late bool _showBrandingFooter;
  bool _customIntervalMode = false;
  bool _initialized = false;
  ClearHistoryRequestRecord? _clearRequest;
  bool _checkingClearReq = false;

  static const List<(String, String)> _themePresets = [
    ('#1B7F4B', 'POS Green'),
    ('#0D6EFD', 'Royal Blue'),
    ('#0F766E', 'Deep Teal'),
    ('#6D28D9', 'Royal Purple'),
    ('#C2410C', 'Sunset Orange'),
    ('#BE123C', 'Crimson Red'),
    ('#B45309', 'Amber Gold'),
    ('#334155', 'Graphite Slate'),
  ];

  Future<void> _refreshClearHistoryStatus({bool silent = false}) async {
    final state = context.read<AppState>();
    if (!mounted) return;
    setState(() => _checkingClearReq = true);
    final req = await FirebaseLicenseService.fetchClearHistoryRequest(
      deviceId: state.deviceId,
    );
    if (!mounted) return;
    setState(() {
      _clearRequest = req;
      _checkingClearReq = false;
    });
    if (!silent) {
      final s = state.strings;
      final msg = req == null
          ? s.t('අනුමැති ඉල්ලීමක් නොමැත.', 'No clear history request found.')
          : req.isApproved
              ? s.t('පරිපාලක විසින් අනුමත කර ඇත! දැන් ඉතිහාසය මකා දැමිය හැක.',
                  'Approved by POS License Admin! You can clear history now.')
              : req.isPending
                  ? s.t('පරිපාලකගේ අනුමැතිය තවමත් බලාපොරොත්තුවෙන් පවතී...',
                      'Still waiting for POS License Admin approval...')
                  : req.isRejected
                      ? s.t('ඉල්ලීම පරිපාලක විසින් ප්‍රතික්ෂේප කරන ලදී.',
                          'Clear request was rejected by Admin.')
                      : s.t('පෙර මැකීම සම්පූර්ණයි.',
                          'Previous clear request already completed.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _requestClearShopHistory() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.delete_forever_outlined, color: Colors.red.shade700),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.t('අලෙවි ඉතිහාසය මැකීමේ අනුමැතිය ඉල්ලන්න',
                    'Request Clear Shop History'),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.t(
                'මෙය ක්‍රියාත්මක කිරීමට POS License ඇප් එකෙන් පරිපාලකගේ අනුමැතිය අවශ්‍යයි. අනුමත කළ පසු සියලුම බිල්පත්, තොග, ගෙවීම්, ණය සහ වෙන්ඩර් ගිණුම් ඉතිහාසය මැකී යනු ඇත (වෙන්ඩර්වරු, පාරිභෝගිකයින් සහ සැකසුම් සුරැකී පවතී).',
                'Clearing shop history requires approval from the POS License Admin app. Once approved, all bills, stock batches, returns, payments, credit balances & settlements will be cleared (Vendors, Customers, Fruit Catalog & Settings are kept).',
              ),
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: s.t('හේතුව (විකල්ප)', 'Reason (Optional)'),
                hintText: s.t('උදා: නව වසර ආරම්භය / පරීක්ෂණ දත්ත මැකීම',
                    'e.g. New season reset / Clear test bills'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.send_outlined, size: 18),
            label: Text(s.t('අනුමැතිය ඉල්ලන්න', 'Send Request')),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;
    setState(() => _checkingClearReq = true);
    try {
      await FirebaseLicenseService.submitClearHistoryRequest(
        deviceId: state.deviceId,
        phone: state.settings.signedInPhone.isNotEmpty
            ? state.settings.signedInPhone
            : state.settings.phone,
        shopName: state.settings.activeShopName(state.settings.language),
        reason: reason,
        platform: 'android',
      );
      await _refreshClearHistoryStatus(silent: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'අනුමැති ඉල්ලීම POS License ඇප් වෙත යවන ලදී! පරිපාලක අනුමත කළ පසු "අනුමැතිය පරීක්ෂා කරන්න" ඔබන්න.',
              'Approval request sent to POS License app! Tap "Check Approval" once admin approves.',
            ),
          ),
          backgroundColor: Colors.orange.shade800,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _checkingClearReq = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _executeApprovedClearHistory() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final fresh = await FirebaseLicenseService.fetchClearHistoryRequest(
      deviceId: state.deviceId,
    );
    if (!mounted) return;
    setState(() => _clearRequest = fresh);
    if (fresh == null || !fresh.isApproved) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('පරිපාලකගේ අනුමැතිය තවමත් ලැබී නැත.',
                'Not approved by POS License Admin yet.'),
          ),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          s.t('සියලු අලෙවි ඉතිහාසය මකා දමන්නද?', 'Confirm Clear Shop History?'),
        ),
        content: Text(
          s.t(
            'මෙය ආපසු හැරවිය නොහැක! සියලුම බිල්පත්, තොග, ගෙවීම්, ණය සහ ගිණුම් පියවීම් ස්ථිරවම මැකී යනු ඇත. ඉදිරියට යන්නද?',
            'This cannot be undone! All sales, stock batches, returns, payments, settlements, and customer balances will be permanently cleared. Continue?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.t('ඔව්, සියල්ල මකන්න', 'Yes, Clear History')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _checkingClearReq = true);
    try {
      await state.clearShopSalesHistory(fresh);
      await _refreshClearHistoryStatus(silent: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('ආයතනයේ අලෙවි ඉතිහාසය සාර්ථකව මකා දමන ලදී!',
                'Shop sales history cleared successfully!'),
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _checkingClearReq = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final settings = context.read<AppState>().settings;
      _shopSiCtrl = TextEditingController(text: settings.shopNameSi);
      _shopEnCtrl = TextEditingController(text: settings.shopNameEn);
      _addressCtrl = TextEditingController(text: settings.address);
      _phoneCtrls = settings.phones.isNotEmpty
          ? settings.phones.map((p) => TextEditingController(text: p)).toList()
          : [TextEditingController()];
      _commCtrl = TextEditingController(
          text: settings.commissionPercent.toStringAsFixed(1));
      _footerSiCtrl = TextEditingController(text: settings.receiptFooterSi);
      _footerEnCtrl = TextEditingController(text: settings.receiptFooterEn);
      _ipCtrl = TextEditingController(text: settings.printerIp);
      _portCtrl = TextEditingController(text: settings.printerPort.toString());
      _paperWidth = settings.paperWidth;
      _printerType = settings.printerType;
      _btName = settings.bluetoothPrinterName;
      _btAddress = settings.bluetoothPrinterAddress;
      _usbName = settings.usbPrinterName;
      _usbVendorId = settings.usbVendorId;
      _usbProductId = settings.usbProductId;
      _logoScale = settings.thermalLogoScale;
      _showShopDetailsOnBill = settings.showShopDetailsOnBill;
      _footerFontSize = settings.footerFontSize;
      _footerBold = settings.footerBold;
      _footerItalic = settings.footerItalic;
      _footerUnderline = settings.footerUnderline;
      _printContrast = settings.printContrast;
      _autoRefreshSeconds = settings.autoRefreshSeconds;
      _themeColorHex = settings.themeColorHex;
      _buttonRadius = settings.buttonRadius;
      _recentBillsLimit = settings.recentBillsLimit;
      _firebaseSyncBillInterval = settings.firebaseSyncBillInterval;
      _customHexCtrl = TextEditingController(text: settings.themeColorHex);
      _customBillIntervalCtrl = TextEditingController(
        text: settings.firebaseSyncBillInterval.toString(),
      );
      _bankNameCtrl = TextEditingController(text: settings.bankName);
      _bankAccNameCtrl = TextEditingController(text: settings.bankAccountName);
      _bankAccNoCtrl = TextEditingController(text: settings.bankAccountNumber);
      _bankBranchCtrl = TextEditingController(text: settings.bankBranch);
      _showBankDetailsOnBill = settings.showBankDetailsOnBill;
      _showBrandingFooter = settings.showBrandingFooter;
      _customIntervalMode = ![1, 3, 5].contains(_firebaseSyncBillInterval);
      _initialized = true;
      _loadGoogleAccountStatus();
      if (context.read<AppState>().isFullAccess) {
        context.read<AppState>().refreshCrossDeviceStatus();
      }
    }
  }

  Future<void> _loadGoogleAccountStatus() async {
    final state = context.read<AppState>();
    if (!state.isFullAccess) return;
    final user = await state.googleDriveService.signInSilently();
    if (mounted) {
      setState(() => _googleEmail = user?.email ?? state.cloudAccountEmail);
    }
  }

  @override
  void dispose() {
    _shopSiCtrl.dispose();
    _shopEnCtrl.dispose();
    _addressCtrl.dispose();
    for (final c in _phoneCtrls) {
      c.dispose();
    }
    _commCtrl.dispose();
    _footerSiCtrl.dispose();
    _footerEnCtrl.dispose();
    _ipCtrl.dispose();
    _portCtrl.dispose();
    _customHexCtrl.dispose();
    _customBillIntervalCtrl.dispose();
    _bankNameCtrl.dispose();
    _bankAccNameCtrl.dispose();
    _bankAccNoCtrl.dispose();
    _bankBranchCtrl.dispose();
    super.dispose();
  }

  void _applySettingsToControllers(ShopSettings settings) {
    _shopSiCtrl.text = settings.shopNameSi;
    _shopEnCtrl.text = settings.shopNameEn;
    _addressCtrl.text = settings.address;
    for (final c in _phoneCtrls) {
      c.dispose();
    }
    _phoneCtrls = settings.phones.isNotEmpty
        ? settings.phones.map((p) => TextEditingController(text: p)).toList()
        : [TextEditingController()];
    _commCtrl.text = settings.commissionPercent.toStringAsFixed(1);
    _footerSiCtrl.text = settings.receiptFooterSi;
    _footerEnCtrl.text = settings.receiptFooterEn;
    _ipCtrl.text = settings.printerIp;
    _portCtrl.text = settings.printerPort.toString();
    _paperWidth = settings.paperWidth;
    _printerType = settings.printerType;
    _btName = settings.bluetoothPrinterName;
    _btAddress = settings.bluetoothPrinterAddress;
    _usbName = settings.usbPrinterName;
    _usbVendorId = settings.usbVendorId;
    _usbProductId = settings.usbProductId;
    _logoScale = settings.thermalLogoScale;
    _showShopDetailsOnBill = settings.showShopDetailsOnBill;
    _footerFontSize = settings.footerFontSize;
    _footerBold = settings.footerBold;
    _footerItalic = settings.footerItalic;
    _footerUnderline = settings.footerUnderline;
    _printContrast = settings.printContrast;
    _autoRefreshSeconds = settings.autoRefreshSeconds;
    _themeColorHex = settings.themeColorHex;
    _buttonRadius = settings.buttonRadius;
    _recentBillsLimit = settings.recentBillsLimit;
    _firebaseSyncBillInterval = settings.firebaseSyncBillInterval;
    _customHexCtrl.text = settings.themeColorHex;
    _customBillIntervalCtrl.text = settings.firebaseSyncBillInterval.toString();
    _bankNameCtrl.text = settings.bankName;
    _bankAccNameCtrl.text = settings.bankAccountName;
    _bankAccNoCtrl.text = settings.bankAccountNumber;
    _bankBranchCtrl.text = settings.bankBranch;
    _showBankDetailsOnBill = settings.showBankDetailsOnBill;
    _showBrandingFooter = settings.showBrandingFooter;
    _customIntervalMode = ![1, 3, 5].contains(_firebaseSyncBillInterval);
  }

  Future<void> _saveForm({bool showToast = true}) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final comm = double.tryParse(_commCtrl.text.trim()) ?? 10.0;
    final port = int.tryParse(_portCtrl.text.trim()) ?? 9100;
    final rawPhones = _phoneCtrls
        .map((c) => c.text.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final phones = state.isFullAccess ? rawPhones : rawPhones.take(1).toList();

    final updated = state.settings.copyWith(
      shopNameSi: _shopSiCtrl.text.trim(),
      shopNameEn: _shopEnCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      phones: phones,
      commissionPercent: comm.clamp(0.0, 100.0),
      thermalLogoScale:
          state.isFullAccess ? _logoScale : state.settings.thermalLogoScale,
      showShopDetailsOnBill: _showShopDetailsOnBill,
      receiptFooterSi: state.isFullAccess
          ? _footerSiCtrl.text.trim()
          : state.settings.receiptFooterSi,
      receiptFooterEn: state.isFullAccess
          ? _footerEnCtrl.text.trim()
          : state.settings.receiptFooterEn,
      footerFontSize: state.isFullAccess
          ? _footerFontSize.clamp(12.0, 30.0)
          : state.settings.footerFontSize,
      footerBold: state.isFullAccess ? _footerBold : state.settings.footerBold,
      footerItalic:
          state.isFullAccess ? _footerItalic : state.settings.footerItalic,
      footerUnderline: state.isFullAccess
          ? _footerUnderline
          : state.settings.footerUnderline,
      printerType: _printerType,
      printerIp: _ipCtrl.text.trim(),
      printerPort: port,
      bluetoothPrinterName: _btName,
      bluetoothPrinterAddress: _btAddress,
      usbPrinterName: _usbName,
      usbVendorId: _usbVendorId,
      usbProductId: _usbProductId,
      paperWidth: _paperWidth,
      printContrast: _printContrast.clamp(0, 100),
      autoRefreshSeconds: state.isFullAccess ? _autoRefreshSeconds : 0,
      themeColorHex: _themeColorHex,
      buttonRadius: _buttonRadius.clamp(0, 28),
      recentBillsLimit: _recentBillsLimit,
      firebaseSyncBillInterval: _firebaseSyncBillInterval.clamp(1, 1000),
      showBrandingFooter: state.isFullAccess
          ? _showBrandingFooter
          : state.settings.showBrandingFooter,
      bankName: state.isFullAccess
          ? _bankNameCtrl.text.trim()
          : state.settings.bankName,
      bankAccountName: state.isFullAccess
          ? _bankAccNameCtrl.text.trim()
          : state.settings.bankAccountName,
      bankAccountNumber: state.isFullAccess
          ? _bankAccNoCtrl.text.trim()
          : state.settings.bankAccountNumber,
      bankBranch: state.isFullAccess
          ? _bankBranchCtrl.text.trim()
          : state.settings.bankBranch,
      showBankDetailsOnBill: state.isFullAccess
          ? _showBankDetailsOnBill
          : state.settings.showBankDetailsOnBill,
    );
    await state.updateSettings(updated);
    if (showToast && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t('සැකසුම් සුරැකිණි', 'Settings saved')),
          backgroundColor: Colors.green.shade700,
        ),
      );
    }
  }

  Future<void> _pickLogo({required bool isThermalHeader}) async {
    final state = context.read<AppState>();
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    final savedPath = await state.saveBrandingImage(
      sourcePath: picked.path,
      targetName: isThermalHeader ? 'thermal_header' : 'company_logo',
    );

    final updated = isThermalHeader
        ? state.settings.copyWith(thermalHeaderPath: savedPath)
        : state.settings.copyWith(companyLogoPath: savedPath);
    await state.updateSettings(updated);
  }

  Future<void> _selectBluetoothPrinter() async {
    final s = context.read<AppState>().strings;
    try {
      final devices =
          await ThermalPrinterService().getPairedBluetoothDevices();
      if (!mounted) return;
      if (devices.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.noPairedBluetooth)),
        );
        return;
      }
      final picked = await showDialog<PairedBluetoothDevice>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.selectBluetoothPrinter),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: devices.length,
              itemBuilder: (_, i) {
                final d = devices[i];
                return ListTile(
                  leading: const Icon(Icons.bluetooth),
                  title: Text(d.name),
                  subtitle: Text(d.address),
                  onTap: () => Navigator.pop(ctx, d),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.cancel),
            ),
          ],
        ),
      );
      if (picked != null && mounted) {
        setState(() {
          _btName = picked.name;
          _btAddress = picked.address;
        });
        await _saveForm(showToast: false);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _selectUsbPrinter() async {
    final s = context.read<AppState>().strings;
    try {
      final devices = await ThermalPrinterService().getUsbDevices();
      if (!mounted) return;
      if (devices.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.noUsbPrintersFound)),
        );
        return;
      }
      final picked = await showDialog<UsbPrinterDevice>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.selectUsbPrinter),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: devices.length,
              itemBuilder: (_, i) {
                final d = devices[i];
                return ListTile(
                  leading: Icon(
                    d.isPrinterClass ? Icons.print : Icons.usb,
                    color: d.isPrinterClass ? Colors.green.shade700 : null,
                  ),
                  title: Text(d.name),
                  subtitle: Text(
                    '${d.idLabel}${d.isPrinterClass ? ' • Printer' : ''}',
                  ),
                  onTap: () => Navigator.pop(ctx, d),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.cancel),
            ),
          ],
        ),
      );
      if (picked != null && mounted) {
        setState(() {
          _usbName = picked.name;
          _usbVendorId = picked.vendorId;
          _usbProductId = picked.productId;
        });
        await _saveForm(showToast: false);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _toggleAppLock(bool enable) async {
    final state = context.read<AppState>();
    final s = state.strings;
    if (enable) {
      String pin = state.settings.appLockPin;
      if (!ShopSettings.isPinConfigured(pin)) {
        final created = await showPinSetupDialog(context);
        if (created == null) return;
        pin = ShopSettings.hashPin(created);
      } else if (!pin.startsWith(ShopSettings.pinHashPrefix)) {
        pin = ShopSettings.hashPin(pin);
      }
      await state.updateSettings(
        state.settings.copyWith(appLockEnabled: true, appLockPin: pin),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.pinSaved),
            backgroundColor: Colors.green.shade700,
          ),
        );
      }
    } else {
      await state.updateSettings(
        state.settings.copyWith(appLockEnabled: false),
      );
    }
  }

  Future<void> _changePin() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final created = await showPinSetupDialog(context);
    if (created == null) return;
    await state.updateSettings(
      state.settings.copyWith(
        appLockEnabled: true,
        appLockPin: ShopSettings.hashPin(created),
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.pinSaved),
          backgroundColor: Colors.green.shade700,
        ),
      );
    }
  }

  /// Shows Test Print preview BEFORE printing, with live Contrast adjustment slider!
  Future<void> _openInteractiveTestPrintPreview() async {
    await _saveForm(showToast: false);
    if (!mounted) return;
    final state = context.read<AppState>();
    final s = state.strings;

    int modalContrast = _printContrast;
    int modalFontScale = state.settings.billFontScalePercent.clamp(80, 140);
    RenderedReceipt rendered = await ReceiptRenderer.renderTestPrint(
      settings: state.settings.copyWith(
        printContrast: modalContrast,
        billFontScalePercent: modalFontScale,
      ),
      strings: s,
      simulateThermalMonochrome: true,
    );
    if (!mounted) return;

    bool printing = false;
    bool rendering = false;
    String? statusMsg;
    bool isErr = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          insetPadding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460, maxHeight: 780),
            child: Column(
              children: [
                AppBar(
                  title: Text(s.previewBeforePrint),
                  automaticallyImplyLeading: false,
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${s.printContrast}: $modalContrast%',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${s.lightContrast} ↔ ${s.darkContrast}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                      Slider(
                        value: modalContrast.toDouble(),
                        min: 0,
                        max: 100,
                        divisions: 20,
                        label: '$modalContrast%',
                        onChanged: (v) {
                          setModalState(() => modalContrast = v.round());
                        },
                        onChangeEnd: (v) async {
                          final nextVal = v.round();
                          setModalState(() => rendering = true);
                          setState(() => _printContrast = nextVal);
                          await state.updateSettings(
                            state.settings.copyWith(
                              printContrast: nextVal,
                              billFontScalePercent: modalFontScale,
                            ),
                          );
                          final updated = await ReceiptRenderer.renderTestPrint(
                            settings: state.settings,
                            strings: s,
                            simulateThermalMonochrome: true,
                          );
                          if (ctx.mounted) {
                            setModalState(() {
                              rendered = updated;
                              rendering = false;
                            });
                          }
                        },
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${s.t("බිල් අකුරු ප්‍රමාණය", "Bill Font Size")}: $modalFontScale%',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            s.t('කුඩා ↔ විශාල', 'Small ↔ Large'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                      Slider(
                        value: modalFontScale.toDouble(),
                        min: 80,
                        max: 140,
                        divisions: 12,
                        label: '$modalFontScale%',
                        onChanged: (v) {
                          setModalState(() => modalFontScale = v.round());
                        },
                        onChangeEnd: (v) async {
                          final nextFont = v.round();
                          setModalState(() => rendering = true);
                          await state.updateSettings(
                            state.settings.copyWith(
                              printContrast: modalContrast,
                              billFontScalePercent: nextFont,
                            ),
                          );
                          final updated = await ReceiptRenderer.renderTestPrint(
                            settings: state.settings,
                            strings: s,
                            simulateThermalMonochrome: true,
                          );
                          if (ctx.mounted) {
                            setModalState(() {
                              rendered = updated;
                              rendering = false;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    color: Colors.grey.shade200,
                    width: double.infinity,
                    child: rendering
                        ? const Center(child: CircularProgressIndicator())
                        : SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: Center(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.12),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Image.memory(
                                  rendered.previewPngBytes,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
                if (statusMsg != null)
                  Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    color: isErr ? Colors.red.shade50 : Colors.green.shade50,
                    child: Text(
                      statusMsg!,
                      style: TextStyle(
                        color:
                            isErr ? Colors.red.shade800 : Colors.green.shade800,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(s.close),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: (printing || rendering)
                              ? null
                              : () async {
                                  setModalState(() {
                                    printing = true;
                                    statusMsg = null;
                                  });
                                  try {
                                    await ThermalPrinterService()
                                        .printUsingSettings(
                                      settings: state.settings,
                                      escPosBytes: rendered.escPosBytes,
                                    );
                                    if (ctx.mounted) {
                                      setModalState(() {
                                        printing = false;
                                        isErr = false;
                                        statusMsg = s.t(
                                            'පරීක්ෂණ මුද්‍රණය සාර්ථකයි!',
                                            'Test print sent successfully!');
                                      });
                                    }
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      setModalState(() {
                                        printing = false;
                                        isErr = true;
                                        statusMsg = '${s.t("දෝෂය", "Error")}: $e';
                                      });
                                    }
                                  }
                                },
                          icon: printing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.print),
                          label: Text(s.printReceipt),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _exportJson() async {
    await _saveForm(showToast: false);
    if (!mounted) return;
    final s = context.read<AppState>().strings;
    try {
      final path = await BackupService(DatabaseService.instance)
          .exportAndShareBackup();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '${s.t("දත්ත, සැකසුම් සහ පින්තූර Backup සුරැකිණි", "Full backup (data, settings & images) saved")}: $path'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _importJson() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.importBackup),
        content: Text(
          s.t(
            'මෙය දැනට ඇති සියලුම දත්ත, සැකසුම් සහ Logo පින්තූර Backup ගොනුව මගින් ප්‍රතිස්ථාපනය කරයි. ඉදිරියට යන්නද?',
            'This will replace all current local records, settings, and branding images with the selected backup JSON. Continue?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.confirm),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      final restored = await BackupService(DatabaseService.instance)
          .pickAndRestoreBackup();
      if (restored) {
        await state.reloadSettingsAndData();
        if (!mounted) return;
        setState(() {
          _applySettingsToControllers(state.settings);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.t('දත්ත, සැකසුම් සහ පින්තූර සාර්ථකව Restore කරන ලදී',
                'Data, settings & images restored successfully')),
            backgroundColor: Colors.green.shade700,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _importGoogleServicesJson() async {
    final state = context.read<AppState>();
    final s = state.strings;
    try {
      final config = await state.importFirebaseGoogleServicesJson();
      if (config != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${s.firebaseConnected}: ${config.projectId}'),
            backgroundColor: Colors.green.shade700,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _showCloudSetupInfoDialog() async {
    final state = context.read<AppState>();
    final s = state.strings;
    const pkg = 'com.fruitpos.fruit_wholesale_pos';
    final sha1 = state.appSignatureSha1;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.cloudSetupInfo),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.t(
                  'Firebase සහ Google Drive ක්‍රියාත්මක කිරීමට පහත Package Name සහ SHA-1 අගය Firebase Console (Project Settings -> Android App) වෙත එක් කරන්න:',
                  'To enable Firebase Sync and Google Drive Sign-In (fixes Error 10), register this Package Name and SHA-1 fingerprint in Firebase Console → Project Settings → Android App, then enable Cloud Firestore & Google Drive API:',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              const Text(
                'Package Name',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Expanded(
                    child: SelectableText(
                      pkg,
                      style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 18),
                    onPressed: () async {
                      await Clipboard.setData(const ClipboardData(text: pkg));
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Package name copied')),
                        );
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'APK SHA-1 Fingerprint',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      sha1.isNotEmpty ? sha1 : 'Unavailable on this platform',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                  if (sha1.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: sha1));
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('SHA-1 copied')),
                          );
                        }
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.close),
          ),
        ],
      ),
    );
  }

  Future<void> _syncFirebase() async {
    await _saveForm(showToast: false);
    if (!mounted) return;
    final state = context.read<AppState>();
    final s = state.strings;
    try {
      final syncedAt = await state.syncToFirebaseNow();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${s.firebaseSyncTitle}: ${_timeFmt.format(syncedAt)}',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _restoreFirebase() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.firebaseRestore),
        content: Text(
          s.t(
            'Firebase හි සුරැකි දත්ත මගින් දැනට ඇති සියලුම දත්ත ප්‍රතිස්ථාපනය වේ. ඉදිරියට යන්නද?',
            'This will replace current local data with your latest Firebase cloud database snapshot. Continue?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.confirm),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    try {
      await state.restoreFromFirebaseNow();
      if (!mounted) return;
      setState(() {
        _applySettingsToControllers(state.settings);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('Firebase වෙතින් දත්ත සාර්ථකව Restore කරන ලදී',
                'Database restored from Firebase successfully'),
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _connectOrDisconnectGoogle() async {
    final state = context.read<AppState>();
    try {
      if (_googleEmail != null || state.cloudAccountEmail != null) {
        await state.disconnectGoogleCloudAccount();
        if (mounted) setState(() => _googleEmail = null);
      } else {
        final email = await state.connectGoogleCloudAccount();
        if (mounted) setState(() => _googleEmail = email);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _backupToGoogleDrive() async {
    await _saveForm(showToast: false);
    if (!mounted) return;
    final state = context.read<AppState>();
    final s = state.strings;
    try {
      final file = await state.backupToGoogleDriveNow();
      if (!mounted) return;
      setState(() {
        _googleEmail = state.googleDriveService.currentUser?.email ?? _googleEmail;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${s.t("Google Drive Backup සාර්ථකයි", "Uploaded to Google Drive")}: ${file.name}',
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _restoreFromGoogleDrive() async {
    final state = context.read<AppState>();
    final s = state.strings;
    try {
      final files = await state.listGoogleDriveBackups();
      if (!mounted) return;
      setState(() {
        _googleEmail = state.googleDriveService.currentUser?.email ?? _googleEmail;
      });
      if (files.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.noCloudBackupsFound)),
        );
        return;
      }

      final chosen = await showDialog<DriveBackupFile>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.selectCloudBackup),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: files.length,
              itemBuilder: (_, i) {
                final f = files[i];
                final kb = f.sizeBytes != null
                    ? '${(f.sizeBytes! / 1024).toStringAsFixed(1)} KB'
                    : '';
                final ts = f.modifiedTime != null
                    ? _timeFmt.format(f.modifiedTime!)
                    : '';
                return ListTile(
                  leading: const Icon(Icons.cloud_done_outlined),
                  title: Text(f.name, overflow: TextOverflow.ellipsis),
                  subtitle: Text([ts, kb].where((e) => e.isNotEmpty).join(' • ')),
                  onTap: () => Navigator.pop(ctx, f),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.cancel),
            ),
          ],
        ),
      );

      if (chosen == null || !mounted) return;

      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.googleDriveRestore),
          content: Text(
            s.t(
              '${chosen.name} ගොනුව මගින් දැනට ඇති සියලුම දත්ත ප්‍රතිස්ථාපනය වේ. ඉදිරියට යන්නද?',
              'Restore ${chosen.name}? This will replace all current local records, settings, and branding images.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.confirm),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;

      await state.restoreFromGoogleDrive(chosen.id);
      if (!mounted) return;
      setState(() {
        _applySettingsToControllers(state.settings);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('Google Drive වෙතින් දත්ත සාර්ථකව Restore කරන ලදී',
                'Restored from Google Drive successfully'),
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  String _formatIsoTimestamp(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return '-';
    return _timeFmt.format(dt.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final settings = state.settings;
    final isFull = state.isFullAccess;
    final license = state.licenseResult;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.settingsTitle),
        actions: [
          FilledButton.icon(
            onPressed: _saveForm,
            icon: const Icon(Icons.save_outlined),
            label: Text(s.save),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // Account & License Card (v1.1.0)
          Card(
            color: isFull
                ? Colors.green.withValues(alpha: 0.1)
                : Colors.amber.withValues(alpha: 0.1),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        isFull
                            ? Icons.verified_outlined
                            : Icons.workspace_premium_outlined,
                        color: isFull
                            ? Colors.green.shade800
                            : Colors.amber.shade900,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.accountAndLicense,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Chip(
                        label: Text(
                          isFull
                              ? s.fullAccessMode
                              : license.isExpired
                                  ? s.licenseExpiredBadge
                                  : s.freeTierMode,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (settings.signedInPhone.isNotEmpty)
                    Text('${s.phone}: ${settings.signedInPhone}'),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.deviceIdLabel}: ${state.deviceId}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: s.copyDeviceId,
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: state.deviceId),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(s.deviceIdCopied)),
                          );
                        },
                      ),
                    ],
                  ),
                  if (license.expiryDate != null)
                    Text(
                      '${s.validUntil}: ${_dateFmt.format(license.expiryDate!)}${isFull ? ' (${license.daysRemaining} ${s.daysRemaining})' : ''}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              const PhoneSignInScreen(openedFromSettings: true),
                        ),
                      );
                      if (mounted) {
                        setState(() {
                          _applySettingsToControllers(
                              context.read<AppState>().settings);
                        });
                      }
                    },
                    icon: const Icon(Icons.vpn_key_outlined),
                    label: Text(s.activateLicense),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Themes (Day / Dark / AMOLED + Theme Colors + Button Shape) — Full Access Only
          if (!isFull)
            LockedFeatureCard(
              title: '${s.themeModeTitle} & ${s.themeCustomization}',
              icon: Icons.palette_outlined,
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.themeModeTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'day',
                          label: Text(s.dayMode),
                          icon: const Icon(Icons.light_mode_outlined, size: 16),
                        ),
                        ButtonSegment(
                          value: 'dark',
                          label: Text(s.nightMode),
                          icon: const Icon(Icons.dark_mode_outlined, size: 16),
                        ),
                        ButtonSegment(
                          value: 'amoled',
                          label: Text(s.amoledMode),
                          icon: const Icon(Icons.contrast, size: 16),
                        ),
                      ],
                      selected: {
                        !settings.darkMode
                            ? 'day'
                            : (settings.amoledMode ? 'amoled' : 'dark')
                      },
                      onSelectionChanged: (sel) {
                        final mode = sel.first;
                        state.updateSettings(
                          settings.copyWith(
                            darkMode: mode != 'day',
                            amoledMode: mode == 'amoled',
                          ),
                        );
                      },
                    ),
                    const Divider(height: 24),
                    Text(
                      s.themeCustomization,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.themeColorLabel,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final preset in _themePresets)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _themeColorHex = preset.$1;
                                _customHexCtrl.text = preset.$1;
                              });
                              state.updateSettings(
                                settings.copyWith(themeColorHex: preset.$1),
                              );
                            },
                            child: Tooltip(
                              message: preset.$2,
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: Color(
                                    int.parse(
                                      'FF${preset.$1.replaceAll('#', '')}',
                                      radix: 16,
                                    ),
                                  ),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _themeColorHex.toUpperCase() ==
                                            preset.$1.toUpperCase()
                                        ? Theme.of(context).colorScheme.onSurface
                                        : Colors.transparent,
                                    width: 2.5,
                                  ),
                                ),
                                child: _themeColorHex.toUpperCase() ==
                                        preset.$1.toUpperCase()
                                    ? const Icon(
                                        Icons.check,
                                        size: 18,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _customHexCtrl,
                            decoration: InputDecoration(
                              labelText: s.customHexColor,
                              hintText: '#1B7F4B',
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed: () {
                            final raw = _customHexCtrl.text
                                .trim()
                                .replaceAll('#', '')
                                .toUpperCase();
                            if (raw.length == 6 &&
                                int.tryParse('FF$raw', radix: 16) != null) {
                              final formatted = '#$raw';
                              setState(() {
                                _themeColorHex = formatted;
                                _customHexCtrl.text = formatted;
                              });
                              state.updateSettings(
                                settings.copyWith(themeColorHex: formatted),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    s.t('වලංගු Hex වර්ණ කේතයක් යොදන්න (උදා: #1B7F4B)',
                                        'Enter a valid 6-digit hex color (e.g. #1B7F4B)'),
                                  ),
                                ),
                              );
                            }
                          },
                          child: Text(s.t('යොදන්න', 'Apply')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      s.buttonShapeLabel,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    SegmentedButton<int>(
                      segments: [
                        ButtonSegment(value: 2, label: Text(s.shapeSquare)),
                        ButtonSegment(value: 10, label: Text(s.shapeSoft)),
                        ButtonSegment(value: 16, label: Text(s.shapeRounded)),
                        ButtonSegment(value: 24, label: Text(s.shapePill)),
                      ],
                      selected: {
                        const [2, 10, 16, 24].contains(_buttonRadius)
                            ? _buttonRadius
                            : 10
                      },
                      onSelectionChanged: (sel) {
                        setState(() => _buttonRadius = sel.first);
                        state.updateSettings(
                          settings.copyWith(buttonRadius: sel.first),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 12),

          // Language, Recent Bills Limit & Quick Actions Edit Mode
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.languageSetting,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<AppLanguage>(
                    segments: const [
                      ButtonSegment(
                        value: AppLanguage.si,
                        label: Text('සිංහල (Sinhala)'),
                      ),
                      ButtonSegment(
                        value: AppLanguage.en,
                        label: Text('English'),
                      ),
                    ],
                    selected: {settings.language},
                    onSelectionChanged: (sel) {
                      state.updateSettings(
                        settings.copyWith(language: sel.first),
                      );
                    },
                  ),
                  const Divider(height: 24),
                  Text(
                    s.recentBillsLimitTitle,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<int>(
                    segments: [
                      const ButtonSegment(value: 5, label: Text('5')),
                      const ButtonSegment(value: 10, label: Text('10')),
                      const ButtonSegment(value: 20, label: Text('20')),
                      ButtonSegment(
                          value: 0, label: Text(s.t('අද සියල්ල', 'Today All'))),
                    ],
                    selected: {_recentBillsLimit},
                    onSelectionChanged: (sel) {
                      setState(() => _recentBillsLimit = sel.first);
                      state.updateSettings(
                        settings.copyWith(recentBillsLimit: sel.first),
                      );
                    },
                  ),
                  const Divider(height: 24),
                  Text(
                    s.quickActionsEditTitle,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.quickActionsEditHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final qa in [
                        ('new_sale', s.newSale),
                        ('stock_in', s.stockIn),
                        ('settle_credit', s.settleCredit),
                        ('vendor_settlement', s.vendorSettlement),
                        ('non_stock_bill', s.t('තොග-රහිත බිල', 'Non-Stock Bill')),
                        ('other_payments', s.laborPayment),
                        ('add_vendor', s.addVendor),
                        ('add_customer', s.addCustomer),
                        ('return_item', s.returnItem),
                        ('reports', s.navReports),
                        ('settings', s.navSettings),
                        ('sync_now', s.syncDevicesNow),
                      ])
                        FilterChip(
                          label: Text(qa.$2),
                          selected: settings.quickActions.contains(qa.$1),
                          onSelected: (checked) {
                            final next = List<String>.from(settings.quickActions);
                            if (checked) {
                              if (!next.contains(qa.$1)) next.add(qa.$1);
                            } else {
                              next.remove(qa.$1);
                            }
                            state.updateSettings(
                              settings.copyWith(quickActions: next),
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Fruit Catalog & Pre-Setup Wizard Shortcuts
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        Theme.of(context).colorScheme.primaryContainer,
                    child: const Icon(Icons.eco_outlined),
                  ),
                  title: Text(
                    s.manageFruitList,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text('${state.fruits.length} ${s.fruitType}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) => const FruitListScreen()),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        Theme.of(context).colorScheme.secondaryContainer,
                    child: const Icon(Icons.auto_fix_high_outlined),
                  ),
                  title: Text(
                    s.runPreSetup,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            const PreSetupScreen(openedFromSettings: true),
                      ),
                    );
                    if (mounted) {
                      setState(() {
                        _applySettingsToControllers(
                            context.read<AppState>().settings);
                      });
                    }
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Auto Refresh Interval (Full Access Only)
          if (!isFull)
            LockedFeatureCard(
              title: s.autoRefreshTitle,
              icon: Icons.autorenew,
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.autoRefreshTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final opt in [
                          (0, s.off),
                          (15, '15s'),
                          (30, '30s'),
                          (60, '1m'),
                          (300, '5m'),
                        ])
                          ChoiceChip(
                            label: Text(opt.$2),
                            selected: _autoRefreshSeconds == opt.$1,
                            onSelected: (_) {
                              setState(() => _autoRefreshSeconds = opt.$1);
                              state.updateSettings(
                                settings.copyWith(autoRefreshSeconds: opt.$1),
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 12),

          // Shop Profile & Multiple Phone Numbers
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.shopProfile,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _shopSiCtrl,
                    decoration: InputDecoration(
                      labelText: s.t('කඩේ නම (සිංහල)', 'Shop Name (Sinhala)'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _shopEnCtrl,
                    decoration: InputDecoration(
                      labelText: s.t('කඩේ නම (English)', 'Shop Name (English)'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _addressCtrl,
                    decoration: InputDecoration(
                      labelText: s.shopAddress,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isFull ? s.phoneNumbers : s.phone,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          if (!isFull) {
                            showFullAccessRequiredDialog(
                              context,
                              featureName: s.phoneNumbers,
                            );
                            return;
                          }
                          setState(() {
                            _phoneCtrls.add(TextEditingController());
                          });
                        },
                        icon: Icon(
                          isFull ? Icons.add_call : Icons.lock_outline,
                          size: 18,
                        ),
                        label: Text(s.addPhoneNumber),
                      ),
                    ],
                  ),
                  if (!isFull)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        s.singlePhoneOnlyFree,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ...List.generate(isFull ? _phoneCtrls.length : 1, (idx) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _phoneCtrls[idx],
                              keyboardType: TextInputType.phone,
                              decoration: InputDecoration(
                                labelText: isFull
                                    ? '${s.phone} ${idx + 1}'
                                    : s.phone,
                                border: const OutlineInputBorder(),
                                prefixIcon: const Icon(Icons.phone_outlined),
                              ),
                            ),
                          ),
                          if (isFull && _phoneCtrls.length > 1)
                            IconButton(
                              icon: const Icon(
                                Icons.remove_circle_outline,
                                color: Colors.red,
                              ),
                              onPressed: () {
                                setState(() {
                                  final removed = _phoneCtrls.removeAt(idx);
                                  removed.dispose();
                                });
                              },
                            ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _commCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.commissionRate,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.showShopDetailsOnBill),
                    value: _showShopDetailsOnBill,
                    onChanged: (v) =>
                        setState(() => _showShopDetailsOnBill = v),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Receipt Footer (Full Access Only)
          if (!isFull)
            LockedFeatureCard(
              title: s.receiptFooterSettings,
              icon: Icons.short_text,
            )
          else
            Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.receiptFooterSettings,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _footerSiCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: s.footerSinhala,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _footerEnCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: s.footerEnglish,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.footerStyle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text('${s.fontSize}: ${_footerFontSize.round()}'),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        onPressed: _footerFontSize > 12
                            ? () => setState(() => _footerFontSize -= 2)
                            : null,
                        icon: const Icon(Icons.remove, size: 18),
                      ),
                      const SizedBox(width: 4),
                      IconButton.outlined(
                        onPressed: _footerFontSize < 30
                            ? () => setState(() => _footerFontSize += 2)
                            : null,
                        icon: const Icon(Icons.add, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilterChip(
                        label: const Text(
                          'B',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        selected: _footerBold,
                        onSelected: (v) => setState(() => _footerBold = v),
                      ),
                      FilterChip(
                        label: const Text(
                          'I',
                          style: TextStyle(fontStyle: FontStyle.italic),
                        ),
                        selected: _footerItalic,
                        onSelected: (v) => setState(() => _footerItalic = v),
                      ),
                      FilterChip(
                        label: const Text(
                          'U',
                          style: TextStyle(
                            decoration: TextDecoration.underline,
                          ),
                        ),
                        selected: _footerUnderline,
                        onSelected: (v) =>
                            setState(() => _footerUnderline = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Live Mini Preview of the Footer
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade400),
                    ),
                    child: Text(
                      settings.language == AppLanguage.si
                          ? (_footerSiCtrl.text.trim().isNotEmpty
                              ? _footerSiCtrl.text.trim()
                              : s.rcThankYou)
                          : (_footerEnCtrl.text.trim().isNotEmpty
                              ? _footerEnCtrl.text.trim()
                              : s.rcThankYou),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.black,
                        fontSize: (_footerFontSize * 0.75).clamp(11.0, 24.0),
                        fontWeight:
                            _footerBold ? FontWeight.bold : FontWeight.normal,
                        fontStyle:
                            _footerItalic ? FontStyle.italic : FontStyle.normal,
                        decoration: _footerUnderline
                            ? TextDecoration.underline
                            : TextDecoration.none,
                      ),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      s.showBrandingFooterLabel,
                      style: const TextStyle(fontSize: 13),
                    ),
                    value: _showBrandingFooter,
                    onChanged: (v) {
                      setState(() => _showBrandingFooter = v);
                      state.updateSettings(
                        settings.copyWith(showBrandingFooter: v),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: _openInteractiveTestPrintPreview,
                    icon: const Icon(Icons.preview_outlined),
                    label: Text(s.previewBeforePrint),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Bank Details (Full Access Only)
          if (!isFull)
            LockedFeatureCard(
              title: s.bankDetailsTitle,
              icon: Icons.account_balance_outlined,
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      s.bankDetailsTitle,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _bankNameCtrl,
                      decoration: InputDecoration(
                        labelText: s.bankNameLabel,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _bankAccNameCtrl,
                      decoration: InputDecoration(
                        labelText: s.bankAccountNameLabel,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _bankAccNoCtrl,
                      decoration: InputDecoration(
                        labelText: s.bankAccountNumberLabel,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _bankBranchCtrl,
                      decoration: InputDecoration(
                        labelText: s.bankBranchLabel,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.showBankOnBill),
                      value: _showBankDetailsOnBill,
                      onChanged: (v) =>
                          setState(() => _showBankDetailsOnBill = v),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 12),

          // Branding Assets & Bill Logo Size (50% / 75% / 100%)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.brandingAssets,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  _ImageAssetPickerTile(
                    title: s.companyLogo,
                    imagePath: settings.companyLogoPath,
                    uploadLabel: s.uploadImage,
                    removeLabel: s.removeImage,
                    onPick: () => _pickLogo(isThermalHeader: false),
                    onRemove: () => state.updateSettings(
                      settings.copyWith(clearCompanyLogo: true),
                    ),
                  ),
                  const Divider(height: 24),
                  if (!isFull)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.lock_outline,
                          color: Colors.amber.shade900),
                      title: Text(
                        s.thermalHeaderImage,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        s.t(
                          'තාප මුද්‍රණ ශීර්ෂ පින්තූරය Full Access සඳහා පමණි (බෙදාගන්නා බිල් සඳහා ආයතන ලාංඡනය භාවිතා වේ).',
                          'Thermal Print Header Image is Full Access only (Company Logo is used when sharing bills).',
                        ),
                      ),
                      trailing: OutlinedButton(
                        onPressed: () => showFullAccessRequiredDialog(
                          context,
                          featureName: s.thermalHeaderImage,
                        ),
                        child: Text(s.fullAccessMode),
                      ),
                    )
                  else
                    _ImageAssetPickerTile(
                      title:
                          '${s.thermalHeaderImage} (${s.t("මුද්‍රණය සඳහා පමණි", "Print Only")})',
                      imagePath: settings.thermalHeaderPath,
                      uploadLabel: s.uploadImage,
                      removeLabel: s.removeImage,
                      onPick: () => _pickLogo(isThermalHeader: true),
                      onRemove: () => state.updateSettings(
                        settings.copyWith(clearThermalHeader: true),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.thermalLogoSize,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (!isFull)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lock,
                                size: 14, color: Colors.amber.shade900),
                            const SizedBox(width: 4),
                            Text(
                              s.fullAccessMode,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.amber.shade900,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (!isFull)
                    OutlinedButton.icon(
                      onPressed: () => showFullAccessRequiredDialog(
                        context,
                        featureName: s.thermalLogoSize,
                      ),
                      icon: const Icon(Icons.lock_outline),
                      label: Text('${s.thermalLogoSize} (${s.fullAccessMode})'),
                    )
                  else
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 50, label: Text('50%')),
                        ButtonSegment(value: 75, label: Text('75%')),
                        ButtonSegment(value: 100, label: Text('100%')),
                      ],
                      selected: {_logoScale},
                      onSelectionChanged: (sel) {
                        setState(() => _logoScale = sel.first);
                      },
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // App Lock (PIN Security) — Full Access Only
          if (!isFull)
            LockedFeatureCard(
              title: s.appLockTitle,
              icon: Icons.lock_outline,
            )
          else
            Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.appLockTitle,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.enableAppLock),
                    value: settings.appLockEnabled,
                    onChanged: _toggleAppLock,
                  ),
                  if (settings.appLockEnabled) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.lockOnBackground),
                      value: settings.lockOnBackground,
                      onChanged: (v) => state.updateSettings(
                        settings.copyWith(lockOnBackground: v),
                      ),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: _changePin,
                      icon: const Icon(Icons.pin_outlined),
                      label: Text(s.changePin),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Thermal Printer Settings (Wi-Fi OR Bluetooth + Print Contrast + Test Print Preview)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.printerSettings,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Text(s.printerConnectionType),
                  const SizedBox(height: 6),
                  SegmentedButton<PrinterConnectionType>(
                    segments: [
                      ButtonSegment(
                        value: PrinterConnectionType.wifi,
                        label: Text(s.wifiPrinter),
                        icon: const Icon(Icons.wifi),
                      ),
                      ButtonSegment(
                        value: PrinterConnectionType.bluetooth,
                        label: Text(s.bluetoothPrinter),
                        icon: const Icon(Icons.bluetooth),
                      ),
                      ButtonSegment(
                        value: PrinterConnectionType.usb,
                        label: Text(s.usbPrinter),
                        icon: const Icon(Icons.usb),
                      ),
                    ],
                    selected: {_printerType},
                    onSelectionChanged: (sel) {
                      setState(() => _printerType = sel.first);
                    },
                  ),
                  const SizedBox(height: 12),
                  if (_printerType == PrinterConnectionType.wifi)
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _ipCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: s.printerIp,
                              hintText: '192.168.1.100',
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _portCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: s.printerPort,
                              hintText: '9100',
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    )
                  else if (_printerType == PrinterConnectionType.bluetooth)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.bluetooth_connected),
                          title: Text(
                            _btName.isNotEmpty
                                ? _btName
                                : s.t('ප්‍රින්ටරයක් තෝරා නැත',
                                    'No Bluetooth printer selected'),
                          ),
                          subtitle:
                              _btAddress.isNotEmpty ? Text(_btAddress) : null,
                        ),
                        OutlinedButton.icon(
                          onPressed: _selectBluetoothPrinter,
                          icon: const Icon(Icons.bluetooth_searching),
                          label: Text(s.selectBluetoothPrinter),
                        ),
                      ],
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.usb),
                          title: Text(
                            _usbName.isNotEmpty
                                ? _usbName
                                : s.t('USB ප්‍රින්ටරයක් තෝරා නැත (ස්වයංක්‍රීය)',
                                    'No USB printer selected (Auto-detect)'),
                          ),
                          subtitle: _usbVendorId > 0
                              ? Text(
                                  'VID:${_usbVendorId.toRadixString(16).padLeft(4, '0').toUpperCase()} '
                                  'PID:${_usbProductId.toRadixString(16).padLeft(4, '0').toUpperCase()}',
                                )
                              : Text(
                                  s.t('USB OTG කේබලය හරහා තර්මල් ප්‍රින්ටරය සම්බන්ධ කරන්න',
                                      'Connect thermal printer via USB OTG cable'),
                                ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _selectUsbPrinter,
                          icon: const Icon(Icons.usb_rounded),
                          label: Text(s.selectUsbPrinter),
                        ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  Text(s.paperWidth),
                  const SizedBox(height: 6),
                  SegmentedButton<PaperWidth>(
                    segments: const [
                      ButtonSegment(
                        value: PaperWidth.mm58,
                        label: Text('58mm (384px)'),
                      ),
                      ButtonSegment(
                        value: PaperWidth.mm80,
                        label: Text('80mm (576px)'),
                      ),
                    ],
                    selected: {_paperWidth},
                    onSelectionChanged: (sel) {
                      setState(() => _paperWidth = sel.first);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${s.printContrast}: $_printContrast%'),
                      Text(
                        '${s.lightContrast} ↔ ${s.darkContrast}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  Slider(
                    value: _printContrast.toDouble(),
                    min: 0,
                    max: 100,
                    divisions: 20,
                    label: '$_printContrast%',
                    onChanged: (v) {
                      setState(() => _printContrast = v.round());
                    },
                  ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: _openInteractiveTestPrintPreview,
                    icon: const Icon(Icons.print_outlined),
                    label: Text('${s.testPrint} (${s.previewBeforePrint})'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Offline JSON Backup & Restore
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.backupRestore,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _exportJson,
                          icon: const Icon(Icons.upload_file),
                          label: Text(s.exportBackup),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _importJson,
                          icon: const Icon(Icons.restore),
                          label: Text(s.importBackup),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Online Backups (Firebase Sync & Google Drive Backup) — Full Access Only
          if (!isFull)
            LockedFeatureCard(
              title: s.onlineBackupsTitle,
              icon: Icons.cloud_sync_outlined,
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.cloud_sync_outlined),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.onlineBackupsTitle,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (state.isSyncingCloud)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const Divider(height: 20),

                    // Unified Google Account (Isolates each customer's Firebase & Google Drive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .secondaryContainer
                            .withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.account_circle_outlined, size: 22),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.t('පුද්ගලික Google ගිණුම (Firebase + Drive)',
                                      'Private Google Account (Firebase + Drive)'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  (_googleEmail ?? state.cloudAccountEmail) ??
                                      s.t('සම්බන්ධ කර නැත', 'Not connected'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: state.isSyncingCloud
                                ? null
                                : _connectOrDisconnectGoogle,
                            child: Text(
                              (_googleEmail ?? state.cloudAccountEmail) != null
                                  ? s.googleDriveSignOut
                                  : s.googleDriveSignIn,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Google Firebase Online Database Sync
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.firebaseSyncTitle,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                state.firebaseProjectId != null
                                    ? '${s.firebaseConnected}: ${state.firebaseProjectId}'
                                    : s.firebaseNotConfigured,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: state.firebaseProjectId != null
                                          ? Colors.green.shade700
                                          : Colors.orange.shade800,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: state.isSyncingCloud
                              ? null
                              : _importGoogleServicesJson,
                          icon: const Icon(Icons.upload_file, size: 18),
                          label: Text(
                            s.t('JSON එක් කරන්න', 'Import JSON'),
                          ),
                        ),
                      ],
                    ),
                    if (settings.lastFirebaseSyncAt.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '${s.lastSyncedLabel}: ${_formatIsoTimestamp(settings.lastFirebaseSyncAt)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.firebaseAutoSync),
                      subtitle: Text(
                        s.firebaseBillIntervalHint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      value: settings.firebaseAutoSyncEnabled,
                      onChanged: (v) {
                        state.updateSettings(
                          settings.copyWith(firebaseAutoSyncEnabled: v),
                        );
                      },
                    ),
                    if (settings.firebaseAutoSyncEnabled) ...[
                      Text(
                        s.firebaseBillIntervalTitle,
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final n in const [1, 3, 5])
                            ChoiceChip(
                              label: Text('$n ${s.billsSuffix}'),
                              selected: !_customIntervalMode &&
                                  _firebaseSyncBillInterval == n,
                              onSelected: (_) {
                                setState(() {
                                  _customIntervalMode = false;
                                  _firebaseSyncBillInterval = n;
                                  _customBillIntervalCtrl.text = n.toString();
                                });
                                state.updateSettings(
                                  settings.copyWith(
                                      firebaseSyncBillInterval: n),
                                );
                              },
                            ),
                          ChoiceChip(
                            label: Text(s.customLabel),
                            selected: _customIntervalMode,
                            onSelected: (_) {
                              setState(() => _customIntervalMode = true);
                            },
                          ),
                        ],
                      ),
                      if (_customIntervalMode) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _customBillIntervalCtrl,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: s.firebaseBillIntervalTitle,
                                  hintText: 'e.g. 2, 10',
                                  isDense: true,
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: () {
                                final parsed = int.tryParse(
                                  _customBillIntervalCtrl.text.trim(),
                                );
                                if (parsed != null && parsed >= 1) {
                                  final clamped = parsed.clamp(1, 1000);
                                  setState(() {
                                    _firebaseSyncBillInterval = clamped;
                                    _customBillIntervalCtrl.text =
                                        clamped.toString();
                                  });
                                  state.updateSettings(
                                    settings.copyWith(
                                      firebaseSyncBillInterval: clamped,
                                    ),
                                  );
                                }
                              },
                              child: Text(s.t('යොදන්න', 'Apply')),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed:
                                state.isSyncingCloud ? null : _syncFirebase,
                            icon: const Icon(Icons.cloud_upload_outlined),
                            label: Text(s.firebaseSyncNow),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed:
                                state.isSyncingCloud ? null : _restoreFirebase,
                            icon: const Icon(Icons.cloud_download_outlined),
                            label: Text(s.firebaseRestore),
                          ),
                        ),
                      ],
                    ),

                    const Divider(height: 24),

                    // Cross-Device Sync (Same Phone Number — 2 Android / 2 Windows / Android + Windows)
                    Row(
                      children: [
                        const Icon(Icons.devices_outlined, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.crossDeviceSyncTitle,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            settings.isMainDevice
                                ? s.mainDeviceBadge
                                : s.secondaryDeviceBadge,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          backgroundColor: settings.isMainDevice
                              ? Colors.green.withValues(alpha: 0.18)
                              : Colors.blue.withValues(alpha: 0.16),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.crossDeviceSyncSubtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (settings.signedInPhone.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${s.phone}: ${settings.signedInPhone}'
                          '${state.crossDeviceRoomInfo != null ? '  •  ${s.linkedDevicesLabel}: ${state.crossDeviceRoomInfo!.linkedDevices.length}' : ''}',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    if (settings.lastCrossDeviceSyncAt.isNotEmpty)
                      Text(
                        '${s.lastSyncedLabel}: ${_formatIsoTimestamp(settings.lastCrossDeviceSyncAt)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.enableCrossDeviceSync),
                      value: settings.crossDeviceSyncEnabled,
                      onChanged: state.isSyncingCloud
                          ? null
                          : (v) async {
                              try {
                                final outcome =
                                    await state.setCrossDeviceSyncEnabled(v);
                                if (!context.mounted) return;
                                if (v) {
                                  setState(() {
                                    _applySettingsToControllers(state.settings);
                                  });
                                  final msg = outcome.action == 'pulled'
                                      ? s.t(
                                          'ප්‍රධාන උපාංගයෙන් දත්ත Sync කරන ලදී!',
                                          'Synced database from Main Device!')
                                      : s.t(
                                          'මෙම උපාංගය ප්‍රධාන උපාංගය ලෙස Sync විය!',
                                          'Enabled as Main Device & synced!');
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(msg),
                                      backgroundColor: Colors.green.shade700,
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('$e'),
                                    backgroundColor: Colors.red.shade700,
                                  ),
                                );
                              }
                            },
                    ),
                    if (state.crossDeviceRoomInfo != null &&
                        state.crossDeviceRoomInfo!.linkedDevices.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final dev
                                in state.crossDeviceRoomInfo!.linkedDevices)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                avatar: Icon(
                                  dev.platform == 'windows'
                                      ? Icons.computer
                                      : Icons.phone_android,
                                  size: 14,
                                ),
                                label: Text(
                                  '${dev.platform.toUpperCase()}'
                                  '${dev.deviceId.length > 6 ? ' (${dev.deviceId.substring(0, 6)})' : ''}'
                                  '${dev.isMain ? ' ★' : ''}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: state.isSyncingCloud ||
                                    !settings.crossDeviceSyncEnabled
                                ? null
                                : () async {
                                    try {
                                      final outcome =
                                          await state.syncCrossDeviceNow();
                                      if (!context.mounted) return;
                                      if (outcome.action == 'pulled') {
                                        setState(() {
                                          _applySettingsToControllers(
                                              state.settings);
                                        });
                                      }
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            outcome.action == 'pulled'
                                                ? s.t('අනෙක් උපාංගයෙන් නව දත්ත ලබාගන්නා ලදී',
                                                    'Pulled latest database from other device')
                                                : s.t('දත්ත සාර්ථකව Sync විය',
                                                    'Cross-device database synced'),
                                          ),
                                          backgroundColor:
                                              Colors.green.shade700,
                                        ),
                                      );
                                    } catch (e) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text('$e'),
                                          backgroundColor: Colors.red.shade700,
                                        ),
                                      );
                                    }
                                  },
                            icon: const Icon(Icons.sync),
                            label: Text(s.syncDevicesNow),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: state.isSyncingCloud
                                ? null
                                : () async {
                                    final confirm = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: Text(s.setAsMainDevice),
                                        content: Text(
                                          s.t(
                                            'මෙම උපාංගය ප්‍රධාන උපාංගය (Main Device) ලෙස සකසා මෙහි දත්ත අනෙකුත් සම්බන්ධිත උපාංග වෙත Sync කරන්නද?',
                                            'Set this device as the Main Device and push its database as the primary source for all devices signed in with ${settings.signedInPhone}?',
                                          ),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, false),
                                            child: Text(s.cancel),
                                          ),
                                          FilledButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, true),
                                            child: Text(s.confirm),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirm != true) return;
                                    try {
                                      await state.setAsMainDevice();
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            s.t('මෙම උපාංගය ප්‍රධාන උපාංගය (Main Device) ලෙස සකසන ලදී!',
                                                'This device is now set as the Main Device!'),
                                          ),
                                          backgroundColor:
                                              Colors.green.shade700,
                                        ),
                                      );
                                    } catch (e) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text('$e'),
                                          backgroundColor: Colors.red.shade700,
                                        ),
                                      );
                                    }
                                  },
                            icon: const Icon(Icons.star_outline),
                            label: Text(s.setAsMainDevice),
                          ),
                        ),
                      ],
                    ),

                    const Divider(height: 24),

                    // Google Drive Cloud Backup & Restore
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.googleDriveTitle,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          s.driveBackupFolderInfo,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (settings.lastGoogleDriveBackupAt.isNotEmpty)
                          Text(
                            '${s.lastBackupLabel}: ${_formatIsoTimestamp(settings.lastGoogleDriveBackupAt)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: state.isSyncingCloud
                                ? null
                                : _backupToGoogleDrive,
                            icon: const Icon(Icons.add_to_drive),
                            label: Text(s.googleDriveBackupNow),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: state.isSyncingCloud
                                ? null
                                : _restoreFromGoogleDrive,
                            icon: const Icon(Icons.restore_page_outlined),
                            label: Text(s.googleDriveRestore),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _showCloudSetupInfoDialog,
                        icon: const Icon(Icons.help_outline, size: 18),
                        label: Text(s.cloudSetupInfo),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 12),

          // App Logs & Diagnostics
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor:
                    Theme.of(context).colorScheme.secondaryContainer,
                child: const Icon(Icons.article_outlined),
              ),
              title: Text(
                s.appLogsTitle,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(s.appLogsSubtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const LogsScreen()),
                );
              },
            ),
          ),

          const SizedBox(height: 12),

          // Clear Shop Sales History (Full Access Only + POS License Admin Authorization)
          if (!isFull)
            LockedFeatureCard(
              title: s.t('ආයතන අලෙවි ඉතිහාසය මැකීම (Clear Shop History)',
                  'Clear Shop Sales History'),
              icon: Icons.delete_sweep_outlined,
            )
          else
            Card(
            color: Colors.red.withValues(alpha: 0.05),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.delete_sweep_outlined,
                          color: Colors.red.shade700),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.t('ආයතන අලෙවි ඉතිහාසය මැකීම (Clear Shop History)',
                              'Clear Shop Sales History'),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      if (_checkingClearReq)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.t(
                      'සියලුම බිල්පත්, තොග සහ ගෙවීම් ඉතිහාසය මැකීමට POS License ඇප් අනුමැතිය අවශ්‍ය වේ.',
                      'Requires authorization from the POS License Admin app before clearing bills, stock batches, returns & payments.',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (_clearRequest != null && !_clearRequest!.isCompleted) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _clearRequest!.isApproved
                            ? Colors.green.withValues(alpha: 0.14)
                            : _clearRequest!.isRejected
                                ? Colors.red.withValues(alpha: 0.14)
                                : Colors.orange.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _clearRequest!.isApproved
                            ? s.t('තත්ත්වය: අනුමතයි — දැන් මකා දැමිය හැක!',
                                'Status: APPROVED — Ready to clear!')
                            : _clearRequest!.isRejected
                                ? s.t('තත්ත්වය: පරිපාලක විසින් ප්‍රතික්ෂේප කරන ලදී',
                                    'Status: Rejected by Admin')
                                : s.t('තත්ත්වය: POS License අනුමැතිය බලාපොරොත්තුවෙන්...',
                                    'Status: Pending POS License Admin approval...'),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                          color: _clearRequest!.isApproved
                              ? Colors.green.shade800
                              : _clearRequest!.isRejected
                                  ? Colors.red.shade800
                                  : Colors.orange.shade900,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_clearRequest != null && _clearRequest!.isApproved)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: Colors.red.shade700),
                          onPressed: _checkingClearReq
                              ? null
                              : _executeApprovedClearHistory,
                          icon: const Icon(Icons.delete_forever, size: 18),
                          label: Text(
                            s.t('ඉතිහාසය දැන් මකන්න', 'Clear History Now'),
                          ),
                        )
                      else
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red.shade700),
                          onPressed: _checkingClearReq
                              ? null
                              : _requestClearShopHistory,
                          icon: const Icon(Icons.lock_reset_outlined, size: 18),
                          label: Text(
                            s.t('මැකීමේ අනුමැතිය ඉල්ලන්න',
                                'Request Clear Approval'),
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: _checkingClearReq
                            ? null
                            : () => _refreshClearHistoryStatus(),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text(
                          s.t('අනුමැතිය පරීක්ෂා කරන්න', 'Check Approval'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.gavel_outlined),
              title: Text(s.userAgreementTitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const UserAgreementScreen(viewOnly: true),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              '${s.appTitle} • v1.2.2',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _ImageAssetPickerTile extends StatelessWidget {
  final String title;
  final String? imagePath;
  final String uploadLabel;
  final String removeLabel;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  const _ImageAssetPickerTile({
    required this.title,
    required this.imagePath,
    required this.uploadLabel,
    required this.removeLabel,
    required this.onPick,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final exists = imagePath != null && File(imagePath!).existsSync();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Row(
          children: [
            Container(
              width: 84,
              height: 60,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade300),
              ),
              clipBehavior: Clip.antiAlias,
              child: exists
                  ? Image.file(File(imagePath!), fit: BoxFit.contain)
                  : const Icon(Icons.image_outlined, color: Colors.grey),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: onPick,
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: Text(uploadLabel),
                  ),
                  if (exists)
                    TextButton.icon(
                      onPressed: onRemove,
                      icon: const Icon(Icons.delete_outline,
                          color: Colors.red, size: 18),
                      label: Text(
                        removeLabel,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
