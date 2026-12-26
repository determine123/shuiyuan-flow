import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

const flowVersion = '0.3.5-preview.4';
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

/// 仅在服务器确认分段范围后追加。忽略 Range 返回 200 时从头写入。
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
  final request = http.Request('GET', url);
  if (offset > 0) request.headers['Range'] = 'bytes=$offset-';
  final response = await client
      .send(request)
      .timeout(const Duration(seconds: 20));
  if (cancelled?.call() == true) {
    await response.stream.listen(null).cancel();
    return;
  }
  if (response.statusCode == 200) {
    offset = 0;
  } else if (response.statusCode != 206 ||
      response.headers['content-range'] != 'bytes $offset-${size - 1}/$size') {
    await response.stream.listen(null).cancel();
    if (response.statusCode == 416) {
      if (await temp.exists()) await temp.delete();
    }
    throw HttpException('下载响应无效（HTTP ${response.statusCode}），请重试');
  }
  onResponse?.call(offset > 0);
  final sink = temp.openWrite(
    mode: offset > 0 ? FileMode.append : FileMode.write,
  );
  try {
    await sink.addStream(
      response.stream.timeout(const Duration(seconds: 25)).map((chunk) {
        offset += chunk.length;
        if (offset > size) throw const FormatException();
        progress(offset);
        return chunk;
      }),
    );
  } finally {
    await sink.close();
  }
  if (offset != size) throw const FormatException();
}

class UpdatePage extends StatefulWidget {
  const UpdatePage({super.key});
  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> {
  final client = http.Client();
  String status = '正在检查 GitHub 发布版本…', version = '', digest = '', notes = '';
  int size = 0, received = 0;
  bool busy = true, ready = false;
  File? file;
  File get partial => File('${file!.path}.$digest.part');
  bool downloading = false, paused = false;
  http.Client? transfer;

  @override
  void initState() {
    super.initState();
    check();
  }

  @override
  void dispose() {
    transfer?.close();
    client.close();
    super.dispose();
  }

  Future<void> check() async {
    setState(() {
      busy = true;
      version = '';
      ready = false;
      status = '正在检查更新…';
    });
    try {
      final response = await client
          .get(
            Uri.https('api.github.com', '/repos/$_repo/releases'),
            headers: {'User-Agent': 'Shuiyuan-Flow'},
          )
          .timeout(const Duration(seconds: 18));
      if (response.statusCode == 403 || response.statusCode == 429) {
        status = 'GitHub 请求受限，请稍后重试';
        return;
      }
      if (response.statusCode != 200) throw const FormatException();
      String best = flowVersion;
      Map? chosen;
      for (final r in jsonDecode(utf8.decode(response.bodyBytes)) as List) {
        final tag = r['tag_name'] as String;
        if (r['draft'] == true ||
            !tag.startsWith('v') ||
            !newerFlowVersion(tag, best))
          continue;
        for (final asset in r['assets']) {
          if (asset['name'] == 'shuiyuan-flow-$tag-arm64.apk') {
            chosen = asset;
            best = tag;
            notes = r['body'] ?? '';
            break;
          }
        }
      }
      if (chosen == null) {
        status = '已是最新可用版本';
        return;
      }
      digest = (chosen['digest'] ?? '').toString();
      size = chosen['size'] as int;
      if (!RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest) ||
          size < 1 ||
          size > 200 * 1024 * 1024) {
        status = '版本缺少有效校验信息，已停止更新';
        return;
      }
      digest = digest.substring(7);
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
        transfer = http.Client();
        await downloadUpdate(
          transfer!,
          url,
          partial,
          size,
          (n) {
            if (!mounted || paused) throw const FormatException();
            setState(() => received = n);
          },
          cancelled: () => paused || !mounted,
          onResponse: (resumed) {
            setState(() {
              status = resumed
                  ? '正在断点续传…'
                  : received > 0
                  ? '服务器从头传输，正在重新下载…'
                  : '正在下载…';
              if (!resumed) received = 0;
            });
          },
        );
        if (!mounted || paused) return;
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
        if (downloading)
          TextButton(
            onPressed: paused
                ? null
                : () {
                    setState(() => paused = true);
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
                  : received > 0
                  ? '继续下载'
                  : '下载并安装',
            ),
          ),
        const SizedBox(height: 18),
        const Text(
          '从源流 GitHub 发布页获取正式版及预览版。下载完成后校验文件和应用签名，安装需系统确认。中断后可尝试续传，服务器不支持时从头下载。',
        ),
        if (version.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 20), child: Text(notes)),
      ],
    ),
  );
}
