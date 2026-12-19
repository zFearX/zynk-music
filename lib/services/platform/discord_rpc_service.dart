import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io' show Platform, pid;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/track.dart';

/// Public Discord Application ID (not a secret — safe to embed in client apps).
/// Set via `--dart-define=ZYNK_DISCORD_APP_ID=...` or update [_defaultDiscordAppId].
const String _defaultDiscordAppId = '1581293877225070715';
const String kDiscordAppId = String.fromEnvironment(
  'ZYNK_DISCORD_APP_ID',
  defaultValue: _defaultDiscordAppId,
);

const String _zynkIconUrl =
    'https://zynk-music.onrender.com/assets/zynk_icon.png?v=15';

// Win32 constants for Named Pipe IPC
const int _genericRead = 0x80000000;
const int _genericWrite = 0x40000000;
const int _openExisting = 3;
const int _invalidHandleValue = -1;
const int _heapZeroMemory = 0x00000008;

typedef _CreateFileANative = IntPtr Function(
  Pointer<Uint8> lpFileName,
  Uint32 dwDesiredAccess,
  Uint32 dwShareMode,
  Pointer<Void> lpSecurityAttributes,
  Uint32 dwCreationDisposition,
  Uint32 dwFlagsAndAttributes,
  IntPtr hTemplateFile,
);
typedef _CreateFileADart = int Function(
  Pointer<Uint8> lpFileName,
  int dwDesiredAccess,
  int dwShareMode,
  Pointer<Void> lpSecurityAttributes,
  int dwCreationDisposition,
  int dwFlagsAndAttributes,
  int hTemplateFile,
);

typedef _WriteFileNative = Int32 Function(
  IntPtr hFile,
  Pointer<Uint8> lpBuffer,
  Uint32 nNumberOfBytesToWrite,
  Pointer<Uint32> lpNumberOfBytesWritten,
  Pointer<Void> lpOverlapped,
);
typedef _WriteFileDart = int Function(
  int hFile,
  Pointer<Uint8> lpBuffer,
  int nNumberOfBytesToWrite,
  Pointer<Uint32> lpNumberOfBytesWritten,
  Pointer<Void> lpOverlapped,
);

typedef _ReadFileNative = Int32 Function(
  IntPtr hFile,
  Pointer<Uint8> lpBuffer,
  Uint32 nNumberOfBytesToRead,
  Pointer<Uint32> lpNumberOfBytesRead,
  Pointer<Void> lpOverlapped,
);
typedef _ReadFileDart = int Function(
  int hFile,
  Pointer<Uint8> lpBuffer,
  int nNumberOfBytesToRead,
  Pointer<Uint32> lpNumberOfBytesRead,
  Pointer<Void> lpOverlapped,
);

typedef _PeekNamedPipeNative = Int32 Function(
  IntPtr hNamedPipe,
  Pointer<Void> lpBuffer,
  Uint32 nBufferSize,
  Pointer<Uint32> lpBytesRead,
  Pointer<Uint32> lpTotalBytesAvail,
  Pointer<Uint32> lpBytesLeftThisMessage,
);
typedef _PeekNamedPipeDart = int Function(
  int hNamedPipe,
  Pointer<Void> lpBuffer,
  int nBufferSize,
  Pointer<Uint32> lpBytesRead,
  Pointer<Uint32> lpTotalBytesAvail,
  Pointer<Uint32> lpBytesLeftThisMessage,
);

typedef _CloseHandleNative = Int32 Function(IntPtr hObject);
typedef _CloseHandleDart = int Function(int hObject);

typedef _GetProcessHeapNative = IntPtr Function();
typedef _GetProcessHeapDart = int Function();

typedef _HeapAllocNative = Pointer<Uint8> Function(
  IntPtr hHeap,
  Uint32 dwFlags,
  IntPtr dwBytes,
);
typedef _HeapAllocDart = Pointer<Uint8> Function(
  int hHeap,
  int dwFlags,
  int dwBytes,
);

typedef _HeapFreeNative = Int32 Function(
  IntPtr hHeap,
  Uint32 dwFlags,
  Pointer<Void> lpMem,
);
typedef _HeapFreeDart = int Function(
  int hHeap,
  int dwFlags,
  Pointer<Void> lpMem,
);

/// Zero-dependency native Windows Discord Rich Presence client via Named Pipe.
/// Fails completely silently when Discord Desktop is not running or on non-Windows.
class DiscordRpcService {
  DiscordRpcService();

  DynamicLibrary? _kernel32;
  _CreateFileADart? _createFileA;
  _WriteFileDart? _writeFile;
  _ReadFileDart? _readFile;
  _PeekNamedPipeDart? _peekNamedPipe;
  _CloseHandleDart? _closeHandle;
  _GetProcessHeapDart? _getProcessHeap;
  _HeapAllocDart? _heapAlloc;
  _HeapFreeDart? _heapFree;

