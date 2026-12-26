import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'media_image.dart';

bool get hasFileActions =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<void> _send(
  BuildContext context,
  String method,
  Future<Uint8List> data,
) async {
  String? message;
  try {
    final bytes = await data;
    if (!context.mounted) return;
    final saved = await const MethodChannel('flow/files')
        .invokeMethod<bool>(method, bytes);
    if (saved == true && method != 'share') {
      message = method == 'backup' ? '收藏和草稿已导出' : '图片已保存';
    }
  } on PlatformException catch (e) {
    message = e.message ?? '操作失败';
  } catch (e) {
    message = mediaErrorText(e);
  }
  if (context.mounted && message != null) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

Future<void> exportCollections(BuildContext context, AppState state) => _send(
  context,
  'backup',
  Future.value(utf8.encode(state.exportCollections())),
);

Future<void> exportImage(
  BuildContext context,
  String method,
  String url,
  MediaAuth auth,
) => _send(context, method, CommunityImageLoader.load(url, auth));
