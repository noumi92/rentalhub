import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'features/notifications/data/services/announcement_push_handler.dart';
import 'features/notifications/data/services/local_notification_service.dart';
import 'features/notifications/data/services/push_token_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'firebase_options.dart';
import 'core/data/firestore_persistence.dart';
import 'core/data/sync_engine.dart';
import 'core/data/sync_status_cubit.dart';
import 'core/di/injection_container.dart';
import 'core/network/connectivity_service.dart';
import 'core/platform/app_platform.dart';
import 'core/routing/app_router.dart';
import 'core/services/login_hero_cache_service.dart';
import 'core/settings/app_settings_cubit.dart';
import 'core/theme/app_theme.dart';
import 'l10n/app_localizations.dart';

void main() async {
  WidgetsBinding widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);
  // Phase D (D2): edge-to-edge — the app draws behind the status and
  // navigation bars. The bars themselves are styled per theme by the
  // AnnotatedRegion around MaterialApp.router below (never a
  // setSystemUIOverlayStyle side effect inside build); every screen
  // insets its own content with SafeArea.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    // Audit SH-C1 (Critical): a failed Firebase init used to be
    // logged and boot continued — and with no FirebaseAuth the app
    // silently degraded to demo auth (any credentials signed in as
    // a fake user). Fail visibly instead: dismiss the native splash
    // and show a boot-failure screen; the app never boots into a
    // state where auth can be faked.
    debugPrint('Firebase initialization failed: $e');
    FlutterNativeSplash.remove();
    runApp(const _FirebaseInitFailedApp());
    return;
  }
  // Phase B (B1): pin the Firestore offline baseline before anything
  // touches Firestore — persistence on, 100 MB cache.
  FirestorePersistence.configure();
  await initDependencies();
  // Phase B (B2): start listening for reconnects — the sync engine
  // drains the offline queue on every offline → online transition —
  // and drain once at launch for entries left over from a previous
  // session (e.g. the app was killed while offline).
  // Drain-on-enqueue (2026-12-03): a new entry also drains while
  // already online — before this, an upload that failed for a
  // server reason while online sat queued with the banner stuck on
  // "N changes pending sync" until a restart or connectivity
  // toggle, because nothing re-triggered a drain.
  final syncEngine = sl<SyncEngine>();
  final connectivity = sl<ConnectivityService>();
  syncEngine.startAutoSync(connectivity);
  syncEngine.startDrainOnEnqueue(connectivity);
  await connectivity.start();
  // Phase B (B5): the visible sync state starts listening too.
  unawaited(sl<SyncStatusCubit>().start());
  if (connectivity.isOnline) {
    unawaited(syncEngine.drain());
  }
  unawaited(LoginHeroCacheService.instance.warmAndRefresh());
  // Phase E (E3) + Option 1: FCM token/topic registration, foreground OS
  // heads-up banners, and deep-link tap routing for announcements & bookings.
  PushTokenService.startRefreshListener();
  await PushTokenService.registerToken();
  await LocalNotificationService.start();
  AnnouncementPushHandler.start();

  void navigatePushLink(PushDeepLink link) {
    final route = link.resolveRoute();
    if (route == null) return;
    try {
      AppRouter.router.go(route);
    } catch (e) {
      debugPrint('Push deep-link navigation failed: $e');
    }
  }

  AnnouncementPushHandler.deepLinkOpened.listen(navigatePushLink);
  LocalNotificationService.deepLinkOpened.listen(navigatePushLink);
  runApp(const RentalHubApp());
  // Web admin panel: there is no SplashView to dismiss the native
  // splash, so remove it once the first frame renders. Mobile keeps
  // SplashView, which removes it itself.
  if (AppPlatform.isWeb) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FlutterNativeSplash.remove();
    });
  }
}

/// Audit SH-C1: the visible boot failure when Firebase cannot
/// initialise. A minimal app (own delegates, so the message is
/// localised) with no DI, no router and no auth — the user sees that
/// the app could not start instead of a silently degraded app.
class _FirebaseInitFailedApp extends StatelessWidget {
  const _FirebaseInitFailedApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RentalHub Pakistan',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) {
          final l10n = AppLocalizations.of(context);
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.cloud_off_rounded,
                        size: 56,
                        color: AppColors.accentDanger,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n?.appStartFailed ??
                            'RentalHub couldn\'t start. Please restart the app and try again.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class RentalHubApp extends StatelessWidget {
  const RentalHubApp({super.key});
  @override
  Widget build(BuildContext context) {
    // Phase B (G3): the locale and theme come from the settings
    // cubit now — the old build hardcoded ThemeMode.light and had
    // no locale at all.
    return BlocBuilder<AppSettingsCubit, AppSettingsState>(
      bloc: sl<AppSettingsCubit>(),
      builder: (context, settings) {
        // Phase D (D2): the system bars follow the theme — light icons
        // on the dark header / dark scaffold, dark icons on the light
        // one. The region wins over MaterialApp's own default overlay
        // style; transparent bars keep the edge-to-edge draw.
        final isDark = settings.themeMode == ThemeMode.dark ||
            (settings.themeMode == ThemeMode.system &&
                MediaQuery.platformBrightnessOf(context) == Brightness.dark);
        final overlayStyle = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
        );
        // Phase B (B5): the sync-status cubit is provided app-wide
        // so every screen can show the offline banner / sync chips.
        return BlocProvider<SyncStatusCubit>.value(
          value: sl<SyncStatusCubit>(),
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlayStyle,
            child: MaterialApp.router(
          title: 'RentalHub Pakistan',
          debugShowCheckedModeBanner: false,
          // Phase A (A1): the font family follows the locale — Inter for
          // Latin, Noto Nastaliq Urdu for Urdu — so Urdu text never renders
          // in the default Material font.
          theme: AppTheme.lightThemeFor(
            fontFamily: AppTheme.fontFamilyFor(settings.locale),
          ),
          darkTheme: AppTheme.darkThemeFor(
            fontFamily: AppTheme.fontFamilyFor(settings.locale),
          ),
          themeMode: settings.themeMode,
          locale: settings.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routerConfig: AppRouter.router,
            ),
          ),
        );
      },
    );
  }
}
