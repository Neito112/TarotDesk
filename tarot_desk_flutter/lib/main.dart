import 'dart:async';

import 'package:flutter/material.dart'; import 'presentation/widgets/smoke_particle_effect.dart';
import 'package:provider/provider.dart';
import 'core/tarot_router.dart';
import 'presentation/widgets/update_prompt_host.dart';
import 'presentation/widgets/curious_stage.dart'; 
import 'logic/auth_provider.dart';
import 'logic/deck_provider.dart';
import 'logic/reading_provider.dart';
import 'logic/settings_provider.dart';
import 'core/translation_service.dart';
import 'data/datasources/cloud_sync_service.dart';
import 'data/datasources/database_helper.dart';
import 'data/datasources/tarotdesk_api_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Khởi tạo DB (bao gồm cả web init bên trong DatabaseHelper)
  unawaited(DatabaseHelper.instance.database.then((_) {}, onError: (_) {})); // Warm up SQLite without blocking the first frame; every DB call site already awaits the same cached future.
  runApp(const TarotDeskApp());
}

/// Router đầy đủ của app (§19) — một instance duy nhất, giữ stack
/// trang theo URL để nút Forward của trình duyệt / chuột gaming
/// chạy được (xem tarot_router.dart).
final TarotDeskRouterDelegate _routerDelegate =
    TarotDeskRouterDelegate();
final TarotDeskRouteParser _routeParser = TarotDeskRouteParser();

