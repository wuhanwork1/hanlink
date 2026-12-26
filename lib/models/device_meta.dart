/// 某台设备保存在本地的元数据（备注、分组、端口、密码、壁纸偏好等）。
class DeviceMeta {
  static const int defaultDirectPort = 21118;

  final String alias;
  final String group;
  final bool favorite;
  final bool hidden;
  final int port;
  final String password;
  final String note;
  final int wallpaperIndex;
  final String wallpaperPath;

  final String customAddress;
  final String customOs;
  final bool isCustom;

  const DeviceMeta({
    this.alias = '',
    this.group = '',
    this.favorite = false,
    this.hidden = false,
    this.port = defaultDirectPort,
    this.password = '',
    this.note = '',
    this.wallpaperIndex = 0,
    this.wallpaperPath = '',
    this.customAddress = '',
    this.customOs = 'windows',
    this.isCustom = false,
  });

  DeviceMeta copyWith({
    String? alias,
    String? group,
    bool? favorite,
    bool? hidden,
    int? port,
    String? password,
    String? note,
    int? wallpaperIndex,
    String? wallpaperPath,
    String? customAddress,
    String? customOs,
    bool? isCustom,
  }) {
    return DeviceMeta(
      alias: alias ?? this.alias,
      group: group ?? this.group,
      favorite: favorite ?? this.favorite,
      hidden: hidden ?? this.hidden,
      port: port ?? this.port,
      password: password ?? this.password,
      note: note ?? this.note,
      wallpaperIndex: wallpaperIndex ?? this.wallpaperIndex,
      wallpaperPath: wallpaperPath ?? this.wallpaperPath,
      customAddress: customAddress ?? this.customAddress,
      customOs: customOs ?? this.customOs,
      isCustom: isCustom ?? this.isCustom,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'alias': alias,
      'group': group,
      'favorite': favorite,
      'hidden': hidden,
      'port': port,
      'password': password,
      'note': note,
      'wallpaperIndex': wallpaperIndex,
      'wallpaperPath': wallpaperPath,
      'customAddress': customAddress,
      'customOs': customOs,
      'isCustom': isCustom,
    };
  }

  factory DeviceMeta.fromJson(Map<String, dynamic> json) {
    return DeviceMeta(
      alias: (json['alias'] as String?) ?? '',
      group: (json['group'] as String?) ?? '',
      favorite: (json['favorite'] as bool?) ?? false,
      hidden: (json['hidden'] as bool?) ?? false,
      port: (json['port'] as num?)?.toInt() ?? defaultDirectPort,
      password: (json['password'] as String?) ?? '',
      note: (json['note'] as String?) ?? '',
      wallpaperIndex: (json['wallpaperIndex'] as num?)?.toInt() ?? 0,
      wallpaperPath: (json['wallpaperPath'] as String?) ?? '',
      customAddress: (json['customAddress'] as String?) ?? '',
      customOs: (json['customOs'] as String?) ?? 'windows',
      isCustom: (json['isCustom'] as bool?) ?? false,
    );
  }
}
