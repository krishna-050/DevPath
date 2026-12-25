import 'dart:async';

import 'package:dev_path/app/theme/app_theme.dart';
import 'package:dev_path/controller/auth_controller.dart';
import 'package:dev_path/controller/notification_controller.dart';
import 'package:dev_path/controller/theme_controller.dart';
import 'package:dev_path/firebase_options.dart';
import 'package:dev_path/screens/explore_screen.dart';
import 'package:dev_path/screens/home_screen.dart';
import 'package:dev_path/screens/main_screen.dart';
import 'package:dev_path/screens/roadmap_detail_screen.dart';
import 'package:dev_path/screens/started_screen.dart';
import 'package:dev_path/services/notification_helper.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

Future<String> _determineInitialRoute(AuthController authController) async {
  final auth = FirebaseAuth.instance;
  final user = auth.currentUser;

  if (user != null) {
    final uid = user.uid;
    final isLocallyVerified =
        GetStorage().read<bool>('verifiedUser_$uid') == true;
    final isVerifiedNow = user.emailVerified;

    if (isVerifiedNow || isLocallyVerified) {
      await authController.prepareAuthenticatedUser(user);

      // Non-blocking background verification check
      unawaited(
        user.reload().then((_) {
          final reloadedUser = auth.currentUser;
          if (reloadedUser != null && reloadedUser.emailVerified) {
            GetStorage().write('verifiedUser_$uid', true);
          }
        }).catchError((e) {
          debugPrint('[Auth] Background reload notice: $e');
        }),
      );

      return '/mainScreen';
    }
  }

  return '/started';
}

Future<void> main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  String initialRoute = '/started';

  try {
    // 1. Initialize Firebase Core
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // 2. Initialize GetStorage FIRST
    await GetStorage.init();

    // 3. Initialize App Check & Notifications asynchronously in background
    unawaited(
      FirebaseAppCheck.instance.activate(
        providerAndroid: AndroidDebugProvider(),
      ).catchError((e) {
        debugPrint('[AppCheck] Init notice: $e');
      }),
    );

    unawaited(
      NotificationHelper.initialize().catchError((e) {
        debugPrint('[NotificationHelper] Init notice: $e');
      }),
    );

    // 4. Register permanent controllers early
    Get.put(ThemeController(), permanent: true);
    final authController = Get.put(AuthController(), permanent: true);
    Get.put(NotificationController(), permanent: true);

    // 5. Fast initial route determination
    initialRoute = await _determineInitialRoute(authController);
  } catch (e, stack) {
    debugPrint('[Main] Startup notice: $e\n$stack');
    initialRoute = '/started';
  } finally {
    runApp(MyApp(initialRoute: initialRoute));
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.initialRoute});

  final String initialRoute;

  @override
  Widget build(BuildContext context) {
    // Instantly remove native splash screen on first frame draw
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        FlutterNativeSplash.remove();
      } catch (e) {
        debugPrint('[Splash] Remove notice: $e');
      }
    });

    return GetMaterialApp(
      title: 'Learning Path',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.light,
      initialRoute: initialRoute,
      navigatorObservers: [
        FirebaseAnalyticsObserver(
          analytics: FirebaseAnalytics.instance,
        ),
      ],
      getPages: [
        GetPage(name: '/started', page: () => StartedScreen()),
        GetPage(
          name: '/home',
          page: () => HomeScreen(onExploreTap: () {}),
        ),
        GetPage(name: '/explore', page: () => ExploreScreen()),
        GetPage(name: '/mainScreen', page: () => MainScreen()),
        GetPage(name: '/detailScreen', page: () => RoadmapDetailScreen()),
      ],
    );
  }
}
