import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../widgets/shop_logo_avatar.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _entered = '';
  bool _error = false;

  void _onDigit(String digit) {
    final state = context.read<AppState>();
    if (state.pinLockoutRemainingSeconds > 0) {
      setState(() {
        _error = true;
        _entered = '';
      });
      return;
    }
    if (_entered.length >= 4) return;
    setState(() {
      _entered += digit;
      _error = false;
    });
    if (_entered.length == 4) {
      final ok = state.verifyPin(_entered);
      if (!ok) {
        setState(() {
          _error = true;
          _entered = '';
        });
      }
    }
  }

  void _onBackspace() {
    if (_entered.isEmpty) return;
    setState(() {
      _entered = _entered.substring(0, _entered.length - 1);
      _error = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ShopLogoAvatar(
                    logoPath: state.settings.companyLogoPath,
                    size: 72,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    state.settings.activeShopName(state.settings.language),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.enterPin,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(4, (i) {
                      final filled = i < _entered.length;
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: filled ? primary : Colors.transparent,
                          border: Border.all(
                            color: _error ? Colors.red : primary,
                            width: 2,
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 24,
                    child: state.pinLockoutRemainingSeconds > 0
                        ? Text(
                            s.t(
                              'වැරදි උත්සාහයන් වැඩියි. තත්පර ${state.pinLockoutRemainingSeconds}කින් නැවත උත්සාහ කරන්න.',
                              'Too many attempts. Wait ${state.pinLockoutRemainingSeconds}s.',
                            ),
                            style: TextStyle(
                              color: Colors.red.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        : (_error
                            ? Text(
                                s.wrongPin,
                                style: TextStyle(
                                  color: Colors.red.shade700,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            : null),
                  ),
                  const SizedBox(height: 16),
                  _buildPinPad(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPinPad() {
    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['', '0', 'del'],
    ];

    return Column(
      children: rows.map((row) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: row.map((key) {
              if (key.isEmpty) {
                return const SizedBox(width: 72, height: 64);
              }
              if (key == 'del') {
                return SizedBox(
                  width: 72,
                  height: 64,
                  child: IconButton.filledTonal(
                    onPressed: _onBackspace,
                    icon: const Icon(Icons.backspace_outlined),
                  ),
                );
              }
              return SizedBox(
                width: 72,
                height: 64,
                child: FilledButton.tonal(
                  onPressed: () => _onDigit(key),
                  style: FilledButton.styleFrom(
                    shape: const CircleBorder(),
                    textStyle: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  child: Text(key),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }
}

/// Reusable dialog to create or change a 4-digit PIN.
Future<String?> showPinSetupDialog(BuildContext context) async {
  final s = context.read<AppState>().strings;
  final pinCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  String? err;

  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => AlertDialog(
        title: Text(s.setPin),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: pinCtrl,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 4,
              decoration: InputDecoration(
                labelText: s.setPin,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: confirmCtrl,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 4,
              decoration: InputDecoration(
                labelText: s.confirmPin,
                border: const OutlineInputBorder(),
              ),
            ),
            if (err != null) ...[
              const SizedBox(height: 8),
              Text(
                err!,
                style: TextStyle(
                  color: Colors.red.shade700,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () {
              final p1 = pinCtrl.text.trim();
              final p2 = confirmCtrl.text.trim();
              if (p1.length != 4 || int.tryParse(p1) == null) {
                setModalState(() => err = s.t(
                    'ඉලක්කම් 4ක PIN අංකයක් ඇතුළත් කරන්න',
                    'Enter a valid 4-digit numeric PIN'));
                return;
              }
              if (p1 != p2) {
                setModalState(() => err = s.pinMismatch);
                return;
              }
              Navigator.pop(ctx, p1);
            },
            child: Text(s.save),
          ),
        ],
      ),
    ),
  );
}
