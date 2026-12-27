import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

const flowVersion = '0.3.5-preview.8';
const _channel = MethodChannel('flow/update');
const _repo = 'determine123/shuiyuan-flow';

List<int>? _parts(String version) {
  final m = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:-preview\.(\d+))?$')
      .firstMatch(version);
  if (m == null) return null;
  return [
    for (int i = 1; i <= 3; i++) int.parse(m[i]!),
    if (m[4] == null) 1 else 0,
    int.parse(m[4] ?? '0'),
  ];
}

bool newerFlowVersion(String candidate, String current) {
  final a = _parts(candidate), b = _parts(current);
  if (a == null || b == null) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

typedef UpdateInfo = ({Map release, String source});

Map _latest(String body) {
  Map? result;
  for (final r in jsonDecode(body) as List) {
    final tag = r['tag_name'];
    if (r['draft'] == true ||
        tag is! String ||
        !tag.startsWith('v') ||
        _parts(tag) == null ||
        (result != null && !newerFlowVersion(tag, result['tag_name'])))
      continue;
    for (final a in r['assets']) {
      if (a['name'] != 'shuiyuan-flow-$tag-arm64.apk') continue;
      final size = a['size'];
      if (size is! int ||
          size < 1 ||
          size > 200 * 1024 * 1024 ||
          !RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(a['digest'] ?? ''))
        throw const FormatException();
      result = {
        'tag_name': tag,
        'body': r['body'] as String? ?? '',
        'assets': [a],
      };
      break;
    }
  }
  if (result == null) throw const FormatException();
  return result;
}

Future<UpdateInfo> checkFlowUpdate(http.Client client) async {
  final prefs = await SharedPreferences.getInstance();
  final now = DateTime.now().millisecondsSinceEpoch;
  final query = {'t': '$now'};
  final sources = {
    '源流官网': Uri.https(
      'determine123.github.io',
      '/shuiyuan-flow/update.json',
      query,
    ),
    '仓库清单': Uri.https(
      'raw.githubusercontent.com',
      '/$_repo/main/website/update.json',
      query,
    ),
    'GitHub API': Uri.https('api.github.com', '/repos/$_repo/releases'),
  };
  var limited = (prefs.getInt('flow.apiRetry') ?? 0) > now;
  for (final e in sources.entries) {
    final api = e.key == 'GitHub API';
    if (api && limited) continue;
    try {
      final response = await client
          .get(e.value, headers: {'User-Agent': 'Shuiyuan-Flow'})
          .timeout(const Duration(seconds: 6));
      if (api && [403, 429].contains(response.statusCode)) {
        limited = true;
        final reset = int.tryParse(response.headers['x-ratelimit-reset'] ?? '');
        final delay =
            int.tryParse(response.headers['retry-after'] ?? '') ?? 900;
        await prefs.setInt(
          'flow.apiRetry',
          reset != null && reset * 1000 > now
              ? reset * 1000
              : now + delay * 1000,
        );
      }
      if (response.statusCode != 200) continue;
      final release = _latest(utf8.decode(response.bodyBytes));
      try {
        await prefs.setString('flow.manifest', jsonEncode([release]));
      } catch (_) {}
      return (release: release, source: e.key);
    } on Exception {
      continue;
    } on TypeError {
      continue;
    }
  }
  final saved = prefs.getString('flow.manifest');
  if (saved != null) return (release: _latest(saved), source: '本地缓存');
  if (limited) throw const HttpException('官网暂不可用，GitHub 已限流，请稍后重试');
  throw const FormatException();
}

/// 每次重连都重新读取磁盘长度。用户暂停或离开后不再发起请求。
Future<void> retryTransfer(
  Future<void> Function() attempt, {
  required bool Function() cancelled,
  required void Function(int) onRetry,
  Future<void> Function(int, int)? waitForRetry,
  Duration delay = const Duration(seconds: 1),
}) async {
  for (var n = 0; !cancelled(); n++) {
    try {
      await attempt();
      return;
    } on Exception catch (e) {
      if (cancelled()) return;
      if (n >= 4 ||
          !(e is TimeoutException ||
              e is SocketException ||
              e is http.ClientException))
        rethrow;
      onRetry(n + 1);
      if (cancelled()) return;
      if (waitForRetry != null) {
        await waitForRetry(n + 1, 1 << n);
      } else {
        await Future<void>.delayed(delay * (1 << n));
      }
    }
  }
}

/// 仅在服务器确认分段范围后追加。返回全量数据时逐段核对已有内容，避免清空断点。
Future<void> downloadUpdate(
  http.Client client,
  Uri url,
  File temp,
  int size,
  void Function(int) progress, {
  bool Function()? cancelled,
  void Function(bool resumed)? onResponse,
}) async {
  var offset = await temp.exists() ? await temp.length() : 0;
  if (offset == size) {
    progress(size);
    return;
  }
  if (offset > size) offset = 0;
  if (cancelled?.call() == true) return;
  while (offset < size) {
    final request = http.Request('GET', url);
    if (offset > 0) request.headers['Range'] = 'bytes=$offset-';
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 20));
    if (cancelled?.call() == true) {
      await response.stream.listen(null).cancel();
      return;
    }
    if ([408, 500, 502, 503, 504].contains(response.statusCode)) {
      await response.stream.listen(null).cancel();
      throw http.ClientException('下载服务暂不可用');
    }
    final prefix = response.statusCode == 200 ? offset : 0;
    var end = size;
    if (response.statusCode == 200) {
      offset = 0;
    } else if (response.statusCode == 206) {
      final match = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$')
          .firstMatch(response.headers['content-range'] ?? '');
      if (match == null ||
          int.tryParse(match[1]!) != offset ||
          int.tryParse(match[3]!) != size ||
          int.parse(match[2]!) < offset ||
          int.parse(match[2]!) >= size) {
        await response.stream.listen(null).cancel();
        throw const HttpException('续传区间异常，已保留进度');
      }
      end = int.parse(match[2]!) + 1;
    } else {
      await response.stream.listen(null).cancel();
      throw HttpException('下载响应无效（HTTP ${response.statusCode}），已保留进度');
    }
    if ((response.contentLength != null &&
            response.contentLength != end - offset) ||
        (response.headers['content-type'] ?? '').toLowerCase().contains(
          'text/html',
        )) {
      await response.stream.listen(null).cancel();
      throw const HttpException('安装包响应异常，已保留进度');
    }
    onResponse?.call(offset > 0);
    RandomAccessFile? sink, reader;
    try {
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 25),
      )) {
        if (cancelled?.call() == true) return;
        if (chunk.isEmpty) continue;
        if (offset + chunk.length > end) throw const FormatException();
        var skip = 0;
        if (offset < prefix) {
          reader ??= await temp.open();
          skip = (prefix - offset).clamp(0, chunk.length);
          if (!listEquals(await reader.read(skip), chunk.sublist(0, skip))) {
            throw const HttpException('已有数据与安装包不一致，请清除下载进度后重试');
          }
          offset += skip;
          if (offset == prefix) {
            await reader.close();
            reader = null;
          }
          if (skip == chunk.length) continue;
        }
        sink ??= await temp.open(
          mode: offset > 0 ? FileMode.append : FileMode.write,
        );
        await sink.writeFrom(chunk, skip);
        offset += chunk.length - skip;
        if (cancelled?.call() == true) return;
        progress(offset);
        if (cancelled?.call() == true) return;
      }
    } finally {
      await reader?.close();
      await sink?.close();
    }
    if (offset != end) throw http.ClientException('下载提前结束');
  }
}

