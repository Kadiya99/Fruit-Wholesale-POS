import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../widgets/shop_logo_avatar.dart';

/// Mandatory User Agreement confirmation screen shown on first launch (v1.1.5).
class UserAgreementScreen extends StatefulWidget {
  final bool viewOnly;

  const UserAgreementScreen({super.key, this.viewOnly = false});

  @override
  State<UserAgreementScreen> createState() => _UserAgreementScreenState();
}

class _UserAgreementScreenState extends State<UserAgreementScreen> {
  bool _agreed = false;

  static const String _agreementText = '''
FRUIT WHOLESALE POS — END-USER LICENSE & SERVICE AGREEMENT

1. Acceptance of Terms
By installing or using Fruit Wholesale POS (Android or Windows Desktop Edition), you agree to these terms of use.

2. Software License & Plans
• Free Tier: Provides core POS billing, dashboard, vendor stock intake, single phone number profile, and offline JSON backups. Free Tier bills include the software branding footer ("Fruit Wholesale POS by Harshana — Contact +94750750651").
• Full Access: Unlocks advanced reporting, vendor settlements, custom themes & AMOLED mode, bank transfer payments, custom receipt footers, PIN App Lock, Firebase Cloud Sync, Cross-Device Sync, and Google Drive Backups via a device-bound license key.
• License keys are bound to each Device ID and may not be reverse-engineered, tampered with, or redistributed.

3. Data Ownership & Backups
• Your business records (sales, vendors, stocks, customer credit ledgers, and settlements) belong exclusively to you and are stored offline on your device by default.
• You are responsible for maintaining regular backups (Offline JSON, Google Drive, or Firebase Cloud Sync). The developer is not liable for data loss caused by device failure, accidental deletion, or unbacked-up uninstalls.

4. Cloud & Cross-Device Synchronization
• Optional Firebase Cloud Sync, Google Drive Backups, and Cross-Device Sync transmit your shop data solely to your configured cloud account/project so your linked devices stay synchronized.
• Only enable Cross-Device Sync on devices belonging to your business.

5. Disclaimer of Warranty
This software is provided "as is" for wholesale POS operations. Always verify financial totals, vendor settlements, and thermal printouts during daily operations.

Support & Licensing Contact: +94750750651
''';

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.userAgreementTitle),
        automaticallyImplyLeading: widget.viewOnly,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              label: Text(state.settings.language.name == 'si' ? 'EN' : 'සිං'),
              avatar: const Icon(Icons.translate, size: 16),
              onPressed: () => state.toggleLanguage(),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ShopLogoAvatar(
                    logoPath: state.settings.companyLogoPath,
                    size: 52,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.appTitle,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          s.t(
                            'ආරම්භ කිරීමට පෙර පරිශීලක ගිවිසුම කියවා එකඟ වන්න.',
                            'Please review and accept the User Agreement to continue.',
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Card(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: SelectableText(
                      _agreementText,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            height: 1.5,
                            fontSize: 13,
                          ),
                    ),
                  ),
                ),
              ),
              if (!widget.viewOnly) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _agreed,
                  onChanged: (v) => setState(() => _agreed = v == true),
                  title: Text(
                    s.t(
                      'මම ඉහත පරිශීලක ගිවිසුම කියවා ඊට එකඟ වෙමි.',
                      'I have read and agree to the User Agreement & Terms of Use.',
                    ),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _agreed
                      ? () async {
                          await state.acceptUserAgreement();
                        }
                      : null,
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text(s.acceptAndContinue),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
