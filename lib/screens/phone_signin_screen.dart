import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../providers/app_state.dart';
import '../services/firebase_license_service.dart';
import '../services/license_service.dart';
import '../widgets/shop_logo_avatar.dart';

class PhoneSignInScreen extends StatefulWidget {
  final bool openedFromSettings;

  const PhoneSignInScreen({
    super.key,
    this.openedFromSettings = false,
  });

  @override
  State<PhoneSignInScreen> createState() => _PhoneSignInScreenState();
}

class _PhoneSignInScreenState extends State<PhoneSignInScreen> {
  final _phoneCtrl = TextEditingController();
  final _licenseCtrl = TextEditingController();
  String? _errorText;
  String? _infoText;
  bool _submitting = false;
  bool _checkingCloud = false;
  bool _initialized = false;

  static final _dateFmt = DateFormat('yyyy-MM-dd');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final state = context.read<AppState>();
      _phoneCtrl.text = state.settings.signedInPhone;
      if (state.settings.licenseKey.isNotEmpty) {
        _licenseCtrl.text = state.settings.licenseKey;
      }
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _licenseCtrl.dispose();
    super.dispose();
  }

  Future<void> _copyDeviceId(String deviceId) async {
    final s = context.read<AppState>().strings;
    await Clipboard.setData(ClipboardData(text: deviceId));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(s.deviceIdCopied),
        backgroundColor: Colors.green.shade700,
      ),
    );
  }

  Future<void> _sendSms() async {
    final state = context.read<AppState>();
    final opened = await state.openLicenseRequestSms();
    if (!opened && mounted) {
      await _copyDeviceId(state.deviceId);
    }
  }

  /// Checks Firebase `pos_licenses/{deviceId}` on demand.
  /// If an issued key is found, automatically fills it in and enters Full Access immediately.
  Future<void> _checkMyLicenseInFirebase() async {
    final state = context.read<AppState>();
    final s = state.strings;

    setState(() {
      _checkingCloud = true;
      _errorText = null;
      _infoText = s.checkingLicenseFirebase;
    });

    try {
      final cloud = await FirebaseLicenseService.fetchLicenseForDevice(
        deviceId: state.deviceId,
      );
      if (!mounted) return;

      if (cloud != null && cloud.isRevoked) {
        await state.revokeLocalLicense();
        if (!mounted) return;
        setState(() {
          _licenseCtrl.clear();
          _checkingCloud = false;
          _infoText = null;
          _errorText = s.t(
            'ඔබගේ බලපත්‍ර සැලසුම පරිපාලක විසින් ඉවත් කර ඇත.',
            'Your license plan has been removed by admin. Contact +94750750651 to renew.',
          );
        });
        return;
      }

      if (cloud != null && cloud.licenseKey.trim().isNotEmpty) {
        final rawKey = cloud.licenseKey.trim().toUpperCase();
        final check = LicenseService.verifyLicenseKey(
          deviceId: state.deviceId,
          licenseKey: rawKey,
        );

        setState(() {
          _licenseCtrl.text = check.normalizedKey ?? rawKey;
          if (_phoneCtrl.text.trim().isEmpty && cloud.phone.trim().isNotEmpty) {
            _phoneCtrl.text = cloud.phone.trim();
          }
        });

        if (check.isFullAccess) {
          final effectivePhone = _phoneCtrl.text.trim().length >= 7
              ? _phoneCtrl.text.trim()
              : (cloud.phone.trim().isNotEmpty
                  ? cloud.phone.trim()
                  : (state.settings.signedInPhone.isNotEmpty
                      ? state.settings.signedInPhone
                      : '077 000 0000'));

          await state.completePhoneSignIn(
            phone: effectivePhone,
            licenseKey: check.normalizedKey ?? rawKey,
          );
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                s.t(
                  'Firebase වෙතින් බලපත්‍රය ස්වයංක්‍රීයව ලැබුණි! Full Access සක්‍රීයයි.',
                  'License found in Firebase! Full Access unlocked.',
                ),
              ),
              backgroundColor: Colors.green.shade700,
            ),
          );
          setState(() {
            _checkingCloud = false;
            _infoText = null;
          });
          if (widget.openedFromSettings && mounted) {
            Navigator.of(context).pop();
          }
          return;
        }

        setState(() {
          _checkingCloud = false;
          _infoText = null;
          _errorText =
              check.isExpired ? s.expiredLicenseKey : s.invalidLicenseKey;
        });
        return;
      }

      // If no license issued yet and user typed a phone, register/refresh their pending request
      final typedPhone = _phoneCtrl.text.trim();
      if (typedPhone.length >= 7) {
        await FirebaseLicenseService.upsertLicenseRecord(
          deviceId: state.deviceId,
          phone: typedPhone,
          licenseKey: '',
        );
      }

      if (!mounted) return;
      setState(() {
        _checkingCloud = false;
        _infoText = s.noCloudLicenseYet;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checkingCloud = false;
        _infoText = null;
        _errorText = '$e';
      });
    }
  }

  Future<void> _handleContinue() async {
    final state = context.read<AppState>();
    final s = state.strings;

    final phone = _phoneCtrl.text.trim();
    final key = _licenseCtrl.text.trim();

    if (phone.length < 7) {
      setState(() => _errorText = s.enterValidPhone);
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
      _infoText = null;
    });

    try {
      final result = await state.completePhoneSignIn(
        phone: phone,
        licenseKey: key,
      );

      if (!mounted) return;

      if (key.isNotEmpty && !result.isFullAccess) {
        setState(() {
          _submitting = false;
          _errorText = result.isExpired
              ? s.expiredLicenseKey
              : s.invalidLicenseKey;
        });
        return;
      }

      if (result.isFullAccess) {
        final msg = key.isEmpty
            ? (result.daysRemaining <= 7
                ? s.t(
                    'දින 7ක නොමිලේ අත්හදා බැලීම (7-Day Free Trial) ස්වයංක්‍රීයව සක්‍රීය විය!',
                    '7-Day Free Trial activated automatically! Enjoy Full Access.',
                  )
                : s.t(
                    'Firebase වෙතින් බලපත්‍රය ස්වයංක්‍රීයව තහවුරු විය! Full Access සක්‍රීයයි.',
                    'License verified automatically from Firebase! Full Access unlocked.',
                  ))
            : s.fullAccessUnlocked;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: Colors.green.shade700,
          ),
        );
      }

      setState(() => _submitting = false);
      if (widget.openedFromSettings && mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final settings = state.settings;
    final deviceId = state.deviceId;
    final license = state.licenseResult;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.phoneSignInTitle),
        automaticallyImplyLeading: widget.openedFromSettings,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ActionChip(
              label: Text(settings.language == AppLanguage.si ? 'EN' : 'සිං'),
              avatar: const Icon(Icons.translate, size: 16),
              onPressed: () => state.toggleLanguage(),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Branding Header
                Column(
                  children: [
                    ShopLogoAvatar(
                      logoPath: settings.companyLogoPath,
                      size: 72,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.appTitle,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.phoneSignInSubtitle,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Current License Status Banner (when opened from settings or already licensed/expired)
                if (widget.openedFromSettings ||
                    license.isFullAccess ||
                    license.isExpired) ...[
                  Card(
                    color: license.isFullAccess
                        ? Colors.green.withValues(alpha: 0.12)
                        : license.isExpired
                            ? Colors.red.withValues(alpha: 0.12)
                            : Colors.amber.withValues(alpha: 0.12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            license.isFullAccess
                                ? Icons.verified_outlined
                                : license.isExpired
                                    ? Icons.error_outline
                                    : Icons.info_outline,
                            color: license.isFullAccess
                                ? Colors.green.shade800
                                : license.isExpired
                                    ? Colors.red.shade700
                                    : Colors.amber.shade900,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  license.isFullAccess
                                      ? s.fullAccessMode
                                      : license.isExpired
                                          ? s.licenseExpiredBadge
                                          : s.freeTierMode,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (license.expiryDate != null)
                                  Text(
                                    '${s.validUntil}: ${_dateFmt.format(license.expiryDate!)}${license.isFullAccess ? ' (${license.daysRemaining} ${s.daysRemaining})' : ''}',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Unique Device ID & SMS Instructions Card
                Card(
                  color: colorScheme.primaryContainer.withValues(alpha: 0.45),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.perm_device_information,
                                color: colorScheme.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.deviceIdLabel,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: colorScheme.outlineVariant,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: SelectableText(
                                  deviceId.isNotEmpty ? deviceId : '...',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: deviceId.isEmpty
                                    ? null
                                    : () => _copyDeviceId(deviceId),
                                icon: const Icon(Icons.copy, size: 16),
                                label: Text(s.copyDeviceId),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          s.smsInstructionsTitle,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          s.smsInstructionsBody,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: deviceId.isEmpty ? null : _sendSms,
                          icon: const Icon(Icons.sms_outlined),
                          label: Text(
                            '${s.sendSmsNow} (${LicenseService.licenseSmsNumber})',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                // Phone Number + License Key Form Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            labelText: s.yourPhoneNumber,
                            hintText: '07X XXX XXXX',
                            prefixIcon: const Icon(Icons.phone_outlined),
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) {
                            if (_errorText != null || _infoText != null) {
                              setState(() {
                                _errorText = null;
                                _infoText = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _licenseCtrl,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(
                            labelText: s.licenseKeyLabel,
                            hintText: s.licenseKeyHint,
                            prefixIcon: const Icon(Icons.vpn_key_outlined),
                            suffixIcon: _licenseCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear),
                                    onPressed: () {
                                      setState(() {
                                        _licenseCtrl.clear();
                                        _errorText = null;
                                      });
                                    },
                                  )
                                : IconButton(
                                    tooltip: s.t('අලවන්න', 'Paste'),
                                    icon: const Icon(Icons.paste_outlined),
                                    onPressed: () async {
                                      final data = await Clipboard.getData(
                                          Clipboard.kTextPlain);
                                      if (data?.text != null && mounted) {
                                        setState(() {
                                          _licenseCtrl.text =
                                              data!.text!.trim().toUpperCase();
                                          _errorText = null;
                                        });
                                      }
                                    },
                                  ),
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) {
                            setState(() => _errorText = null);
                          },
                        ),
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          onPressed: (_submitting || _checkingCloud)
                              ? null
                              : _checkMyLicenseInFirebase,
                          icon: _checkingCloud
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.cloud_sync_outlined),
                          label: Text(
                            _checkingCloud
                                ? s.checkingLicenseFirebase
                                : s.checkMyLicenseFirebase,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.t(
                            'බලපත්‍ර යතුර හිස්ව තබා Continue එබීමෙන් Firebase හි ඇති ඔබේ බලපත්‍රය ස්වයංක්‍රීයව පරීක්ෂා වේ (නොමැති නම් Free Tier වෙත පිවිසේ).',
                            'Leave License Key empty and tap Continue to auto-check your saved Firebase license (or continue in Free Tier).',
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (_infoText != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.blue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.blue.shade300),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.info_outline,
                                    color: Colors.blue.shade700),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _infoText!,
                                    style: TextStyle(
                                      color: Colors.blue.shade900,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (_errorText != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.red.shade400),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.error_outline,
                                    color: Colors.red.shade700),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorText!,
                                    style: TextStyle(
                                      color: Colors.red.shade800,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _submitting ? null : _handleContinue,
                          icon: _submitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.arrow_forward),
                          label: Text(s.continueBtn),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),
                Center(
                  child: Text(
                    '${s.appTitle} • v1.1.4_patch_02',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
