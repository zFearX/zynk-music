import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/models/music_source.dart';
import '../../core/models/track.dart';
import '../sources/zynk_backend_service.dart';
import 'device_youtube_downloader.dart';

class Mp3DownloadService {
  Mp3DownloadService({
    http.Client? client,
    YoutubeDeviceDownloader? deviceDownloader,
  }) : _client = client ?? http.Client(),
       _deviceDownloader = deviceDownloader ?? DeviceYoutubeDownloader();

  static const maxBytes = 32 * 1024 * 1024;
  final http.Client _client;
  final YoutubeDeviceDownloader _deviceDownloader;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _client.close();
    _deviceDownloader.cancel();
  }

  void _checkCancelled() {
    if (_cancelled) throw const DownloadCancelled();
  }

  static String fileName(Track track) {
    var name = '${track.artist} - ${track.title}'
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
        .trim();
    if (name.length > 150) name = name.substring(0, 150);
    name = name.replaceAll(RegExp(r'[. ]+$'), '');
    return '${name.isEmpty ? 'musica' : name}.mp3';
  }

  Future<Uint8List> _read(
    http.BaseRequest request,
    void Function(double?) progress, {
    bool mp3 = false,
  }) async {
    _checkCancelled();
    final response = await _client
        .send(request)
        .timeout(const Duration(minutes: 4));
    if (response.statusCode != 200) {
      final error = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        if (error.length + chunk.length > 8192) break;
        error.add(chunk);
      }
      String? message;
      try {
        message =
            (jsonDecode(utf8.decode(error.takeBytes())) as Map)['error']
                as String?;
      } catch (_) {}
      throw DownloadFailure(
        message ??
            (response.statusCode == 404
                ? 'O backend ainda não tem o recurso de download. Atualize o servidor.'
                : 'Falha no download (HTTP ${response.statusCode}).'),
      );
    }
    if ((response.contentLength ?? 0) > maxBytes) {
      throw const DownloadFailure('Limite por música: 32 MB.');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 45),
    )) {
      _checkCancelled();
      if (bytes.length + chunk.length > maxBytes) {
        throw const DownloadFailure('Limite por música: 32 MB.');
      }
      bytes.add(chunk);
      final total = response.contentLength;
      progress(total != null && total > 0 ? bytes.length / total : null);
    }
    _checkCancelled();
    if (bytes.isEmpty ||
        (response.contentLength != null &&
            bytes.length != response.contentLength)) {
      throw const DownloadFailure('Download incompleto. Tente novamente.');
    }
    final result = bytes.takeBytes();
    if (mp3 && !isMp3(result)) {
      throw const DownloadFailure('O servidor não retornou um MP3 válido.');
    }
    return result;
  }

  static bool isMp3(List<int> bytes) =>
      bytes.length >= 3 &&
      ((bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) ||
          (bytes[0] == 0xff &&
              (bytes[1] & 0xe0) == 0xe0 &&
              (bytes[1] & 0x06) == 0x02)); // MPEG Layer III frame or ID3 tag.

  Future<Uint8List> download({
    required Track track,
    required String baseUrl,
    required ZynkBackendService backend,
    String? activeVideoId,
    required void Function(String, double?) onProgress,
  }) async {
    void progress(double? value) => onProgress('Baixando áudio…', value);
    final uri = Uri.tryParse(track.sourceUri);
    // Catalog/Spotify URLs can point to previews; creator URLs are originals.
    final isCatalogPreview =
        (track.source == MusicSource.catalog ||
            track.source == MusicSource.spotify) &&
        !track.id.startsWith('creator_');
    Uint8List? source;
    if (track.source == MusicSource.local) {
      onProgress('Lendo arquivo local…', null);
      final file = uri?.scheme == 'file'
          ? File.fromUri(uri!)
          : File(track.sourceUri);
      if (await file.length() > maxBytes) {
        throw const DownloadFailure('Limite por música: 32 MB.');
      }
      source = await file.readAsBytes();
    } else if (!isCatalogPreview &&
        uri != null &&
        ['http', 'https'].contains(uri.scheme) &&
        ![
          'youtube.com',
          'www.youtube.com',
          'm.youtube.com',
          'youtu.be',
          'music.youtube.com',
        ].contains(uri.host)) {
      source = await _read(http.Request('GET', uri), progress);
    }
    _checkCancelled();
    if (source != null) {
      if (isMp3(source)) return source;
      onProgress('Convertendo para MP3…', null);
      final request =
          http.Request('POST', Uri.parse('$baseUrl/api/download/convert'))
            ..headers['Content-Type'] = 'application/octet-stream'
            ..bodyBytes = source;
      return _read(request, progress, mp3: true);
    }
    onProgress('Localizando música…', null);
    String? videoId = activeVideoId;
    if (track.sourceUri.startsWith('youtube:video:')) {
      videoId = track.sourceUri.substring('youtube:video:'.length);
    } else if (uri != null && uri.host.endsWith('youtube.com')) {
      videoId = uri.queryParameters['v'];
    } else if (uri?.host == 'youtu.be') {
      videoId = uri!.pathSegments.firstOrNull;
    }
    if (videoId == null) {
      final candidates = await backend.resolveYouTubeCandidates(
        baseUrl: baseUrl,
        title: track.title,
        artist: track.artist,
        album: track.album,
        durationMs: track.durationMs,
      );
      videoId = candidates.firstOrNull;
    }
    _checkCancelled();
    if (videoId == null || !RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(videoId)) {
      throw const DownloadFailure(
        'Não foi possível localizar o áudio desta música.',
      );
    }
    onProgress('Preparando MP3 no servidor…', null);
    if (_deviceDownloader.supported) {
      onProgress('Baixando MP3 no seu aparelho', null);
      try {
        final bytes = await _deviceDownloader.download(videoId, progress);
        _checkCancelled();
        if (!isMp3(bytes)) {
          throw const DownloadFailure('O download não retornou um MP3 válido.');
        }
        return bytes;
      } on DeviceDownloadCancelled {
        throw const DownloadCancelled();
      } on DeviceDownloadException catch (error) {
        throw DownloadFailure(error.message);
      }
    }
    return _read(
      http.Request(
        'POST',
        Uri.parse('$baseUrl/api/download/mp3')
            .replace(queryParameters: {'videoId': videoId}),
      ),
      progress,
      mp3: true,
    );
  }
}

class DownloadFailure implements Exception {
  const DownloadFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

class DownloadCancelled implements Exception {
  const DownloadCancelled();
}
