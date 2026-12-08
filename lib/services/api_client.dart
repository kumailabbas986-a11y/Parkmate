import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/admin_data.dart';
import '../models/app_user.dart';
import '../models/parking_spot.dart';
import '../models/reservation.dart';

abstract final class ApiConfig {
  static const _override = String.fromEnvironment('API_BASE_URL');

  static String get baseUrl {
    if (_override.isNotEmpty) return _override.replaceAll(RegExp(r'/$'), '');
    if (kIsWeb) return 'http://localhost:4000';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:4000';
    }
    return 'http://localhost:4000';
  }
}

class ApiException implements Exception {
  ApiException(this.message, {this.code, this.statusCode});

  final String message;
  final String? code;
  final int? statusCode;

  @override
  String toString() => message;
}

class PaymentInfo {
  const PaymentInfo({
    required this.id,
    required this.amountMinor,
    required this.currency,
    required this.status,
    this.checkoutUrl,
  });

  final String id;
  final int amountMinor;
  final String currency;
  final String status;
  final String? checkoutUrl;

  factory PaymentInfo.fromJson(Map<String, dynamic> json) {
    return PaymentInfo(
      id: json['id'] as String,
      amountMinor: (json['amount'] as num?)?.round() ?? 0,
      currency: json['currency'] as String? ?? 'PKR',
      status: json['status'] as String? ?? 'pending',
      checkoutUrl: json['checkoutUrl'] as String?,
    );
  }
}

class CheckoutSession {
  const CheckoutSession({required this.payment, required this.reservation});

  final PaymentInfo payment;
  final Reservation reservation;
}

class PaymentStatusResult {
  const PaymentStatusResult({required this.payment, required this.reservation});

  final PaymentInfo payment;
  final Reservation reservation;
}

