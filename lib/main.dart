import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'demo/demo_mode.dart';
import 'firebase_options.dart';
import 'services/app_state.dart';
import 'services/appearance.dart';
import 'services/notification_service.dart';
import 'services/walk_tracker.dart';

/// FCM messages that arrive while the app is terminated are displayed by the
/// system tray; nothing else needs to happen here.
@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

/// Build with --dart-define=FORCE_DEMO=true to run on sample data even
/// though Firebase is configured (for demo videos and presentations).
const _forceDemo = bool.fromEnvironment('FORCE_DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppearanceController.instance.load();
  if (_forceDemo) {
    await DemoMode.start();
  } else {
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);
    } catch (e) {
      // Firebase not configured yet (see README): run the offline demo instead.
      debugPrint('Firebase unavailable, starting demo mode: $e');
      await DemoMode.start();
    }
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppState()),
        ChangeNotifierProvider.value(value: WalkTracker.instance),
      ],
      child: const NightOwlApp(),
    ),
  );
  NotificationService.instance.init();
}
