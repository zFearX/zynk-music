import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zynk_music/core/models/music_source.dart';
import 'package:zynk_music/core/models/track.dart';
import 'package:zynk_music/services/downloads/mp3_download_service.dart';
import 'package:zynk_music/services/downloads/device_youtube_downloader.dart';
import 'package:zynk_music/services/sources/zynk_backend_service.dart';

Track track(String uri) => Track(
  id: 'test',
  title: 'A/B: C?',
  artist: 'Artista',
  album: '',
  durationMs: 1000,
  source: MusicSource.youtube,
  sourceUri: uri,
  accentColorValue: 0,
  addedAt: DateTime(2026),
);

class NoDeviceDownloader implements YoutubeDeviceDownloader {
  @override
  bool get supported => false;
  @override
  void cancel() {}
  @override
  Future<Uint8List> download(String videoId, void Function(double?) progress) =>
      throw UnimplementedError();
}

Mp3DownloadService serverService({http.Client? client}) =>
    Mp3DownloadService(client: client, deviceDownloader: NoDeviceDownloader());

class DeviceDownloaderSpy implements YoutubeDeviceDownloader {
  String? receivedId;
  bool cancelled = false;
  @override
  bool get supported => true;
  @override
  void cancel() {
    cancelled = true;
  }

  @override
  Future<Uint8List> download(
    String videoId,
    void Function(double?) progress,
  ) async {
    receivedId = videoId;
    progress(0.5);
    return Uint8List.fromList([0x49, 0x44, 0x33, 0]);
  }
}

void main() {
  test('Windows and Android download on device without using the shared Render extraction route', () async {
    final device = DeviceDownloaderSpy();
    final service = Mp3DownloadService(
      deviceDownloader: device,
      client: MockClient(
        (_) async =>
            throw StateError('Shared server must not receive the download'),
      ),
    );
    final result = await service.download(
      track: track('youtube:video:abcdefghijk'),
      baseUrl: 'https://backend.test',
      backend: ZynkBackendService(),
      onProgress: (_, _) {},
    );
    expect(result, [0x49, 0x44, 0x33, 0]);
    expect(device.receivedId, 'abcdefghijk');
    service.cancel();
    expect(device.cancelled, true);
  });
  test('downloads the exact YouTube ID and validates MP3 output', () async {
    final service = serverService(
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.queryParameters['videoId'], 'abcdefghijk');
        return http.Response.bytes([0x49, 0x44, 0x33, 0], 200);
      }),
    );
    addTearDown(service.cancel);
    expect(
      await service.download(
        track: track('youtube:video:abcdefghijk'),
        baseUrl: 'https://backend.test',
        backend: ZynkBackendService(),
        onProgress: (_, _) {},
      ),
      Uint8List.fromList([0x49, 0x44, 0x33, 0]),
    );
  });

  test(
    'rejects a successful HTML response instead of saving a fake MP3',
    () async {
      final service = serverService(
        client: MockClient(
          (_) async => http.Response('<html>oops</html>', 200),
        ),
      );
      addTearDown(service.cancel);
      await expectLater(
        service.download(
          track: track('youtube:video:abcdefghijk'),
          baseUrl: 'https://backend.test',
          backend: ZynkBackendService(),
          onProgress: (_, _) {},
        ),
        throwsA(isA<DownloadFailure>()),
      );
    },
  );

  test(
    'converts non-MP3 direct audio and propagates backend diagnostics',
    () async {
      var requests = 0;
      final service = serverService(
        client: MockClient((request) async {
          requests++;
          if (requests == 1) return http.Response('RIFFfake', 200);
          expect(request.url.path, '/api/download/convert');
          expect(request.body, 'RIFFfake');
          return http.Response('{"error":"FFmpeg ausente"}', 503);
        }),
      );
      addTearDown(service.cancel);
      await expectLater(
        service.download(
          track: track('https://audio.test/file.wav'),
          baseUrl: 'https://backend.test',
          backend: ZynkBackendService(),
          onProgress: (_, _) {},
        ),
        throwsA(
          isA<DownloadFailure>().having(
            (e) => e.message,
            'message',
            'FFmpeg ausente',
          ),
        ),
      );
      expect(requests, 2);
    },
  );

  test('cancellation prevents requests', () async {
    final service = serverService(
      client: MockClient((_) async => throw StateError('unexpected request')),
    );
    service.cancel();
    await expectLater(
      service.download(
        track: track('youtube:video:abcdefghijk'),
        baseUrl: 'https://backend.test',
        backend: ZynkBackendService(),
        onProgress: (_, _) {},
      ),
      throwsA(isA<DownloadCancelled>()),
    );
  });

  test('sanitizes filenames for Windows', () {
    expect(Mp3DownloadService.fileName(track('')), 'Artista - A_B_ C_.mp3');
  });
}
