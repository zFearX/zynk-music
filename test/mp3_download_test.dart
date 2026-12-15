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

class CandidateBackend extends ZynkBackendService {
  CandidateBackend(this.candidates);
  final List<String> candidates;
  int calls = 0;
  int? requestedDurationMs;

  @override
  Future<List<String>> resolveYouTubeCandidates({
    required String baseUrl,
    required String title,
    required String artist,
    String album = '',
    int durationMs = 0,
  }) async {
    calls++;
    requestedDurationMs = durationMs;
    return candidates;
  }
}

void main() {
  for (final source in [MusicSource.catalog, MusicSource.spotify]) {
    test(
      '$source preview URL resolves full audio instead of downloading the preview',
      () async {
        final device = DeviceDownloaderSpy();
        final backend = CandidateBackend(['abcdefghijk']);
        final service = Mp3DownloadService(
          deviceDownloader: device,
          client: MockClient(
            (_) async => throw StateError('Preview URL must not be fetched'),
          ),
        );
        addTearDown(service.cancel);
        final result = await service.download(
          track: track('https://preview.test/30-seconds.mp3')
              .copyWith(source: source, durationMs: 202000),
          baseUrl: 'https://backend.test',
          backend: backend,
          onProgress: (_, _) {},
        );
        expect(result, [0x49, 0x44, 0x33, 0]);
        expect(backend.calls, 1);
        expect(backend.requestedDurationMs, 202000);
        expect(device.receivedId, 'abcdefghijk');
      },
    );
  }

  test('unresolved catalog audio fails without falling back to a 30-second preview', () async {
    final device = DeviceDownloaderSpy();
    final backend = CandidateBackend([]);
    var previewRequests = 0;
    final service = Mp3DownloadService(
      deviceDownloader: device,
      client: MockClient((_) async {
        previewRequests++;
        return http.Response.bytes([0x49, 0x44, 0x33, 0], 200);
      }),
    );
    addTearDown(service.cancel);
    await expectLater(
      service.download(
        track: track('https://preview.test/30-seconds.mp3')
            .copyWith(source: MusicSource.catalog),
        baseUrl: 'https://backend.test',
        backend: backend,
        onProgress: (_, _) {},
      ),
      throwsA(isA<DownloadFailure>()),
    );
    expect(previewRequests, 0);
    expect(device.receivedId, isNull);
  });

  test(
    'catalog preview uses the active full video without resolving again',
    () async {
      final device = DeviceDownloaderSpy();
      final backend = CandidateBackend([]);
      final service = Mp3DownloadService(
        deviceDownloader: device,
        client: MockClient(
          (_) async => throw StateError('Preview URL must not be fetched'),
        ),
      );
      addTearDown(service.cancel);
      await service.download(
        track: track('https://preview.test/30-seconds.mp3')
            .copyWith(source: MusicSource.catalog),
        activeVideoId: 'abcdefghijk',
        baseUrl: 'https://backend.test',
        backend: backend,
        onProgress: (_, _) {},
      );
      expect(device.receivedId, 'abcdefghijk');
      expect(backend.calls, 0);
    },
  );

  test(
    'creator audio retains its original direct file even with catalog source',
    () async {
      final backend = CandidateBackend([]);
      final device = DeviceDownloaderSpy();
      final service = Mp3DownloadService(
        deviceDownloader: device,
        client: MockClient((request) async {
          expect(request.url.toString(), 'https://audio.test/original.mp3');
          return http.Response.bytes([0x49, 0x44, 0x33, 1], 200);
        }),
      );
      addTearDown(service.cancel);
      expect(
        await service.download(
          track: track('https://audio.test/original.mp3')
              .copyWith(id: 'creator_test', source: MusicSource.catalog),
          baseUrl: 'https://backend.test',
          backend: backend,
          onProgress: (_, _) {},
        ),
        [0x49, 0x44, 0x33, 1],
      );
      expect(backend.calls, 0);
      expect(device.receivedId, isNull);
    },
  );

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
