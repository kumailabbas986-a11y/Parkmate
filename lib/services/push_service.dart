import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/admin_screen.dart';
import '../screens/reservation_screen.dart';
import 'api_client.dart';

@pragma('vm:entry-point')
Future<void> _backgroundHandler(RemoteMessage message) async {}

class PushService {
  PushService._();

  static final PushService instance = PushService._();

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  bool _started = false;
  String? _token;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(_backgroundHandler);
      await FirebaseMessaging.instance.requestPermission();
      FirebaseMessaging.instance.onTokenRefresh.listen(_register);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleOpened);
    } catch (_) {
      // Firebase is unavailable on this platform; notifications stay off.
    }
  }

  Future<void> syncToken() async {
    try {
      await start();
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      _token = token;
      await _register(token);
    } catch (_) {
      // Registration is best-effort; the app works without push.
    }
  }

  Future<void> unregister() async {
    final token = _token ?? await _currentToken();
    if (token == null) return;
    try {
      await ApiClient.instance.unregisterDevice(token);
    } catch (_) {
      // Leaving a stale token is harmless; it only affects this account.
    }
  }

  Future<String?> _currentToken() async {
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  Future<void> _register(String token) async {
    _token = token;
    try {
      await ApiClient.instance.registerDevice(token);
    } catch (_) {
      // Best-effort; retried on the next login or token refresh.
    }
  }

  void _handleOpened(RemoteMessage message) {
    final navigator = navigatorKey.currentState;
    final role = ApiClient.instance.currentUser?.role;
    if (navigator == null || role == null) return;
    final type = message.data['type'];
    if (type == 'request' && (role == 'provider' || role == 'admin')) {
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const ConsoleScreen()),
      );
      return;
    }
    if (role == 'driver') {
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const ReservationScreen()),
      );
    }
  }
}
