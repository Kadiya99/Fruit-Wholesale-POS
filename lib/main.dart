import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart' hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;
import 'package:provider/provider.dart';

import 'providers/app_state.dart';
import 'screens/customers_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/phone_signin_screen.dart';
import 'screens/pos_billing_screen.dart';
import 'screens/pre_setup_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/user_agreement_screen.dart';
import 'screens/vendors_screen.dart';
import 'services/app_log_service.dart';
import 'services/app_update_service.dart';
import 'services/backup_service.dart';
import 'services/database_service.dart';
import 'widgets/shop_logo_avatar.dart';
import 'widgets/update_dialog.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AppLogService.instance.error(
      'FlutterError',
      details.exceptionAsString(),
      stackTrace: details.stack,
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogService.instance.error(
      'Uncaught',
      'Unhandled platform error',
      error: error,
      stackTrace: stack,
    );
    return false;
  };
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..initialize(),
      child: const FruitWholesalePosApp(),
    ),
  );
}

class FruitWholesalePosApp extends StatefulWidget {
  const FruitWholesalePosApp({super.key});

  @override
  State<FruitWholesalePosApp> createState() => _FruitWholesalePosAppState();
}

class _FruitWholesalePosAppState extends State<FruitWholesalePosApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.paused) {
      final appState = context.read<AppState>();
      if (appState.isFullAccess &&
          appState.settings.appLockEnabled &&
          appState.settings.lockOnBackground) {
        appState.lockApp();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final langCode = state.settings.language.name;

    final Widget home;
    if (state.isLoading) {
      home = const _SplashScreen();
    } else if (!state.settings.userAgreementAccepted) {
      home = const UserAgreementScreen();
    } else if (!state.isPhoneSignedIn) {
      home = const PhoneSignInScreen();
    } else if (!state.settings.setupCompleted) {
      home = const PreSetupScreen();
    } else if (state.isFullAccess && state.isLocked) {
      home = const LockScreen();
    } else {
      home = const _HomeShell();
    }

    final isFull = state.isFullAccess;
    final seedColor =
        isFull ? Color(state.settings.themeColorValue) : const Color(0xFF1B7F4B);
    final btnRadius = isFull
        ? state.settings.buttonRadius.toDouble().clamp(0.0, 28.0)
        : 10.0;
    final btnShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(btnRadius),
    );

