import 'dart:convert';
import 'dart:io';

// The locked flutter_inappwebview_android 1.1.3 uses an obsolete default
// ProGuard file. AGP 9 rejects it during configuration, before app compilation.
// Apply only this known two-line compatibility change after `flutter pub get`.
void main() {
  final config = File('.dart_tool/package_config.json').absolute;
  final data = jsonDecode(config.readAsStringSync()) as Map<String, dynamic>;
  final packages = (data['packages'] as List).cast<Map<String, dynamic>>();
  final plugin = packages.singleWhere(
    (entry) => entry['name'] == 'flutter_inappwebview_android',
  );
  final root = Directory.fromUri(
    config.uri.resolve(plugin['rootUri'] as String),
  ).uri;
  final pubspec = File.fromUri(root.resolve('pubspec.yaml')).readAsStringSync();
  if (!RegExp(r'^version:\s*1\.1\.3\s*$', multiLine: true).hasMatch(pubspec)) {
    throw StateError(
      'Review the WebView compatibility patch for the newly locked plugin version.',
    );
  }
  final gradle = File.fromUri(root.resolve('android/build.gradle'));
  final original = gradle.readAsStringSync();
  const before = "getDefaultProguardFile('proguard-android.txt')";
  const after = "getDefaultProguardFile('proguard-android-optimize.txt')";
  final occurrences = before.allMatches(original).length;
  if (occurrences == 0 && after.allMatches(original).length == 2) {
    stdout.writeln(
      'WebView 1.1.3 ProGuard compatibility patch already applied.',
    );
    return;
  }
  if (occurrences != 2) {
    throw StateError(
      'Unexpected WebView Gradle contents: expected two legacy ProGuard defaults.',
    );
  }
  gradle.writeAsStringSync(original.replaceAll(before, after));
  stdout.writeln('Updated the two WebView ProGuard defaults for AGP 9.');
}
