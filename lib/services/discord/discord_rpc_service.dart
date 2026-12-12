import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import '../../core/models/track.dart';

/// Public Discord Application ID for "Zynk Music" (shows "Ouvindo Zynk Music").
const String kDiscordClientId = '1581293877225070715';

// Win32 kernel32.dll FFI signatures for Named Pipe IPC (\\.\pipe\discord-ipc-0)
typedef _CreateFileWNative = IntPtr Function(
  Pointer<Uint16> lpFileName,
  Uint32 dwDesiredAccess,
  Uint32 dwShareMode,
  Pointer<Void> lpSecurityAttributes,
  Uint32 dwCreationDisposition,
  Uint32 dwFlagsAndAttributes,
  IntPtr hTemplateFile,
);
typedef _CreateFileWDart = int Function(
  Pointer<Uint16> lpFileName,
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
typedef _GetProcessHeapNative = IntPtr Function();
typedef _GetProcessHeapDart = int Function();

/// Native zero-dependency Discord Rich Presence client for Windows Desktop.
/// Connects directly to Discord's local IPC Named Pipe (`\\.\pipe\discord-ipc-0`)
/// and sets a Listening (`type: 2`) activity with live progress bar & album art.
class DiscordRpcService {
  DiscordRpcService._();
  static final DiscordRpcService instance = DiscordRpcService._();

  static const int _invalidHandleValue = -1;
  static const int _genericRead = 0x80000000;
  static const int _genericWrite = 0x40000000;
  static const int _openExisting = 3;

  DynamicLibrary? _kernel32;
  _CreateFileWDart? _createFileW;
  _WriteFileDart? _writeFile;
  _ReadFileDart? _readFile;
  _PeekNamedPipeDart? _peekNamedPipe;
  _CloseHandleDart? _closeHandle;
  _GetProcessHeapDart? _getProcessHeap;
  _HeapAllocDart? _heapAlloc;
  _HeapFreeDart? _heapFree;

  int _pipeHandle = _invalidHandleValue;
  bool _handshakeDone = false;
  DateTime _lastConnectAttempt = DateTime.fromMillisecondsSinceEpoch(0);
  int _nonceCounter = 0;

  void _ensureWin32Loaded() {
    if (_kernel32 != null || !Platform.isWindows) return;
    final lib = DynamicLibrary.open('kernel32.dll');
    _kernel32 = lib;
    _createFileW = lib
        .lookupFunction<_CreateFileWNative, _CreateFileWDart>('CreateFileW');
    _writeFile =
        lib.lookupFunction<_WriteFileNative, _WriteFileDart>('WriteFile');
    _readFile = lib.lookupFunction<_ReadFileNative, _ReadFileDart>('ReadFile');
    _peekNamedPipe =
        lib.lookupFunction<_PeekNamedPipeNative, _PeekNamedPipeDart>(
      'PeekNamedPipe',
    );
    _closeHandle =
        lib.lookupFunction<_CloseHandleNative, _CloseHandleDart>('CloseHandle');
    _getProcessHeap =
        lib.lookupFunction<_GetProcessHeapNative, _GetProcessHeapDart>(
      'GetProcessHeap',
    );
    _heapAlloc =
        lib.lookupFunction<_HeapAllocNative, _HeapAllocDart>('HeapAlloc');
    _heapFree = lib.lookupFunction<_HeapFreeNative, _HeapFreeDart>('HeapFree');
  }

  Pointer<Uint8> _alloc(int bytes) {
    final heap = _getProcessHeap!();
    return _heapAlloc!(heap, 0x00000008, bytes); // HEAP_ZERO_MEMORY
  }

  void _free(Pointer<Void> ptr) {
    if (ptr.address == 0) return;
    _heapFree!(_getProcessHeap!(), 0, ptr);
  }

  Pointer<Uint16> _toUtf16(String s) {
    final units = s.codeUnits;
    final ptr = _alloc((units.length + 1) * 2).cast<Uint16>();
    for (var i = 0; i < units.length; i++) {
      ptr[i] = units[i];
    }
    ptr[units.length] = 0;
    return ptr;
  }

  bool _ensureConnected() {
    if (!Platform.isWindows) return false;
    if (_pipeHandle != _invalidHandleValue && _handshakeDone) return true;

    final now = DateTime.now();
    if (now.difference(_lastConnectAttempt).inSeconds < 5) return false;
    _lastConnectAttempt = now;

    try {
      _ensureWin32Loaded();
      _disconnect();

      for (var i = 0; i < 10; i++) {
        final pathPtr = _toUtf16(r'\\.\pipe\discord-ipc-' '$i');
        final handle = _createFileW!(
          pathPtr,
          _genericRead | _genericWrite,
          0,
          nullptr,
          _openExisting,
          0,
          0,
        );
        _free(pathPtr.cast());

        if (handle != _invalidHandleValue && handle != 0) {
          _pipeHandle = handle;
          final ok = _sendPacket(0, {
            'v': 1,
            'client_id': kDiscordClientId,
          });
          if (ok) {
            _handshakeDone = true;
            // Drain handshake reply non-blockingly after a tiny pause
            Future<void>.delayed(
              const Duration(milliseconds: 120),
              _drainAvailable,
            );
            return true;
          } else {
            _disconnect();
          }
        }
      }
    } catch (_) {
      _disconnect();
    }
    return false;
  }

  bool _sendPacket(int opcode, Map<String, dynamic> payload) {
    if (_pipeHandle == _invalidHandleValue) return false;
    try {
      final jsonBytes = utf8.encode(jsonEncode(payload));
      final totalLen = 8 + jsonBytes.length;
      final header = ByteData(8)
        ..setUint32(0, opcode, Endian.little)
        ..setUint32(4, jsonBytes.length, Endian.little);

      final buf = _alloc(totalLen);
      final writtenPtr = _alloc(4).cast<Uint32>();
      try {
        for (var i = 0; i < 8; i++) {
          buf[i] = header.getUint8(i);
        }
        for (var i = 0; i < jsonBytes.length; i++) {
          buf[8 + i] = jsonBytes[i];
        }
        final ok = _writeFile!(_pipeHandle, buf, totalLen, writtenPtr, nullptr);
        if (ok == 0 || writtenPtr.value != totalLen) {
          _disconnect();
          return false;
        }
        return true;
      } finally {
        _free(buf.cast());
        _free(writtenPtr.cast());
      }
    } catch (_) {
      _disconnect();
      return false;
    }
  }

  void _drainAvailable() {
    if (_pipeHandle == _invalidHandleValue) return;
    final availPtr = _alloc(4).cast<Uint32>();
    final readPtr = _alloc(4).cast<Uint32>();
    try {
      final peekOk = _peekNamedPipe!(
        _pipeHandle,
        nullptr,
        0,
        nullptr,
        availPtr,
        nullptr,
      );
      if (peekOk == 0) return;
      final avail = availPtr.value;
      if (avail > 0) {
        final toRead = avail.clamp(0, 8192);
        final buf = _alloc(toRead);
        try {
          _readFile!(_pipeHandle, buf, toRead, readPtr, nullptr);
        } finally {
          _free(buf.cast());
        }
      }
    } catch (_) {
    } finally {
      _free(availPtr.cast());
      _free(readPtr.cast());
    }
  }

  void _disconnect() {
    if (_pipeHandle != _invalidHandleValue) {
      try {
        _closeHandle?.call(_pipeHandle);
      } catch (_) {}
      _pipeHandle = _invalidHandleValue;
    }
    _handshakeDone = false;
  }

  /// Updates the user's Discord profile to show:
  /// "Ouvindo Zynk Music" + album artwork + track + artist + live progress bar.
  void updatePresence({
    required Track? track,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
  }) {
    if (!Platform.isWindows) return;
    if (track == null || !isPlaying) {
      clearPresence();
      return;
    }
    if (!_ensureConnected()) return;
    _drainAvailable();

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final posMs = position.inMilliseconds.clamp(0, 86400000);
    final durMs = (duration.inMilliseconds > 1000
            ? duration.inMilliseconds
            : track.durationMs)
        .clamp(1000, 86400000);

    final startSec = ((nowMs - posMs) / 1000).floor();
    final endSec = ((nowMs - posMs + durMs) / 1000).floor();

    final art = (track.artworkUrl != null &&
            track.artworkUrl!.startsWith('https://'))
        ? track.artworkUrl!
        : 'zynk_logo';

    final details = _clampText(track.title, 120);
    final stateText = _clampText(track.artist, 120);
    final albumText = _clampText(
      track.album.isNotEmpty ? track.album : 'Zynk Music',
      120,
    );

    final activity = <String, dynamic>{
      'type': 2, // Listening ("Ouvindo Zynk Music")
      'details': details,
      'state': stateText,
      'timestamps': {
        'start': startSec,
        'end': endSec,
      },
      'assets': {
        'large_image': art,
        'large_text': albumText,
        'small_image': 'zynk_logo',
        'small_text': 'Zynk Music',
      },
    };

    _sendPacket(1, {
      'cmd': 'SET_ACTIVITY',
      'args': {
        'pid': pid,
        'activity': activity,
      },
      'nonce': 'zynk_${++_nonceCounter}_$nowMs',
    });
  }

  void clearPresence() {
    if (!Platform.isWindows || _pipeHandle == _invalidHandleValue) return;
    _drainAvailable();
    _sendPacket(1, {
      'cmd': 'SET_ACTIVITY',
      'args': {
        'pid': pid,
        'activity': null,
      },
      'nonce': 'zynk_clear_${++_nonceCounter}',
    });
  }

  void dispose() {
    clearPresence();
    _disconnect();
  }

  String _clampText(String s, int maxLen) {
    final clean = s.trim();
    if (clean.length < 2) return '$clean ';
    return clean.length <= maxLen ? clean : '${clean.substring(0, maxLen - 1)}…';
  }
}