class UpdatePage extends StatefulWidget {
  const UpdatePage({super.key});
  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> {
  final client = http.Client();
  String source = '', status = '正在检查更新…', version = '', digest = '', notes = '';
  int size = 0, received = 0;
  bool busy = true, ready = false;
  File? file;
  File get partial => File('${file!.path}.$digest.part');
  bool downloading = false, paused = false;
  http.Client? transfer;
  Completer<void>? wake;
  void wakeRetry() {
    final w = wake;
    if (w != null && !w.isCompleted) w.complete();
  }

  Future<void> waitRetry(int attempt, int seconds) async {
    final w = Completer<void>();
    wake = w;
    try {
      for (
        var left = seconds;
        left > 0 && mounted && !paused && !w.isCompleted;
        left--
      ) {
        setState(() => status = '连接中断，$left 秒后自动续传（$attempt/4）');
        await Future.any([
          w.future,
          Future<void>.delayed(const Duration(seconds: 1)),
        ]);
      }
    } finally {
      wake = null;
      if (mounted && !paused) setState(() => status = '正在重新连接…');
    }
  }

  @override
  void initState() {
    super.initState();
    check();
  }

  @override
  void dispose() {
    wakeRetry();
    transfer?.close();
    client.close();
    super.dispose();
  }

  Future<void> check() async {
    setState(() {
      busy = true;
      version = '';
      source = '';
      received = 0;
      ready = false;
      status = '正在检查更新…';
    });
    try {
      final info = await checkFlowUpdate(client);
      if (!mounted) return;
      source = info.source;
      final best = info.release['tag_name'] as String;
      if (!newerFlowVersion(best, flowVersion)) {
        status = source == '本地缓存' ? '无法联网确认最新版本，请稍后重试' : '已是最新可用版本';
        return;
      }
      final chosen = info.release['assets'][0];
      notes = info.release['body'];
      digest = (chosen['digest'] as String).substring(7);
      size = chosen['size'];
      file = File((await _channel.invokeMethod<String>('path'))!);
      version = best;
      ready =
          await file!.exists() &&
          await file!.length() == size &&
          await File('${file!.path}.digest').exists() &&
          await File('${file!.path}.digest').readAsString() == digest;
      received = await partial.exists() ? await partial.length() : 0;
      if (received > size) received = 0;
      status = ready
          ? '已缓存更新，可继续安装'
          : received > 0
          ? '发现未完成的下载'
          : '发现新版本';
    } on HttpException catch (e) {
      status = e.message;
    } catch (_) {
      status = '检查失败，请检查网络后重试';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> install() async {
    setState(() {
      busy = true;
      paused = false;
      downloading = !ready;
      status = ready ? '正在校验…' : '正在下载…';
    });
    try {
      final target = file!;
      if (!ready) {
        final url = Uri.https(
          'github.com',
          '/$_repo/releases/download/$version/shuiyuan-flow-$version-arm64.apk',
        );
        await retryTransfer(
          () async {
            transfer?.close();
            transfer = http.Client();
            final clock = Stopwatch()..start();
            await downloadUpdate(
              transfer!,
              url,
              partial,
              size,
              (n) {
                if (!mounted || paused) throw const FormatException();
                if (received == 0 ||
                    n == size ||
                    clock.elapsedMilliseconds >= 150) {
                  clock.reset();
                  setState(() => received = n);
                }
              },
              cancelled: () => paused || !mounted,
              onResponse: (resumed) {
                setState(() {
                  status = resumed
                      ? '正在断点续传…'
                      : received > 0
                      ? '服务器返回完整文件，正在核对已有进度…'
                      : '正在下载…';
                });
              },
            );
          },
          cancelled: () => paused || !mounted,
          onRetry: (_) => transfer?.close(),
          waitForRetry: waitRetry,
        );
        if (!mounted || paused) return;
        setState(() => downloading = false);
        await partial.rename(target.path);
        await File('${target.path}.digest').writeAsString(digest);
        ready = true;
      }
      if (!mounted) return;
      setState(() {
        downloading = false;
        status = '正在校验安装包…';
      });
      final launched = await _channel.invokeMethod<bool>('install', {
        'version': version.substring(1),
        'digest': digest,
      });
      status = launched == true ? '请在系统安装窗口确认' : '允许源流安装应用后，返回点「继续安装」';
    } on PlatformException catch (e) {
      status = e.message ?? '安装失败';
      if (status.contains('校验失败') || status.contains('无法识别')) {
        ready = false;
        received = 0;
        final marker = File('${file!.path}.digest');
        if (await marker.exists()) await marker.delete();
      }
    } on http.ClientException {
      status = '连接中断，请检查网络后继续下载';
    } on TimeoutException {
      status = '连接超时，重试时将尝试续传';
    } on HttpException catch (e) {
      status = e.message;
    } on FileSystemException {
      status = '无法写入安装包，请检查剩余空间';
    } catch (_) {
      status = '下载失败，请检查网络与存储空间后重试';
    } finally {
      transfer?.close();
      transfer = null;
      downloading = false;
      if (!ready) {
        try {
          received = await partial.exists() ? await partial.length() : 0;
          if (received > size) received = 0;
        } on FileSystemException {
          received = 0;
        }
      }
      if (paused) status = received > 0 ? '已暂停，进度已保存' : '已暂停，尚未收到数据';
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('应用更新')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(Icons.system_update_rounded, size: 58),
        const SizedBox(height: 18),
        const Center(child: Text('源流 · 当前版本 $flowVersion')),
        const SizedBox(height: 20),
        if (source.isNotEmpty)
          Center(
            child: Text(source == '本地缓存' ? '网络检查失败，显示上次结果' : '版本来源 · $source'),
          ),
        if (!busy && version.isNotEmpty)
          TextButton(onPressed: check, child: const Text('重新联网检查')),
        Text(status, textAlign: TextAlign.center),
        if (version.isNotEmpty)
          Center(
            child: Text('$version · ${(size / 1048576).toStringAsFixed(1)} MB'),
          ),
        const SizedBox(height: 16),
        if (!ready && received > 0 && size > 0)
          Center(
            child: Text(
              '${(received * 100 / size).clamp(0, 100).toStringAsFixed(1)}% · ${(received / 1048576).toStringAsFixed(1)} MB',
            ),
          ),
        if (!busy && !ready && received > 0) ...[
          LinearProgressIndicator(value: received / size),
          TextButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('清除下载进度？'),
                  content: const Text('仅移除本次更新的临时文件，保留应用数据。'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('取消'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('清除'),
                    ),
                  ],
                ),
              );
              if (ok != true || !mounted) return;
              setState(() => busy = true);
              try {
                if (await partial.exists()) await partial.delete();
                received = 0;
                status = '已清除进度，可重新下载';
              } on FileSystemException {
                status = '清除失败，请稍后重试';
              } finally {
                if (mounted) setState(() => busy = false);
              }
            },
            child: const Text('清除下载进度'),
          ),
        ],
        if (wake != null && !paused)
          FilledButton.tonal(onPressed: wakeRetry, child: const Text('立即重连')),
        if (downloading)
          TextButton(
            onPressed: paused
                ? null
                : () {
                    setState(() => paused = true);
                    wakeRetry();
                    transfer?.close();
                  },
            child: Text(paused ? '正在暂停…' : '暂停下载'),
          ),
        if (busy)
          LinearProgressIndicator(value: received > 0 ? received / size : null)
        else
          FilledButton(
            onPressed: version.isEmpty ? check : install,
            child: Text(
              version.isEmpty
                  ? '重新检查'
                  : ready
                  ? '继续安装'
                  : received == size
                  ? '校验并安装'
                  : received > 0
                  ? '继续下载'
                  : '下载并安装',
            ),
          ),
        const SizedBox(height: 18),
        const Text(
          '优先从源流官网检查更新，从 GitHub 下载。下载完成后校验文件和应用签名，安装需系统确认。网络中断最多自动重连四次。暂停或离开后可回来继续，服务器不支持续传时重新传输并核对已有数据。',
        ),
        if (version.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 20), child: Text(notes)),
      ],
    ),
  );
}
