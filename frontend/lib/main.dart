import 'package:flutter/material.dart';
import 'screens/splash_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/api_client.dart';
import 'services/push_service.dart';
import 'theme/app_colors.dart';

final GlobalKey<NavigatorState> plotPostNavigatorKey = GlobalKey<NavigatorState>();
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
          home: const SplashScreen(),
        );
      },
    );
  }
}