    ThemeData buildAppTheme(Brightness brightness, {bool amoled = false}) {
      final baseScheme = ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: brightness,
      );
      if (brightness == Brightness.dark && amoled) {
        final amoledScheme = baseScheme.copyWith(
          surface: Colors.black,
          surfaceContainerLowest: Colors.black,
          surfaceContainerLow: const Color(0xFF070707),
          surfaceContainer: const Color(0xFF0C0C0C),
          surfaceContainerHigh: const Color(0xFF141414),
          surfaceContainerHighest: const Color(0xFF1C1C1C),
        );
        return ThemeData(
          useMaterial3: true,
          colorScheme: amoledScheme,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: Colors.black,
          canvasColor: Colors.black,
          appBarTheme: const AppBarTheme(
            backgroundColor: Colors.black,
            surfaceTintColor: Colors.transparent,
          ),
          drawerTheme: const DrawerThemeData(
            backgroundColor: Colors.black,
            surfaceTintColor: Colors.transparent,
          ),
          navigationBarTheme: const NavigationBarThemeData(
            backgroundColor: Colors.black,
            surfaceTintColor: Colors.transparent,
          ),
          dialogTheme: const DialogThemeData(
            backgroundColor: Color(0xFF0B0B0B),
            surfaceTintColor: Colors.transparent,
          ),
          cardTheme: CardThemeData(
            color: const Color(0xFF0A0A0A),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Color(0xFF222222), width: 1),
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(shape: btnShape),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(shape: btnShape),
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(shape: btnShape),
          ),
        );
      }
      return ThemeData(
        useMaterial3: true,
        colorScheme: baseScheme,
        brightness: brightness,
        cardTheme: CardThemeData(
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(shape: btnShape),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(shape: btnShape),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(shape: btnShape),
        ),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: state.strings.appTitle,
      locale: Locale(langCode),
      supportedLocales: const [
        Locale('si'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: (isFull && state.settings.darkMode)
          ? ThemeMode.dark
          : ThemeMode.light,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(
        Brightness.dark,
        amoled: isFull && state.settings.amoledMode,
      ),
      home: home,
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ShopLogoAvatar(
              logoPath: state.settings.companyLogoPath,
              size: 96,
            ),
            const SizedBox(height: 16),
            Text(
              state.settings.activeShopName(state.settings.language),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(state.strings.appTitle),
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}

class _HomeShell extends StatefulWidget {
  const _HomeShell();

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  int _currentIndex = 0;
  bool _checkedUpdateOnce = false;

  @override
  void initState() {
    super.initState();
    _scheduleAutoUpdateCheck();
  }

  Future<void> _scheduleAutoUpdateCheck() async {
    if (_checkedUpdateOnce) return;
    _checkedUpdateOnce = true;
    await Future<void>.delayed(const Duration(seconds: 2));
    final release = await AppUpdateService.checkLatestRelease(silent: true);
    if (!mounted || !AppUpdateService.isNewer(release)) return;
    await AppUpdateDialog.checkAndShow(context, preloadedRelease: release);
  }

  void _setTab(int index) {
    setState(() => _currentIndex = index);
  }

  Future<void> _confirmExitApp(BuildContext context) async {
    final s = context.read<AppState>().strings;
    bool backingUp = false;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          icon: const Icon(Icons.exit_to_app, size: 32),
          title: Text(s.t('ඇප් එකෙන් පිටවන්නද?', 'Exit Fruit Wholesale POS?')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.t(
                  'පිටවීමට පෙර ඔබේ වෙළඳසැල් දත්ත Backup කිරීමට කැමතිද?',
                  'Would you like to back up your shop data before exiting?',
                ),
              ),
              if (backingUp) ...[
                const SizedBox(height: 14),
                const LinearProgressIndicator(),
                const SizedBox(height: 6),
                Text(
                  s.t('Backup සකසමින් පවතී...', 'Creating backup file...'),
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: backingUp ? null : () => Navigator.pop(ctx, 'cancel'),
              child: Text(s.cancel),
            ),
            FilledButton.tonalIcon(
              onPressed: backingUp
                  ? null
                  : () async {
                      setDlg(() => backingUp = true);
                      try {
                        await BackupService(DatabaseService.instance)
                            .exportAndShareBackup();
                        if (ctx.mounted) Navigator.pop(ctx, 'backup_exit');
                      } catch (e) {
                        setDlg(() => backingUp = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${s.t("Backup අසාර්ථකයි", "Backup failed")}: $e',
                              ),
                              backgroundColor: Colors.red.shade700,
                            ),
                          );
                        }
                      }
                    },
              icon: const Icon(Icons.backup_outlined, size: 18),
              label: Text(
                s.t('Backup කර පිටවන්න', 'Backup Before Exit'),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Theme.of(ctx).colorScheme.onError,
              ),
              onPressed: backingUp ? null : () => Navigator.pop(ctx, 'exit'),
              child: Text(s.t('පිටවන්න', 'Exit')),
            ),
          ],
        ),
      ),
    );
    if (choice == 'exit' || choice == 'backup_exit') {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final isFree = state.isFreeTier;
    final pages = [
      DashboardScreen(onNavigateTab: _setTab),
      const PosBillingScreen(),
      const VendorsScreen(),
      const CustomersScreen(),
      const ReportsScreen(),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_currentIndex != 0) {
          _setTab(0);
          return;
        }
        await _confirmExitApp(context);
      },
      child: Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _setTab,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard),
            label: s.navDashboard,
          ),
          NavigationDestination(
            icon: const Icon(Icons.point_of_sale_outlined),
            selectedIcon: const Icon(Icons.point_of_sale),
            label: s.navPos,
          ),
          NavigationDestination(
            icon: const Icon(Icons.local_shipping_outlined),
            selectedIcon: const Icon(Icons.local_shipping),
            label: s.navVendors,
          ),
          NavigationDestination(
            icon: const Icon(Icons.people_outline),
            selectedIcon: const Icon(Icons.people),
            label: s.navCustomers,
          ),
          NavigationDestination(
            icon: Icon(isFree ? Icons.lock_outline : Icons.analytics_outlined),
            selectedIcon: Icon(isFree ? Icons.lock : Icons.analytics),
            label: s.navReports,
          ),
        ],
      ),
      ),
    );
  }
}