class TarotDeskApp extends StatelessWidget {
  static bool _precached = false;
  const TarotDeskApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Settings first: AuthProvider's create reads it (via the
        // create context) to wire the automatic login/reload sync
        // with the active language for the sync's translation
        // warm-up.
        ChangeNotifierProvider(create: (_) => SettingsProvider()..initSettings()),
        ChangeNotifierProvider(create: (_) => DeckProvider()),
        ChangeNotifierProvider(create: (context) {
          final settings = context.read<SettingsProvider>();
          final deck = context.read<DeckProvider>();
          final auth = AuthProvider();
          // AUTOMATIC SYNC (no manual button): after a successful
          // Google login AND after a saved session is validated on
          // app start (page reload), sync the cloud data in the
          // background via the two-way login policy
          // (CloudSyncService.syncAfterLogin — download when the
          // cloud has data this device lacks, upload when this
          // device has user data the cloud lacks, never overwrite
          // when both sides have data). Best-effort: a failure
          // never breaks the login or the Home screen; the next
          // login / reload retries. Guests never trigger it
          // (AuthProvider only fires the hook on loggedIn).
          Future<void> uploadUsageState() async {
            final prefsMap = settings.userPrefs.toMap();
            final selMap = await deck.currentSelectionMap();
            final service = CloudSyncService(auth, targetLanguageCode: () => settings.language.code);
            await service.uploadUsageState(preferences: prefsMap, selectedDeck: selMap);
          }
          settings.onPreferencesChanged = uploadUsageState;
          deck.onSelectionChanged = uploadUsageState;
          auth.onLoggedIn = () async {
            try {
              await CloudSyncService(auth, targetLanguageCode: () => settings.language.code).syncAfterLogin(settings: settings, deck: deck);
            } catch (_) {}
          };
          unawaited(auth.restoreSession());
          return auth;
        }),
        ChangeNotifierProvider(create: (_) => ReadingProvider()),
        ProxyProvider2<AuthProvider, SettingsProvider, TranslationService>(
          update: (_, auth, settings, previous) => previous ?? TranslationService(
            TarotdeskApiService(),
            sessionToken: () => auth.sessionToken,
            targetLanguageCode: () => settings.language.code,
            // WIRING (V2 display path): the signed-in user's Google
            // `sub`, or null for guests. The service needs it to
            // derive a personal deck_key for preloading a deck's
            // stored translations ([preloadLocalDeck]). It is a
            // closure, so it tracks logins/logouts live.
            userSub: () => auth.user?.sub,
          ),
        ),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, settings, child) {
          final themeData = settings.currentThemeData;
          // Router đầy đủ (§19): delegate giữ stack trang theo URL,
          // parser chuyển URL <-> đường dẫn. ESC thoát từng lớp và
          // nút Back/Forward nằm trong delegate (tarot_router.dart).
          return MaterialApp.router(
            routerDelegate: _routerDelegate,
            routeInformationParser: _routeParser,
        builder: (context, child) {
          return UpdatePromptHost(
            currentPath: () => _routerDelegate.currentPath,
            routeChanges: _routerDelegate,
            blockingRouteDepth: _routerDelegate.blockingRouteDepth,
          navigatorKey: _routerDelegate.navigatorKey,
            child: Builder(builder: (context) {
            if (!_precached) {
            _precached = true;
            // Precache only first-screen art, once, after the first frame.
            // This used to decode seven large images inside build(), on
            // every rebuild, competing with startup rendering.
            WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            for (final a in const ['assets/images/tarotdesk_logo_cutout.webp', 'assets/images/table_bare_wood.webp']) {
            precacheImage(AssetImage(a), context);
            }
            });
            }
            return AnimatedBuilder(animation: _routerDelegate, builder: (_, __) => CuriousStageShell(currentPath: _routerDelegate.currentPath, child: AppSmokeBackground(child: child ?? const SizedBox.shrink())));}),
          );
        },
            title: 'TarotDesk - Không Gian Giải Nghĩa Bài Tarot',
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              brightness: Brightness.dark,
              scaffoldBackgroundColor: Colors.transparent,
              primaryColor: themeData.primaryColor,
        hoverColor: themeData.primaryColor.withOpacity(0.08),
        focusColor: themeData.primaryColor.withOpacity(0.12),
        splashColor: themeData.primaryColor.withOpacity(0.12),
        highlightColor: themeData.primaryColor.withOpacity(0.08),
        popupMenuTheme: PopupMenuThemeData(color: themeData.backgroundColor, surfaceTintColor: Colors.transparent, elevation: 8, shadowColor: Colors.black.withOpacity(0.45), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: themeData.primaryColor.withOpacity(0.35))), textStyle: TextStyle(color: themeData.textColor, fontSize: 14, fontWeight: FontWeight.w600)),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: themeData.primaryColor, foregroundColor: themeData.backgroundColor, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12))),
        textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: themeData.primaryColor, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
              colorScheme: ColorScheme.dark(
                primary: themeData.primaryColor,
                secondary: themeData.accentColor,
                surface: themeData.cardBackgroundColor,
              ),
              // Thông báo (SnackBar) của toàn app (§59): mặc định
              // của Material 3 là nền sáng (inverseSurface) nên
              // trên nền tối của app nó thành thanh trắng xấu —
              // giờ mọi SnackBar đều dùng chung nền thẻ tối + chữ
              // theo theme + viền vàng, đúng mẫu _showMessage
              // của màn admin (§51). SnackBar nào tự đặt style
              // riêng thì style đó thắng theme, không đổi.
              dialogTheme: const DialogThemeData(
            insetPadding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 24,
            ),
          ),
          snackBarTheme: SnackBarThemeData(
                backgroundColor: themeData.cardBackgroundColor,
                contentTextStyle: TextStyle(color: themeData.textColor),
                actionTextColor: themeData.primaryColor,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: themeData.primaryColor.withOpacity(0.5),
                    width: 1,
                  
              ),
            ),
          ),
          scrollbarTheme: ScrollbarThemeData(
            thumbColor: MaterialStateProperty.all(themeData.primaryColor.withOpacity(0.45)),
                      trackColor: MaterialStateProperty.all(Colors.transparent),
                      trackBorderColor: MaterialStateProperty.all(Colors.transparent),
            thickness: MaterialStateProperty.all(4.0),
            radius: const Radius.circular(8),
            crossAxisMargin: 2.0,
            mainAxisMargin: 4.0,
            minThumbLength: 48.0,
            interactive: true,
          ),
          fontFamily: 'serif',
          cardTheme: CardThemeData(color: themeData.cardBackgroundColor, elevation: 6, shadowColor: Colors.black.withOpacity(0.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: const Color(0xFFC9A227).withOpacity(0.55), width: 1.2))),
          elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFC9A227), foregroundColor: const Color(0xFF1A1405), elevation: 6, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999), side: const BorderSide(color: Color(0xFFF3E9D2), width: 1)), textStyle: const TextStyle(fontFamily: 'serif', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.6), padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14))),
          outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFF3E9D2), side: const BorderSide(color: Color(0xFFC9A227), width: 1.2), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)), textStyle: const TextStyle(fontFamily: 'serif', fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.5))),
          inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: Colors.black.withOpacity(0.35), labelStyle: const TextStyle(color: Color(0xFFD8A7B1)), hintStyle: TextStyle(color: const Color(0xFFF3E9D2).withOpacity(0.5)), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: const Color(0xFFC9A227).withOpacity(0.5))), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: const Color(0xFFC9A227).withOpacity(0.5))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFC9A227), width: 1.6))),
          chipTheme: ChipThemeData(backgroundColor: Colors.black.withOpacity(0.35), selectedColor: const Color(0xFFC9A227), labelStyle: const TextStyle(color: Color(0xFFF3E9D2)), side: BorderSide(color: const Color(0xFFC9A227).withOpacity(0.6)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999))),
          appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, elevation: 0, foregroundColor: Color(0xFFF3E9D2), titleTextStyle: TextStyle(fontFamily: 'serif', fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: Color(0xFFF3E9D2))),
          textTheme: const TextTheme(displayLarge: TextStyle(fontFamily: 'serif', color: Color(0xFFF3E9D2), fontWeight: FontWeight.w700), headlineMedium: TextStyle(fontFamily: 'serif', color: Color(0xFFF3E9D2), fontWeight: FontWeight.w700, letterSpacing: 0.8), titleLarge: TextStyle(fontFamily: 'serif', color: Color(0xFFF3E9D2), fontWeight: FontWeight.w700), bodyMedium: TextStyle(color: Color(0xFFF3E9D2), height: 1.45)),
        ),
      );
    },
  ),
);
}
}