  int _pipeHandle = _invalidHandleValue;
  bool _initialized = false;
  bool _ffiReady = false;
  int _nonceCounter = 0;

  Track? _lastTrack;
  bool _lastIsPlaying = false;
  Duration _lastPosition = Duration.zero;
  Timer? _reconnectTimer;

  bool get isEnabled => Platform.isWindows && kDiscordAppId.trim().isNotEmpty;

  void start() {
    if (!isEnabled) return;
    _initFfi();
    _ensureConnected();
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!_initialized) {
        if (_ensureConnected() && _lastTrack != null) {
          _sendActivity(_lastTrack, _lastIsPlaying, _lastPosition);
        }
      } else {
        _drainIncoming();
      }
    });
  }

  void updatePresence(Track? track, bool isPlaying, Duration position) {
    _lastTrack = track;
    _lastIsPlaying = isPlaying;
    _lastPosition = position;
    if (!isEnabled) return;
    if (!_ensureConnected()) return;
    _sendActivity(track, isPlaying, position);
  }

  void dispose() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _disconnect();
  }

  void _initFfi() {
    if (_ffiReady || !Platform.isWindows) return;
    try {
      final k32 = DynamicLibrary.open('kernel32.dll');
      _kernel32 = k32;
      _createFileA =
          k32.lookupFunction<_CreateFileANative, _CreateFileADart>('CreateFileA');
      _writeFile =
          k32.lookupFunction<_WriteFileNative, _WriteFileDart>('WriteFile');
      _readFile = k32.lookupFunction<_ReadFileNative, _ReadFileDart>('ReadFile');
      _peekNamedPipe =
          k32.lookupFunction<_PeekNamedPipeNative, _PeekNamedPipeDart>(
        'PeekNamedPipe',
      );
      _closeHandle =
          k32.lookupFunction<_CloseHandleNative, _CloseHandleDart>('CloseHandle');
      _getProcessHeap =
          k32.lookupFunction<_GetProcessHeapNative, _GetProcessHeapDart>(
        'GetProcessHeap',
      );
      _heapAlloc =
          k32.lookupFunction<_HeapAllocNative, _HeapAllocDart>('HeapAlloc');
      _heapFree = k32.lookupFunction<_HeapFreeNative, _HeapFreeDart>('HeapFree');
      _ffiReady = true;
    } catch (_) {
      _ffiReady = false;
    }
  }

  Pointer<Uint8> _allocBytes(Uint8List data) {
    final heap = _getProcessHeap!();
    final ptr = _heapAlloc!(heap, _heapZeroMemory, data.length);
    if (ptr.address != 0) {
      ptr.asTypedList(data.length).setAll(0, data);
    }
    return ptr;
  }

  void _freePtr(Pointer<NativeType> ptr) {
    if (ptr.address == 0) return;
    final heap = _getProcessHeap!();
    _heapFree!(heap, 0, ptr.cast<Void>());
  }

  bool _ensureConnected() {
    if (!isEnabled) return false;
    if (_initialized && _pipeHandle != _invalidHandleValue) return true;
    _initFfi();
    if (!_ffiReady || _kernel32 == null) return false;

    for (var i = 0; i < 10; i++) {
      final pathBytes = Uint8List.fromList(
        ascii.encode('\\\\.\\pipe\\discord-ipc-$i\x00'),
      );
      final pathPtr = _allocBytes(pathBytes);
      if (pathPtr.address == 0) return false;
      final handle = _createFileA!(
        pathPtr,
        _genericRead | _genericWrite,
        0,
        nullptr,
        _openExisting,
        0,
        0,
      );
      _freePtr(pathPtr);

      if (handle != _invalidHandleValue && handle != 0) {
        _pipeHandle = handle;
        final ok = _sendFrame(0, {
          'v': 1,
          'client_id': kDiscordAppId.trim(),
        });
        if (ok) {
          _initialized = true;
          _drainIncoming();
          return true;
        }
        _disconnect();
      }
    }
    return false;
  }

  bool _sendFrame(int opcode, Map<String, dynamic> payload) {
    if (_pipeHandle == _invalidHandleValue || !_ffiReady) return false;
    try {
      final jsonBytes = utf8.encode(jsonEncode(payload));
      final frame = Uint8List(8 + jsonBytes.length);
      final header = ByteData.sublistView(frame, 0, 8);
      header.setUint32(0, opcode, Endian.little);
      header.setUint32(4, jsonBytes.length, Endian.little);
      frame.setRange(8, frame.length, jsonBytes);

      final bufPtr = _allocBytes(frame);
      final writtenPtr = _allocBytes(Uint8List(4));
      if (bufPtr.address == 0 || writtenPtr.address == 0) {
        _freePtr(bufPtr);
        _freePtr(writtenPtr);
        return false;
      }

      final ok = _writeFile!(
        _pipeHandle,
        bufPtr,
        frame.length,
        writtenPtr.cast<Uint32>(),
        nullptr,
      );
      _freePtr(bufPtr);
      _freePtr(writtenPtr);

      if (ok == 0) {
        _disconnect();
        return false;
      }
      return true;
    } catch (_) {
      _disconnect();
      return false;
    }
  }

  void _drainIncoming() {
    if (_pipeHandle == _invalidHandleValue || !_ffiReady) return;
    try {
      final availPtr = _allocBytes(Uint8List(4));
      if (availPtr.address == 0) return;
      final peekOk = _peekNamedPipe!(
        _pipeHandle,
        nullptr,
        0,
        nullptr,
        availPtr.cast<Uint32>(),
        nullptr,
      );
      final avail = availPtr.cast<Uint32>().value;
      _freePtr(availPtr);
      if (peekOk == 0) {
        _disconnect();
        return;
      }
      if (avail > 0) {
        final toRead = avail > 4096 ? 4096 : avail;
        final readBuf = _allocBytes(Uint8List(toRead));
        final readCount = _allocBytes(Uint8List(4));
        if (readBuf.address != 0 && readCount.address != 0) {
          _readFile!(
            _pipeHandle,
            readBuf,
            toRead,
            readCount.cast<Uint32>(),
            nullptr,
          );
        }
        _freePtr(readBuf);
        _freePtr(readCount);
      }
    } catch (_) {
      _disconnect();
    }
  }

  void _sendActivity(Track? track, bool isPlaying, Duration position) {
    _nonceCounter += 1;
    final nonce = 'zynk_${DateTime.now().millisecondsSinceEpoch}_$_nonceCounter';

    if (track == null) {
      _sendFrame(1, {
        'cmd': 'SET_ACTIVITY',
        'args': {
          'pid': pid,
          'activity': {
            'type': 2,
            'details': 'Explorando o Zynk Music',
            'state': 'Pronto para ouvir música',
            'assets': {
              'large_image': _zynkIconUrl,
              'large_text': 'Zynk Music',
            },
          },
        },
        'nonce': nonce,
      });
      _drainIncoming();
      return;
    }

    final title = track.title.trim().isEmpty ? 'Zynk Music' : track.title.trim();
    final artist = track.artist.trim().isEmpty ? 'Artista' : track.artist.trim();
    final cover = (track.artworkUrl ?? '').trim();
    final hasValidCover =
        cover.startsWith('https://') || cover.startsWith('http://');

    final activity = <String, dynamic>{
      'type': 2, // Listening to Zynk Music
      'details': title.length > 120 ? '${title.substring(0, 117)}...' : title,
      'state': isPlaying
          ? (artist.length > 120 ? '${artist.substring(0, 117)}...' : artist)
          : 'Pausado • $artist',
      'assets': {
        'large_image': hasValidCover ? cover : _zynkIconUrl,
        'large_text':
            track.album.trim().isNotEmpty ? track.album.trim() : 'Zynk Music',
        if (hasValidCover) 'small_image': _zynkIconUrl,
        if (hasValidCover) 'small_text': 'Zynk Music',
      },
      'buttons': [
        {
          'label': 'Ouvir no Zynk Music',
          'url':
              'https://zynk-music.onrender.com/app?playTitle=${Uri.encodeQueryComponent(title)}&playArtist=${Uri.encodeQueryComponent(artist)}',
        },
      ],
    };

    if (isPlaying && track.durationMs > 0) {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final posSec = position.inSeconds.clamp(0, track.durationMs ~/ 1000);
      final durSec = track.durationMs ~/ 1000;
      activity['timestamps'] = {
        'start': nowSec - posSec,
        'end': nowSec + (durSec - posSec),
      };
    }

    _sendFrame(1, {
      'cmd': 'SET_ACTIVITY',
      'args': {
        'pid': pid,
        'activity': activity,
      },
      'nonce': nonce,
    });
    _drainIncoming();
  }

  void _disconnect() {
    if (_pipeHandle != _invalidHandleValue && _pipeHandle != 0 && _closeHandle != null) {
      try {
        _closeHandle!(_pipeHandle);
      } catch (_) {}
    }
    _pipeHandle = _invalidHandleValue;
    _initialized = false;
  }
}

final discordRpcProvider = Provider<DiscordRpcService>((ref) {
  final svc = DiscordRpcService();
  svc.start();
  ref.onDispose(svc.dispose);
  return svc;
});
