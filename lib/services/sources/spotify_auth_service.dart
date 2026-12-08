import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

class SpotifyTokenResult {
  const SpotifyTokenResult({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
}

class SpotifyAuthService {
  static const int callbackPort = 43821;
  static const String redirectUri = 'http://127.0.0.1:$callbackPort/callback';
  static const String _scopes =
      'user-library-read playlist-read-private playlist-read-collaborative user-read-private';

  /// Runs the official OAuth 2.0 PKCE flow using a local loopback callback
  /// server on http://127.0.0.1:43821/callback.
  Future<SpotifyTokenResult> authorizeWithPkce({
    required String clientId,
  }) async {
    final cleanClientId = clientId.trim();
    if (cleanClientId.isEmpty) {
      throw const FormatException('Informe o Spotify Client ID antes de conectar.');
    }

    final verifier = _generateCodeVerifier();
    final challenge = _generateCodeChallenge(verifier);
    final state = _generateRandomString(16);

    final server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      callbackPort,
    );

    final codeCompleter = Completer<String>();

    server.listen((HttpRequest request) async {
      if (request.uri.path != '/callback') {
        request.response
          ..statusCode = HttpStatus.notFound
          ..write('Not found');
        await request.response.close();
        return;
      }

      final error = request.uri.queryParameters['error'];
      final returnedState = request.uri.queryParameters['state'];
      final code = request.uri.queryParameters['code'];

      request.response.headers.contentType = ContentType.html;
      if (error != null || code == null || returnedState != state) {
        request.response.write('''
<!doctype html>
<html lang="pt-BR"><body style="font-family:sans-serif;background:#0B0D12;color:#F8FAFC;display:flex;align-items:center;justify-content:center;height:100vh;margin:0">
<div style="text-align:center;padding:32px;background:#131722;border-radius:16px;border:1px solid #252D40">
<h2 style="color:#FF3B5C">Autorização cancelada ou inválida</h2>
<p>Você pode fechar esta aba e tentar novamente no Zynk Music.</p>
</div></body></html>
''');
        await request.response.close();
        if (!codeCompleter.isCompleted) {
          codeCompleter.completeError(
            Exception(error ?? 'Falha na validação do retorno do Spotify.'),
          );
        }
      } else {
        request.response.write('''
<!doctype html>
<html lang="pt-BR"><body style="font-family:sans-serif;background:#0B0D12;color:#F8FAFC;display:flex;align-items:center;justify-content:center;height:100vh;margin:0">
<div style="text-align:center;padding:32px;background:#131722;border-radius:16px;border:1px solid #1DB954">
<h2 style="color:#1DB954">Spotify conectado ao Zynk Music!</h2>
<p>Você já pode fechar esta aba e voltar para o aplicativo.</p>
</div></body></html>
''');
        await request.response.close();
        if (!codeCompleter.isCompleted) {
          codeCompleter.complete(code);
        }
      }
    });

    final authUri = Uri.https('accounts.spotify.com', '/authorize', {
      'response_type': 'code',
      'client_id': cleanClientId,
      'scope': _scopes,
      'redirect_uri': redirectUri,
      'state': state,
      'code_challenge_method': 'S256',
      'code_challenge': challenge,
    });

    try {
      final launched = await launchUrl(
        authUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw Exception('Não foi possível abrir o navegador para login no Spotify.');
      }

      final authCode = await codeCompleter.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () => throw TimeoutException(
          'Tempo esgotado aguardando autorização do Spotify.',
        ),
      );

      return await _exchangeCode(
        clientId: cleanClientId,
        code: authCode,
        codeVerifier: verifier,
      );
    } finally {
      await server.close(force: true);
    }
  }

  Future<SpotifyTokenResult> _exchangeCode({
    required String clientId,
    required String code,
    required String codeVerifier,
  }) async {
    final resp = await http.post(
      Uri.https('accounts.spotify.com', '/api/token'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': redirectUri,
        'client_id': clientId,
        'code_verifier': codeVerifier,
      },
    );

    if (resp.statusCode != 200) {
      throw HttpException(
        'Spotify token exchange falhou (HTTP ${resp.statusCode}): ${resp.body}',
      );
    }

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final expiresIn = (data['expires_in'] as int?) ?? 3600;
    return SpotifyTokenResult(
      accessToken: data['access_token'] as String,
      refreshToken: (data['refresh_token'] as String?) ?? '',
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn - 60)),
    );
  }

  Future<SpotifyTokenResult> refreshAccessToken({
    required String clientId,
    required String refreshToken,
  }) async {
    final resp = await http.post(
      Uri.https('accounts.spotify.com', '/api/token'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'grant_type': 'refresh_token',
        'refresh_token': refreshToken,
        'client_id': clientId,
      },
    );

    if (resp.statusCode != 200) {
      throw HttpException(
        'Falha ao renovar token do Spotify (HTTP ${resp.statusCode})',
      );
    }

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final expiresIn = (data['expires_in'] as int?) ?? 3600;
    return SpotifyTokenResult(
      accessToken: data['access_token'] as String,
      refreshToken: (data['refresh_token'] as String?) ?? refreshToken,
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn - 60)),
    );
  }

  String _generateCodeVerifier() => _generateRandomString(64);

  String _generateCodeChallenge(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  String _generateRandomString(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rand = Random.secure();
    return List.generate(length, (_) => chars[rand.nextInt(chars.length)])
        .join();
  }
}
