import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../../core/models/user_profile.dart';

class GoogleAuthStartResult {
  const GoogleAuthStartResult({
    required this.state,
    required this.authUrl,
  });

  final String state;
  final String authUrl;
}

abstract class AuthRepository {
  Future<UserProfile?> getCurrentUser();
  Future<UserProfile> signInAsGuest({String? nickname});
  Future<GoogleAuthStartResult> startGoogleOAuth(String baseUrl);
  Future<UserProfile?> pollGoogleOAuth({
    required String baseUrl,
    required String state,
  });
  Future<String> sendPhoneOtp({
    required String baseUrl,
    required String phoneNumber,
  });
  Future<UserProfile> verifyPhoneOtp({
    required String baseUrl,
    required String phoneNumber,
    required String otpCode,
    String? displayName,
  });
  Future<void> persistUser(UserProfile profile);
  Future<void> signOut();
}

/// Real authentication repository backed by Zynk Music's OAuth 2.0 (Google)
/// and Twilio Verify (SMS) endpoints, with offline Guest access.
class ZynkAuthRepository implements AuthRepository {
  static const _kUserKey = 'zynk_auth_user_v1';
  static const _uuid = Uuid();

  @override
  Future<UserProfile?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kUserKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return UserProfile.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> persistUser(UserProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserKey, jsonEncode(profile.toJson()));
  }

  @override
  Future<UserProfile> signInAsGuest({String? nickname}) async {
    final cleanName = (nickname ?? '').trim();
    final profile = UserProfile(
      id: 'guest_${_uuid.v4()}',
      displayName: cleanName.isEmpty ? 'Convidado' : cleanName,
      authMethod: AuthMethod.guest,
      createdAt: DateTime.now(),
    );
    await persistUser(profile);
    return profile;
  }

  @override
  Future<GoogleAuthStartResult> startGoogleOAuth(String baseUrl) async {
    final resp = await http
        .post(Uri.parse('$baseUrl/api/auth/google/start'))
        .timeout(const Duration(seconds: 12));
    final data = _decodeJson(resp.body);
    if (resp.statusCode != 200) {
      throw Exception(
        (data['error'] as String?) ??
            'Não foi possível iniciar o login com Google agora.',
      );
    }

    final state = (data['state'] as String?) ?? '';
    final authUrl = (data['authUrl'] as String?) ?? '';
    if (state.isEmpty || authUrl.isEmpty) {
      throw Exception('Resposta inválida ao iniciar login com Google.');
    }

    final uri = Uri.parse(authUrl);
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched) {
      throw Exception('Não foi possível abrir o navegador para entrar no Google.');
    }

    return GoogleAuthStartResult(state: state, authUrl: authUrl);
  }

  @override
  Future<UserProfile?> pollGoogleOAuth({
    required String baseUrl,
    required String state,
  }) async {
    final resp = await http
        .get(Uri.parse('$baseUrl/api/auth/google/poll/$state'))
        .timeout(const Duration(seconds: 10));
    final data = _decodeJson(resp.body);

    if (resp.statusCode == 404) {
      throw Exception('Sessão de login expirada. Tente entrar novamente.');
    }

    final status = (data['status'] as String?) ?? 'pending';
    if (status == 'pending') return null;

    if (status == 'error') {
      throw Exception(
        (data['error'] as String?) ?? 'Login com Google cancelado ou recusado.',
      );
    }

    if (status == 'done' && data['user'] is Map<String, dynamic>) {
      final profile =
          UserProfile.fromJson(data['user'] as Map<String, dynamic>);
      await persistUser(profile);
      return profile;
    }

    return null;
  }

  @override
  Future<String> sendPhoneOtp({
    required String baseUrl,
    required String phoneNumber,
  }) async {
    final resp = await http
        .post(
          Uri.parse('$baseUrl/api/auth/phone/send'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'phone': phoneNumber.trim()}),
        )
        .timeout(const Duration(seconds: 15));
    final data = _decodeJson(resp.body);
    if (resp.statusCode != 200) {
      throw Exception(
        (data['error'] as String?) ?? 'Não foi possível enviar o SMS.',
      );
    }
    return (data['phone'] as String?) ?? phoneNumber.trim();
  }

  @override
  Future<UserProfile> verifyPhoneOtp({
    required String baseUrl,
    required String phoneNumber,
    required String otpCode,
    String? displayName,
  }) async {
    final resp = await http
        .post(
          Uri.parse('$baseUrl/api/auth/phone/verify'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'phone': phoneNumber.trim(),
            'code': otpCode.trim(),
            if (displayName != null && displayName.trim().isNotEmpty)
              'displayName': displayName.trim(),
          }),
        )
        .timeout(const Duration(seconds: 15));
    final data = _decodeJson(resp.body);
    if (resp.statusCode != 200 || data['user'] is! Map<String, dynamic>) {
      throw Exception(
        (data['error'] as String?) ?? 'Código SMS incorreto ou expirado.',
      );
    }
    final profile = UserProfile.fromJson(data['user'] as Map<String, dynamic>);
    await persistUser(profile);
    return profile;
  }

  @override
  Future<void> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kUserKey);
  }

  Map<String, dynamic> _decodeJson(String body) {
    try {
      final parsed = jsonDecode(body);
      if (parsed is Map<String, dynamic>) return parsed;
    } catch (_) {}
    return const {};
  }
}
