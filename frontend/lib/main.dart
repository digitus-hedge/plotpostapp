import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'screens/splash_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/api_client.dart';
import 'services/push_service.dart';
import 'theme/app_colors.dart';

final GlobalKey<NavigatorState> plotPostNavigatorKey =
    GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> plotPostMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadPlotPostThemePreference();
  ApiClient.sessionExpired.addListener(_onSessionExpired);
  // Phone alerts: off (and harmless) until google-services.json is added.
  await PushService.instance.init(
    navigatorKey: plotPostNavigatorKey,
    messengerKey: plotPostMessengerKey,
  );
  runApp(const PlotPostApp());
}

/// The login session ended (logged out elsewhere, password changed, or
/// expired after 30 days without use): go back to the welcome screen.
void _onSessionExpired() {
  plotPostNavigatorKey.currentState?.pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const WelcomeScreen()),
    (_) => false,
  );
  final reason = ApiClient.sessionEndMessage;
  ApiClient.sessionEndMessage = null;
  plotPostMessengerKey.currentState?.showSnackBar(
    SnackBar(
      content: Text(reason ?? 'Your session has ended. Please log in again.'),
      duration: Duration(seconds: reason == null ? 4 : 8),
    ),
  );
}

class PlotPostApp extends StatelessWidget {
  const PlotPostApp({super.key});

  static const double _maxAppWidth = 480;

  static Widget _phoneWidthOnWideScreens(BuildContext context, Widget? child) {
    final media = MediaQuery.of(context);
    if (child == null || media.size.width <= _maxAppWidth + 80) {
      return child ?? const SizedBox.shrink();
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: dark ? const Color(0xFF0B0B0B) : const Color(0xFFEDEBE7),
      child: Center(
        child: SizedBox(
          width: _maxAppWidth,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 24)],
            ),
            // Screens measure this column, not the whole window.
            child: MediaQuery(
              data: media.copyWith(size: Size(_maxAppWidth, media.size.height)),
              child: ClipRect(child: child),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: plotPostThemeMode,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'PlotPost',
          debugShowCheckedModeBanner: false,
          navigatorKey: plotPostNavigatorKey,
          scaffoldMessengerKey: plotPostMessengerKey,
          theme: buildPlotPostTheme(Brightness.light),
          darkTheme: buildPlotPostTheme(Brightness.dark),
          themeMode: mode,
          // On a computer, the app keeps a phone-width column in the middle
          // instead of stretching across the whole screen.
          builder: kIsWeb ? _phoneWidthOnWideScreens : null,
          home: const SplashScreen(),
        );
      },
    );
  }
}
