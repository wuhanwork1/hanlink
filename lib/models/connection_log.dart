/// 一次连接尝试的历史记录。
class ConnectionLogEntry {
  final DateTime time;
  final String address;
  final String name;
  final bool success;
  final String message;

  const ConnectionLogEntry({
    required this.time,
    required this.address,
    required this.name,
    required this.success,
    this.message = '',
  });

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'time': time.toIso8601String(),
      'address': address,
      'name': name,
      'success': success,
      'message': message,
    };
  }

  factory ConnectionLogEntry.fromJson(Map<String, dynamic> json) {
    return ConnectionLogEntry(
      time:
          DateTime.tryParse((json['time'] as String?) ?? '') ?? DateTime.now(),
      address: (json['address'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      success: (json['success'] as bool?) ?? false,
      message: (json['message'] as String?) ?? '',
    );
  }
}
