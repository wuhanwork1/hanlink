import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/theme.dart';
import '../services/rustdesk_service.dart';
import 'wallpaper_painter.dart';

/// 壁纸选择器：6 款内置壁纸缩略块 + 桌面端自定义本地图片。
class WallpaperPicker extends StatefulWidget {
  final int selectedIndex;
  final String imagePath;
  final ValueChanged<int> onIndexChanged;
  final ValueChanged<String> onPathChanged;

  const WallpaperPicker({
    super.key,
    required this.selectedIndex,
    required this.imagePath,
    required this.onIndexChanged,
    required this.onPathChanged,
  });

  @override
  State<WallpaperPicker> createState() => _WallpaperPickerState();
}

class _WallpaperPickerState extends State<WallpaperPicker> {
  bool _picking = false;

  Future<void> _pickFile() async {
    setState(() => _picking = true);
    final path = await RustDeskService().pickWallpaperFile();
    if (mounted) {
      setState(() => _picking = false);
      if (path != null && path.isNotEmpty) widget.onPathChanged(path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('卡片封面壁纸',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: p.textMain)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: <Widget>[
            for (var i = 0; i < kWallpaperPresets.length; i++)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  widget.onPathChanged('');
                  widget.onIndexChanged(i);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 78,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color:
                          widget.imagePath.isEmpty && widget.selectedIndex == i
                              ? p.primary
                              : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: Column(
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: SizedBox(
                          height: 36,
                          width: double.infinity,
                          child: WallpaperPreview(presetIndex: i),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        kWallpaperPresets[i].name,
                        style: TextStyle(fontSize: 10, color: p.textSub),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (PlatformEnv.isDesktopNative &&
            !PlatformEnv.isFlutterTest) ...<Widget>[
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  widget.imagePath.isEmpty
                      ? '也可使用本机上的图片作为封面壁纸'
                      : '当前自定义：${widget.imagePath}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: p.textSub),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _picking ? null : _pickFile,
                icon: const Icon(Icons.image_outlined, size: 16),
                label: Text(_picking ? '选择中…' : '选择图片'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
