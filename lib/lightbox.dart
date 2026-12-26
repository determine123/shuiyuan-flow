import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'media_image.dart';
import 'file_actions.dart';

/// 灯箱里的一张图片：地址与可选说明文字（来自 Markdown 的 alt / title）。
class LightboxImage {
  final String url;
  final String? alt;
  const LightboxImage(this.url, {this.alt});
}

/// 打开全屏图片灯箱：黑底淡入、左右滑动切换、双指或双击缩放、右上角关闭。
///
/// [images] 为空时直接返回；[initialIndex] 越界会被收敛到合法范围。
Future<void> openImageLightbox(
  BuildContext context,
  List<LightboxImage> images, {
  int initialIndex = 0,
  MediaAuth auth = MediaAuth.none,
}) {
  if (images.isEmpty) return Future.value();
  final start = initialIndex < 0
      ? 0
      : (initialIndex >= images.length ? images.length - 1 : initialIndex);
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      barrierDismissible: true,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (context, animation, secondaryAnimation) =>
          _ImageLightbox(images: images, initialIndex: start, auth: auth),
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

class _ImageLightbox extends StatefulWidget {
  final List<LightboxImage> images;
  final int initialIndex;
  final MediaAuth auth;
  const _ImageLightbox({
    required this.images,
    required this.initialIndex,
    this.auth = MediaAuth.none,
  });

  @override
  State<_ImageLightbox> createState() => _ImageLightboxState();
}

class _ImageLightboxState extends State<_ImageLightbox> {
  late final PageController _pages = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int delta) {
    final total = widget.images.length;
    if (total < 2) return;
    final next = (_index + delta + total) % total;
    _pages.animateToPage(
      next,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _navButton(
    Key key,
    IconData icon,
    String tooltip,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: IconButton(
        key: key,
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, size: 30, color: Colors.white),
        style: IconButton.styleFrom(backgroundColor: Colors.black45),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.images.length;
    final label = (widget.images[_index].alt ?? '').trim();
    return Focus(
      autofocus: true,
      // 桌面端键盘：← / → 与两侧按钮一致循环切换；其余按键（含 Esc）继续冒泡给路由关闭。
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent || total < 2) {
          return KeyEventResult.ignored;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          _go(-1);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
          _go(1);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Material(
        key: const Key('image-lightbox'),
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _pages,
              itemCount: total,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => _ZoomableImage(
                key: ValueKey('lightbox-page-$i'),
                image: widget.images[i],
                auth: widget.auth,
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${_index + 1} / $total',
                          key: const Key('lightbox-counter'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (label.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ] else
                        const Spacer(),
                      if (hasFileActions && widget.images[_index].url.startsWith('http'))
                        PopupMenuButton<String>(
                          tooltip: '图片操作',
                          icon: const Icon(Icons.more_vert, color: Colors.white),
                          onSelected: (method) => exportImage(context, method,
                              widget.images[_index].url, widget.auth),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'save', child: Text('保存图片')),
                            PopupMenuItem(value: 'share', child: Text('分享图片')),
                          ],
                        ),
                      IconButton(
                        key: const Key('lightbox-close'),
                        tooltip: '关闭',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (total > 1) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: _navButton(
                  const Key('lightbox-prev'),
                  Icons.chevron_left_rounded,
                  '上一张',
                  () => _go(-1),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: _navButton(
                  const Key('lightbox-next'),
                  Icons.chevron_right_rounded,
                  '下一张',
                  () => _go(1),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 单张图片：支持双指缩放（1×–4×）、放大后拖动平移、双击在原始与 2.5× 间切换。
class _ZoomableImage extends StatefulWidget {
  final LightboxImage image;
  final MediaAuth auth;
  const _ZoomableImage({
    super.key,
    required this.image,
    this.auth = MediaAuth.none,
  });

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage> {
  final TransformationController _transform = TransformationController();
  bool _zoomed = false;
  Offset _doubleTapAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransform);
  }

  @override
  void dispose() {
    _transform.removeListener(_onTransform);
    _transform.dispose();
    super.dispose();
  }

  void _onTransform() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _zoomed && mounted) setState(() => _zoomed = zoomed);
  }

  void _toggleZoom() {
    if (_zoomed) {
      _transform.value = Matrix4.identity();
      return;
    }
    const scale = 2.5;
    final p = _doubleTapAt;
    _transform.value = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, p.dx * (1 - scale))
      ..setEntry(1, 3, p.dy * (1 - scale));
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (details) => _doubleTapAt = details.localPosition,
      onDoubleTap: _toggleZoom,
      child: InteractiveViewer(
        transformationController: _transform,
        minScale: 1,
        maxScale: 4,
        // 未放大时把横向拖动让给 PageView 切换图片；放大后再接管平移。
        panEnabled: _zoomed,
        child: SizedBox.expand(
          child: _LightboxImageView(
            url: widget.image.url,
            auth: widget.auth,
          ),
        ),
      ),
    );
  }
}

/// 灯箱单张图片：站内图片带凭据加载；失败时显示原因并可点击重试。
class _LightboxImageView extends StatefulWidget {
  final String url;
  final MediaAuth auth;
  const _LightboxImageView({required this.url, required this.auth});

  @override
  State<_LightboxImageView> createState() => _LightboxImageViewState();
}

class _LightboxImageViewState extends State<_LightboxImageView> {
  int _attempt = 0;

  void _retry() => setState(() => _attempt += 1);

  @override
  Widget build(BuildContext context) {
    final provider = imageProviderFor(
      widget.url,
      widget.auth,
      attempt: _attempt,
    );
    return Image(
      key: ValueKey('${widget.url}#$_attempt'),
      image: provider,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        final total = progress.expectedTotalBytes;
        return Center(
          child: SizedBox(
            width: 30,
            height: 30,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: Colors.white70,
              value: total == null || total <= 0
                  ? null
                  : progress.cumulativeBytesLoaded / total,
            ),
          ),
        );
      },
      errorBuilder: (context, error, stackTrace) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.broken_image_outlined,
              size: 42,
              color: Colors.white38,
            ),
            const SizedBox(height: 10),
            const Text(
              '图片加载失败',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              mediaErrorText(error),
              style: const TextStyle(color: Colors.white38, fontSize: 12),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('lightbox-retry'),
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('重试'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white30),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
