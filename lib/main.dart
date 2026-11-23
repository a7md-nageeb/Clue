import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'core/auth/auth_service.dart';
import 'core/auth/guest_provider.dart';
import 'core/constants/supabase_constants.dart';
import 'core/sync/sync_service.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_buttons.dart';
import 'core/widgets/brand_splash.dart';
import 'core/widgets/custom_toast.dart';
import 'features/auth/views/auth_screen.dart';
import 'features/items/views/home_screen.dart';
import 'features/items/providers/item_providers.dart';
import 'features/settings/providers/settings_provider.dart';
import 'core/widgets/widget_updater.dart';
import 'core/platform/menubar_sync_listener.dart';

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final warmLaunch = args.contains('warm');

  // Initialize Supabase. It uses placeholder credentials of valid format
  // which lets the client initialize and run locally.
  await Supabase.initialize(
    url: SupabaseConstants.url,
    publishableKey: SupabaseConstants.anonKey,
    debug: false,
  );

  // Initialize SharedPreferences
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MyApp(warmLaunch: warmLaunch),
    ),
  );
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key, this.warmLaunch = false});

  final bool warmLaunch;

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    // Keep widget updater listener active
    ref.watch(widgetUpdaterProvider);

    // Eagerly initialize system preference providers
    ref.watch(startAtStartupProvider);
    ref.watch(menuBarOnlyProvider);

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Clue',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ref.watch(themeModeProvider),
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final content = AnnotatedRegion<SystemUiOverlayStyle>(
          value:
              (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                  .copyWith(
                    statusBarColor: Colors.transparent,
                    statusBarIconBrightness: isDark
                        ? Brightness.light
                        : Brightness.dark,
                    statusBarBrightness: isDark
                        ? Brightness.dark
                        : Brightness.light,
                    systemNavigationBarColor: isDark
                        ? AppTheme.darkBackground
                        : AppTheme.lightBackground,
                    systemNavigationBarIconBrightness: isDark
                        ? Brightness.light
                        : Brightness.dark,
                  ),
          child: BrandSplashHost(
            showOnLaunch: !widget.warmLaunch,
            child: AppLockGate(
              onAccountChanged: () {
                CustomToast.dismiss();
                _navigatorKey.currentState?.popUntil((route) => route.isFirst);
              },
              child: SharedLinkListener(child: child!),
            ),
          ),
        );

        // Keep native MainMenu.xib menus (File/Edit/View/Window/Help) on macOS.
        if (Platform.isMacOS) {
          return MenuBarSyncListener(child: content);
        }

        // PlatformProvidedMenuItem (about/hide/quit) is desktop-only.
        if (Platform.isWindows || Platform.isLinux) {
          return PlatformMenuBar(
            menus: [
              PlatformMenu(
                label: 'Clue',
                menus: [
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.about,
                  ),
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.hide,
                  ),
                  const PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.quit,
                  ),
                ],
              ),
            ],
            child: content,
          );
        }

        return content;
      },
      home: const NavigationWrapper(),
    );
  }
}

// Cover the whole navigator so an open editor or dialog is also protected.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child, this.onAccountChanged});

  final Widget child;
  final VoidCallback? onAccountChanged;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> {
  late final AppLifecycleListener _lifecycleListener;
  AppLifecycleState? _lifecycle;
  bool _unlocked = false;
  bool _authenticating = false;
  int _sessionGeneration = 0;

  bool get _isDesktop =>
      Platform.isMacOS || Platform.isLinux || Platform.isWindows;

  @override
  void initState() {
    super.initState();
    _lifecycle = WidgetsBinding.instance.lifecycleState;
    _lifecycleListener = AppLifecycleListener(onStateChange: _onLifecycle);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(biometricsEnabledProvider)) {
        unawaited(_authenticate());
      }
    });
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  void _onLifecycle(AppLifecycleState state) {
    final backgrounded =
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
    final desktopLostFocus =
        _isDesktop && state == AppLifecycleState.inactive && !_authenticating;
    setState(() {
      _lifecycle = state;
      if (backgrounded || desktopLostFocus) {
        _unlocked = false;
        _sessionGeneration++;
      }
    });
  }

  Future<void> _authenticate() async {
    if (_authenticating || _lifecycle != AppLifecycleState.resumed) return;
    final generation = _sessionGeneration;
    setState(() => _authenticating = true);
    final success = await ref
        .read(biometricsEnabledProvider.notifier)
        .authenticateApp();
    if (!mounted) return;

    setState(() {
      _authenticating = false;
      _unlocked = success && generation == _sessionGeneration;
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(biometricsEnabledProvider);
    ref.listen(biometricsEnabledProvider, (previous, next) {
      // Enabling App Lock in Settings already verified the current user.
      setState(() {
        _sessionGeneration++;
        _unlocked = next && _lifecycle == AppLifecycleState.resumed;
      });
    });
    ref.listen(currentUserProvider.select((user) => user?.id), (
      previous,
      next,
    ) {
      if (previous == next) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onAccountChanged?.call();
      });
      if (!enabled) return;
      setState(() {
        _sessionGeneration++;
        _unlocked = false;
      });
    });

    final foreground = _lifecycle == AppLifecycleState.resumed;
    final blocked = enabled && (!_unlocked || !foreground);
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: blocked,
          child: ExcludeFocus(
            excluding: blocked,
            child: TickerMode(enabled: !blocked, child: widget.child),
          ),
        ),
        if (blocked)
          Material(
            color: AppTheme.lightBackground,
            child: foreground && !_authenticating
                ? SafeArea(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.lock_rounded, size: 64),
                            const SizedBox(height: 16),
                            Text(
                              'Clue is locked',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 24),
                            PrimaryButton(
                              onTap: _authenticate,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 14,
                              ),
                              child: const Text('Unlock Clue'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : null,
          ),
      ],
    );
  }
}

// Route between AuthScreen and HomeScreen as the account changes.
class NavigationWrapper extends ConsumerWidget {
  const NavigationWrapper({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final isGuestMode = ref.watch(guestModeProvider);

    ref.watch(syncServiceProvider);

    if (user != null || isGuestMode) {
      return const HomeScreen();
    }

    return const AuthScreen();
  }
}

// Global listener wrapper widget for receiving sharing intents
class SharedLinkListener extends ConsumerStatefulWidget {
  final Widget child;
  const SharedLinkListener({super.key, required this.child});

  @override
  ConsumerState<SharedLinkListener> createState() => _SharedLinkListenerState();
}

class _SharedLinkListenerState extends ConsumerState<SharedLinkListener> {
  StreamSubscription? _intentSub;

  @override
  void initState() {
    super.initState();
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.iOS &&
            defaultTargetPlatform != TargetPlatform.android)) {
      return;
    }

    final sharing = ReceiveSharingIntent.instance;
    _intentSub = sharing.getMediaStream().listen(
      _handleSharedMedia,
      onError: (Object _) => debugPrint('Could not receive shared content.'),
    );
    unawaited(
      sharing.getInitialMedia().then(_handleSharedMedia).catchError((Object _) {
        debugPrint('Could not read initial shared content.');
      }),
    );
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    super.dispose();
  }

  void _handleSharedMedia(List<SharedMediaFile> value) {
    if (!mounted ||
        value.isEmpty ||
        ref.read(deviceSignOutInProgressProvider)) {
      return;
    }
    final sharedText = value.first.path;
    if (sharedText.isNotEmpty) {
      debugPrint('Shared content received.');
      ref.read(pendingSharedLinkProvider.notifier).setLink(sharedText);
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
