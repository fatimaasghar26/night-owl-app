import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'demo/demo_mode.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/profile_setup_screen.dart';
import 'screens/auth/verify_email_screen.dart';
import 'screens/home_shell.dart';
import 'services/app_state.dart';
import 'services/appearance.dart';
import 'services/notification_service.dart';
import 'utils/theme.dart';
import 'widgets/animations.dart';
import 'widgets/owl_logo.dart';

/// Pass --dart-define=HIDE_DEMO_BANNER=true for clean screenshots.
const _hideDemoBanner = bool.fromEnvironment('HIDE_DEMO_BANNER');

class NightOwlApp extends StatelessWidget {
  const NightOwlApp({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        // Rebuilds the theme when the user changes Appearance settings.
        listenable: AppearanceController.instance,
        builder: (context, _) => MaterialApp(
          title: 'Night Owl',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          navigatorKey: NotificationService.instance.navigatorKey,
          home: const AuthGate(),
          builder: (context, child) {
            // Apply the chosen text size on top of the phone's own setting.
            final mq = MediaQuery.of(context);
            final scale = AppearanceController.instance.textSize.scale;
            final scaled = MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(mq.textScaler.scale(1) * scale)),
              // Softly fades between light and dark when the theme changes.
              child: ThemeFade(
                trigger: AppearanceController.instance.isDark,
                color: AppColors.background,
                child: child!,
              ),
            );
            return DemoMode.enabled && !_hideDemoBanner
                ? Banner(
                    message: 'DEMO',
                    location: BannerLocation.topEnd,
                    color: AppColors.danger,
                    child: scaled,
                  )
                : scaled;
          },
        ),
      );
}

/// Routes between login → verification → profile setup → home.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  AuthStage? _lastStage;

  @override
  Widget build(BuildContext context) {
    final stage = context.watch<AppState>().stage;
    if (_lastStage != null && _lastStage != stage) {
      // Clear auth sub-screens (register, OTP…) when the auth stage changes.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        NotificationService.instance.navigatorKey.currentState?.popUntil((r) => r.isFirst);
      });
    }
    _lastStage = stage;

    switch (stage) {
      case AuthStage.loading:
        return const Scaffold(body: Center(child: SplashIn(child: OwlLogo(size: 96, showTitle: true))));
      case AuthStage.signedOut:
        return const LoginScreen();
      case AuthStage.needsEmailVerification:
        return const VerifyEmailScreen();
      case AuthStage.needsProfile:
        return const ProfileSetupScreen();
      case AuthStage.ready:
        return const HomeShell();
    }
  }
}
