import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../screens/phone_signin_screen.dart';

/// Opens a dialog prompting a Free Tier user to activate a Full Access license.
Future<void> showFullAccessRequiredDialog(
  BuildContext context, {
  String? featureName,
}) async {
  final state = context.read<AppState>();
  final s = state.strings;

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(
        Icons.workspace_premium_outlined,
        size: 40,
        color: Colors.amber.shade800,
      ),
      title: Text(
        featureName != null
            ? '${s.fullAccessRequiredTitle}\n$featureName'
            : s.fullAccessRequiredTitle,
        textAlign: TextAlign.center,
      ),
      content: Text(
        s.fullAccessRequiredDesc,
        textAlign: TextAlign.center,
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(s.close),
        ),
        FilledButton.icon(
          onPressed: () {
            Navigator.pop(ctx);
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const PhoneSignInScreen(openedFromSettings: true),
              ),
            );
          },
          icon: const Icon(Icons.vpn_key_outlined),
          label: Text(s.upgradeNow),
        ),
      ],
    ),
  );
}

/// Full-page or section placeholder shown when a Full Access feature is locked
/// in Free Tier mode.
class FullAccessLockedView extends StatelessWidget {
  final String featureTitle;
  final IconData icon;

  const FullAccessLockedView({
    super.key,
    required this.featureTitle,
    this.icon = Icons.lock_outline,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>().strings;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: Colors.amber.withValues(alpha: 0.18),
                    child: Icon(icon, size: 32, color: Colors.amber.shade800),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    featureTitle,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Chip(
                    avatar: Icon(
                      Icons.workspace_premium,
                      size: 16,
                      color: Colors.amber.shade900,
                    ),
                    label: Text(s.fullAccessMode),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.fullAccessRequiredDesc,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              const PhoneSignInScreen(openedFromSettings: true),
                        ),
                      );
                    },
                    icon: const Icon(Icons.vpn_key_outlined),
                    label: Text(s.upgradeNow),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact locked card used inside Settings or POS for locked Full Access features.
class LockedFeatureCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;

  const LockedFeatureCard({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = Icons.lock_outline,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>().strings;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.amber.withValues(alpha: 0.16),
          child: Icon(icon, color: Colors.amber.shade900),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock, size: 12, color: Colors.amber.shade900),
                  const SizedBox(width: 3),
                  Text(
                    s.fullAccessMode,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.amber.shade900,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        subtitle: Text(subtitle ?? s.fullAccessRequiredDesc),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showFullAccessRequiredDialog(context, featureName: title),
      ),
    );
  }
}