class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  final _http = http.Client();
  String? _token;
  AppUser? _currentUser;
  List<ParkingSpot>? _spotsCache;

  AppUser? get currentUser => _currentUser;

  List<ParkingSpot>? get cachedSpots => _spotsCache;

  // The token lives only in memory, so a fresh app launch always starts at
  // the login screen while backgrounding keeps the session alive.
  Future<AppUser?> restoreSession() async {
    final token = _token;
    if (token == null || token.isEmpty) return null;
    try {
      final json = await _request('GET', '/api/auth/me', auth: true);
      _currentUser = AppUser.fromJson(json['user'] as Map<String, dynamic>);
      return _currentUser;
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        await _clearSession();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final json = await _request(
      'POST',
      '/api/auth/login',
      auth: false,
      body: {'email': email.trim(), 'password': password},
    );
    return _saveSession(AuthSession.fromJson(json));
  }

  Future<AuthSession> loginWithGoogle(String idToken) async {
    final json = await _request(
      'POST',
      '/api/auth/google',
      auth: false,
      body: {'idToken': idToken},
    );
    return _saveSession(AuthSession.fromJson(json));
  }

  Future<AuthSession> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final json = await _request(
      'POST',
      '/api/auth/register',
      auth: false,
      body: {'name': name.trim(), 'email': email.trim(), 'password': password},
    );
    return _saveSession(AuthSession.fromJson(json));
  }

  Future<void> requestPasswordReset(String email) async {
    await _request(
      'POST',
      '/api/auth/forgot-password',
      auth: false,
      body: {'email': email.trim()},
    );
  }

  Future<AuthSession> verifyPasswordResetOtp({
    required String email,
    required String otp,
  }) async {
    final json = await _request(
      'POST',
      '/api/auth/verify-reset-otp',
      auth: false,
      body: {'email': email.trim(), 'otp': otp.trim()},
    );
    return _saveSession(AuthSession.fromJson(json));
  }

  Future<void> changePassword(String newPassword) async {
    await _request(
      'POST',
      '/api/auth/password',
      auth: true,
      body: {'newPassword': newPassword},
    );
  }

  Future<List<ParkingSpot>> fetchSpots() async {
    final json = await _request('GET', '/api/spots', auth: false);
    final spots = json['spots'] as List<dynamic>? ?? const [];
    final parsed = spots
        .map((item) => ParkingSpot.fromJson(item as Map<String, dynamic>))
        .toList();
    _spotsCache = parsed;
    return parsed;
  }

  String get _spotsPath =>
      _currentUser?.role == 'provider' ? '/api/provider/spots' : '/api/spots';

  Future<ParkingSpot> createSpot(ParkingSpotDraft draft) async {
    final json = await _request(
      'POST',
      _spotsPath,
      auth: true,
      body: draft.toJson(),
    );
    final spot = ParkingSpot.fromJson(json['spot'] as Map<String, dynamic>);
    _cacheSpot(spot);
    return spot;
  }

  Future<ParkingSpot> updateSpot(String id, ParkingSpotDraft draft) async {
    final json = await _request(
      'PATCH',
      '$_spotsPath/$id',
      auth: true,
      body: draft.toJson(),
    );
    final spot = ParkingSpot.fromJson(json['spot'] as Map<String, dynamic>);
    _cacheSpot(spot);
    return spot;
  }

  Future<void> deleteSpot(String id) async {
    await _request('DELETE', '$_spotsPath/$id', auth: true);
    _spotsCache = _spotsCache?.where((spot) => spot.id != id).toList();
  }

  Future<List<AdminUser>> fetchAdminProviders() async {
    final json = await _request('GET', '/api/admin/providers', auth: true);
    final providers = json['providers'] as List<dynamic>? ?? const [];
    return providers
        .map((item) => AdminUser.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> deleteAdminUser(String id) async {
    await _request('DELETE', '/api/admin/users/$id', auth: true);
  }

  Future<AdminUser> createProviderAccount({
    required String name,
    required String email,
    required String password,
    required String university,
  }) async {
    final json = await _request(
      'POST',
      '/api/admin/providers',
      auth: true,
      body: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
        'university': university,
      },
    );
    return AdminUser.fromJson(json['provider'] as Map<String, dynamic>);
  }

  Future<List<ParkingSpot>> fetchProviderSpots() async {
    final json = await _request('GET', '/api/provider/spots', auth: true);
    final spots = json['spots'] as List<dynamic>? ?? const [];
    return spots
        .map((item) => ParkingSpot.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<AdminBooking>> fetchProviderReservations() async {
    final json = await _request(
      'GET',
      '/api/provider/reservations',
      auth: true,
    );
    final reservations = json['reservations'] as List<dynamic>? ?? const [];
    return reservations
        .map((item) => AdminBooking.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<AdminPayment>> fetchProviderPayments() async {
    final json = await _request('GET', '/api/provider/payments', auth: true);
    final payments = json['payments'] as List<dynamic>? ?? const [];
    return payments
        .map((item) => AdminPayment.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<AdminOverview> fetchProviderSummary() async {
    final json = await _request('GET', '/api/provider/summary', auth: true);
    return AdminOverview.fromJson(json['summary'] as Map<String, dynamic>);
  }

  Future<Reservation> approveReservation(String reservationId) async {
    final json = await _request(
      'POST',
      '/api/provider/reservations/$reservationId/approve',
      auth: true,
    );
    return Reservation.fromJson(json['reservation'] as Map<String, dynamic>);
  }

  Future<Reservation> rejectReservation(
    String reservationId,
    String reason,
  ) async {
    final json = await _request(
      'POST',
      '/api/provider/reservations/$reservationId/reject',
      auth: true,
      body: {'reason': reason.trim()},
    );
    return Reservation.fromJson(json['reservation'] as Map<String, dynamic>);
  }

  void _cacheSpot(ParkingSpot spot) {
    final cache = _spotsCache;
    if (cache == null) return;
    _spotsCache = [spot, ...cache.where((item) => item.id != spot.id)];
  }

  Future<List<AdminUser>> fetchAdminUsers() async {
    final json = await _request('GET', '/api/admin/users', auth: true);
    final users = json['users'] as List<dynamic>? ?? const [];
    return users
        .map((item) => AdminUser.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<AdminBooking>> fetchAdminReservations() async {
    final json = await _request('GET', '/api/admin/reservations', auth: true);
    final reservations = json['reservations'] as List<dynamic>? ?? const [];
    return reservations
        .map((item) => AdminBooking.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<AdminPayment>> fetchAdminPayments() async {
    final json = await _request('GET', '/api/admin/payments', auth: true);
    final payments = json['payments'] as List<dynamic>? ?? const [];
    return payments
        .map((item) => AdminPayment.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<AdminOverview> fetchAdminOverview() async {
    final json = await _request('GET', '/api/admin/overview', auth: true);
    return AdminOverview.fromJson(json['overview'] as Map<String, dynamic>);
  }

  Future<Reservation> createReservation({
    required String spotId,
    required DateTime startsAt,
    required int hours,
  }) async {
    final json = await _request(
      'POST',
      '/api/reservations',
      auth: true,
      body: {
        'spotId': spotId,
        'startsAt': startsAt.toUtc().toIso8601String(),
        'hours': hours,
      },
    );
    return Reservation.fromJson(json['reservation'] as Map<String, dynamic>);
  }

  Future<List<Reservation>> fetchReservations() async {
    final json = await _request('GET', '/api/reservations/me', auth: true);
    final reservations = json['reservations'] as List<dynamic>? ?? const [];
    return reservations
        .map((item) => Reservation.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<CheckoutSession> createCheckout(String reservationId) async {
    final json = await _request(
      'POST',
      '/api/payments/checkout',
      auth: true,
      body: {'reservationId': reservationId},
    );
    final payment = PaymentInfo.fromJson(
      json['payment'] as Map<String, dynamic>,
    );
    return CheckoutSession(
      payment: _rewriteLocalCheckoutHost(payment),
      reservation: Reservation.fromJson(
        json['reservation'] as Map<String, dynamic>,
      ),
    );
  }

  PaymentInfo _rewriteLocalCheckoutHost(PaymentInfo payment) {
    final url = payment.checkoutUrl;
    if (url == null) return payment;
    final baseHost = Uri.parse(ApiConfig.baseUrl).host;
    final checkout = Uri.tryParse(url);
    if (checkout == null ||
        baseHost == checkout.host ||
        (checkout.host != 'localhost' && checkout.host != '127.0.0.1')) {
      return payment;
    }
    return PaymentInfo(
      id: payment.id,
      amountMinor: payment.amountMinor,
      currency: payment.currency,
      status: payment.status,
      checkoutUrl: checkout.replace(host: baseHost).toString(),
    );
  }

  Future<PaymentStatusResult> refreshPaymentStatus(String paymentId) async {
    final json = await _request(
      'GET',
      '/api/payments/$paymentId/status',
      auth: true,
    );
    return PaymentStatusResult(
      payment: PaymentInfo.fromJson(json['payment'] as Map<String, dynamic>),
      reservation: Reservation.fromJson(
        json['reservation'] as Map<String, dynamic>,
      ),
    );
  }

  Future<Reservation> cancelReservation(String reservationId) async {
    final json = await _request(
      'DELETE',
      '/api/reservations/$reservationId',
      auth: true,
    );
    return Reservation.fromJson(json['reservation'] as Map<String, dynamic>);
  }

  Future<void> logout() async {
    await _clearSession();
  }

  Future<Map<String, int>> fetchBadges() async {
    final json = await _request('GET', '/api/badges', auth: true);
    final badges = json['badges'] as Map<String, dynamic>? ?? const {};
    return badges.map(
      (key, value) => MapEntry(key, (value as num?)?.toInt() ?? 0),
    );
  }

  Future<void> markSectionSeen(String section) async {
    await _request(
      'POST',
      '/api/badges/seen',
      auth: true,
      body: {'section': section},
    );
  }

  Future<void> registerDevice(String token) async {
    await _request(
      'POST',
      '/api/devices',
      auth: true,
      body: {'token': token, 'platform': 'android'},
    );
  }

  Future<void> unregisterDevice(String token) async {
    await _request(
      'POST',
      '/api/devices/unregister',
      auth: true,
      body: {'token': token},
    );
  }

  Future<AuthSession> _saveSession(AuthSession session) async {
    _token = session.token;
    _currentUser = session.user;
    return session;
  }

  Future<void> _clearSession() async {
    _token = null;
    _currentUser = null;
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool auth = false,
  }) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (auth && _token != null) 'Authorization': 'Bearer $_token',
    };

    http.Response response;
    try {
      final request = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _http
          .send(request)
          .timeout(const Duration(seconds: 20));
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw ApiException(
        'The ParkMate server did not respond. Check that the backend is running.',
      );
    } catch (_) {
      throw ApiException(
        'Cannot reach the ParkMate server. Check your connection and the API URL.',
      );
    }

    Map<String, dynamic> json;
    try {
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
      json = decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } catch (_) {
      throw ApiException(
        'The server returned an unexpected response.',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (auth && response.statusCode == 401) {
        await _clearSession();
      }
      final error = json['error'];
      final errorMap = error is Map<String, dynamic> ? error : null;
      final details = errorMap?['details'];
      String message =
          errorMap?['message'] as String? ?? 'Request failed. Try again.';
      if (details is List<dynamic> && details.isNotEmpty) {
        final first = details.first;
        if (first is Map<String, dynamic> && first['message'] is String) {
          message = first['message'] as String;
        }
      }
      throw ApiException(
        message,
        code: errorMap?['code'] as String?,
        statusCode: response.statusCode,
      );
    }

    return json;
  }
}
