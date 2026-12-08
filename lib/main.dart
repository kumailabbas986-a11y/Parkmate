import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'models/app_user.dart';
import 'screens/admin_screen.dart';
import 'screens/forgot_password_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'services/api_client.dart';
import 'services/push_service.dart';
import 'theme/app_theme.dart';
import 'widgets/brand_mark.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(PushService.instance.start());
  runApp(const SmartParkingApp());
}

class SmartParkingApp extends StatefulWidget {
  const SmartParkingApp({super.key, this.skipSessionRestore = false});

  final bool skipSessionRestore;

  @override
  State<SmartParkingApp> createState() => _SmartParkingAppState();
}

class _SmartParkingAppState extends State<SmartParkingApp> {
  AppUser? _initialUser;
  late bool _sessionReady;

  @override
  void initState() {
    super.initState();
    _sessionReady = widget.skipSessionRestore;
    if (!_sessionReady) _restoreSession();
  }

  Future<void> _restoreSession() async {
    final user = await ApiClient.instance.restoreSession();
    if (!mounted) return;
    setState(() {
      _initialUser = user;
      _sessionReady = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_sessionReady) {
      return MaterialApp(
        key: const ValueKey('boot-app'),
        title: 'Smart Parking Finder',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        home: const _BootScreen(),
      );
    }
    final user = _initialUser;
    return MaterialApp(
      key: const ValueKey('main-app'),
      title: 'Smart Parking Finder',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      navigatorKey: PushService.instance.navigatorKey,
      initialRoute: user == null
          ? '/login'
          : user.role == 'admin'
          ? '/admin'
          : user.role == 'provider'
          ? '/provider'
          : '/home',
      onGenerateRoute: _buildRoute,
      onGenerateInitialRoutes: (initialRoute) => [
        _buildRoute(RouteSettings(name: initialRoute)),
      ],
    );
  }

  Route<dynamic> _buildRoute(RouteSettings settings) {
    switch (settings.name) {
      case '/login':
        return MaterialPageRoute<void>(
          builder: (_) => const LoginScreen(),
          settings: settings,
        );
      case '/register':
        return MaterialPageRoute<void>(
          builder: (_) => const RegisterScreen(),
          settings: settings,
        );
      case '/forgot':
        return MaterialPageRoute<void>(
          builder: (_) => const ForgotPasswordScreen(),
          settings: settings,
        );
      case '/admin':
        return MaterialPageRoute<void>(
          builder: (_) => const ConsoleScreen(),
          settings: settings,
        );
      case '/provider':
        return MaterialPageRoute<void>(
          builder: (_) => const ConsoleScreen(),
          settings: settings,
        );
      case '/home':
        final userName =
            settings.arguments as String? ?? _initialUser?.name ?? 'Driver';
        return MaterialPageRoute<void>(
          builder: (_) => HomeScreen(userName: userName),
          settings: settings,
        );
      default:
        return MaterialPageRoute<void>(
          builder: (_) => const LoginScreen(),
          settings: settings,
        );
    }
  }
}

class _BootScreen extends StatelessWidget {
  const _BootScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BrandMark(),
            SizedBox(height: 26),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          ],
        ),
      ),
    );
  }
}
