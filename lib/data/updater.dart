import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// Fixés par la CI. Zéro pour une compilation locale : pas de mise à jour proposée.
const int currentBuild = int.fromEnvironment('BUILD_NUMBER');
const String currentVersion = String.fromEnvironment('VERSION_NAME', defaultValue: 'développement');

const _latest = 'https://api.github.com/repos/RBonilauri/virtualBinder/releases/latest';

class AppRelease {
  const new({required this.build, required this.version, required this.url, required this.sha256});

  /// Une release GitHub « v1.0.0-12 » avec un fichier .apk. Null si elle n'a pas cette forme.
  static AppRelease? parse(String source) {
    try {
      final j = jsonDecode(source) as Map<String, dynamic>;
      final tag = RegExp(r'^v([\d.]+)-(\d+)$').firstMatch(j['tag_name'] as String)!;
      final apk = (j['assets'] as List).cast<Map<String, dynamic>>().firstWhere(
        (a) => (a['name'] as String).endsWith('.apk'),
      );
      return AppRelease(
        build: int.parse(tag[2]!),
        version: tag[1]!,
        url: apk['browser_download_url'] as String,
        sha256: (apk['digest'] as String).replaceFirst('sha256:', ''),
      );
    } on Object {
      return null;
    }
  }

  final int build;
  final String version;
  final String url;
  final String sha256;
}

enum UpdateStep { idle, checking, upToDate, available, downloading, installing, checkFailed, installFailed }

typedef UpdateState = ({UpdateStep step, AppRelease? release, double progress, bool hidden});

class Updater extends Notifier<UpdateState> {
  new({this.installed = currentBuild});

  final int installed;
  static const _window = MethodChannel('virtualbinder/window');

  @override
  UpdateState build() => (step: UpdateStep.idle, release: null, progress: 0, hidden: false);

  bool get busy => state.step == UpdateStep.checking || state.step == UpdateStep.downloading;

  void _set(UpdateStep step, {AppRelease? release, double progress = 0, bool hidden = false}) =>
      state = (step: step, release: release ?? state.release, progress: progress, hidden: hidden);

  /// À l'ouverture : rien ne s'affiche en cas d'échec.
  Future<void> checkQuietly() async {
    if (installed == 0) return;
    await check();
    if (state.step == UpdateStep.checkFailed) _set(UpdateStep.idle);
  }

  Future<void> check() async {
    if (busy) return;
    _set(UpdateStep.checking);
    try {
      final response = await http
          .get(Uri.parse(_latest), headers: {'Accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 404) return _set(UpdateStep.upToDate);
      if (response.statusCode != 200) throw http.ClientException('HTTP ${response.statusCode}');
      final found = AppRelease.parse(utf8.decode(response.bodyBytes));
      if (found == null) throw const FormatException('Release illisible');
      if (found.build > installed) {
        _set(UpdateStep.available, release: found);
      } else {
        _set(UpdateStep.upToDate);
      }
    } on Exception {
      _set(UpdateStep.checkFailed);
    }
  }

  Future<void> install() async {
    final target = state.release;
    if (target == null || busy) return;
    _set(UpdateStep.downloading);
    try {
      final file = await _download(target);
      final digest = await sha256.bind(file.openRead()).first;
      if (digest.toString() != target.sha256) throw const FormatException('Fichier abîmé');
      final result = await OpenFilex.open(file.path, type: 'application/vnd.android.package-archive');
      if (result.type != ResultType.done) return _set(UpdateStep.installFailed);
      _set(UpdateStep.installing);
      // Comme dans Ma jungle : sinon l'ancienne fiche reste en double après « Ouvrir ».
      unawaited(_window.invokeMethod<void>('leave').catchError((Object _) {}));
    } on Exception {
      _set(UpdateStep.installFailed);
    }
  }

  Future<File> _download(AppRelease release) async {
    final file = File('${(await getTemporaryDirectory()).path}/virtualbinder.apk');
    final client = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', Uri.parse(release.url)))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) throw http.ClientException('HTTP ${response.statusCode}');
      final total = response.contentLength ?? 0;
      var received = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) _set(UpdateStep.downloading, progress: received / total);
        }
      } finally {
        await sink.close();
      }
    } finally {
      client.close();
    }
    return file;
  }

  void hide() => _set(state.step, hidden: true);
}

final updaterProvider = NotifierProvider<Updater, UpdateState>(Updater.new);
