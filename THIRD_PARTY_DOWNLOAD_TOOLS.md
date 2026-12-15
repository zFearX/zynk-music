# Download engine components

Android FFmpeg compatibility: libwebp 1.6.0 is rebuilt from official commit
`4fa21912338357f89e4fd51cf2368325b59e9bd9` with 16 KB ELF alignment. The NDK C++
shared runtime is packaged and copied with the rebuilt codecs into the app-private
FFmpeg runtime. Source/build pin: `android/app/src/main/cpp/DownloadRuntimeVersions.cmake`.
libwebp and LLVM libc++ license texts are included in `third_party/download_licenses`.

The download runs on the user's device. No browser cookies are collected or uploaded.
Versions, official URLs and SHA256 checksums are pinned in `scripts/download-tools.lock.json`.

- yt-dlp 2026.12.12: https://github.com/yt-dlp/yt-dlp/tree/2026.12.12 (Unlicense; bundled executable includes third-party components, see upstream licensing).
- QuickJS-NG 0.18.0: https://github.com/quickjs-ng/quickjs/tree/v0.18.0 (MIT).
- FFmpeg 9.1 essentials Windows build: https://github.com/GyanD/codexffmpeg/releases/tag/9.1 (GPL build; upstream source: https://ffmpeg.org/download.html#get-sources).
- Android library and FFmpeg wrapper 0.18.1: https://github.com/yausername/youtubedl-android/tree/0.18.1 (GPL-3.0).

These components retain their upstream licenses. Their versioned upstream repositories contain the corresponding source, notices and build instructions.
