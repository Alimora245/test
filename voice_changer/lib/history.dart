import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'settings.dart';

/// One finished video in "My videos".
class HistoryItem {
  const HistoryItem({required this.path, required this.created, required this.label});

  final String path;
  final DateTime created;

  /// Effect name (e.g. "robot") or "ai".
  final String label;

  Map<String, Object> toJson() =>
      {'path': path, 'created': created.toIso8601String(), 'label': label};

  static HistoryItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final path = json['path'], created = json['created'], label = json['label'];
    if (path is! String || created is! String || label is! String) return null;
    final date = DateTime.tryParse(created);
    if (date == null) return null;
    return HistoryItem(path: path, created: date, label: label);
  }

  static List<HistoryItem> decode(String text) {
    try {
      final list = jsonDecode(text);
      if (list is! List) return [];
      return [for (final j in list) ?fromJson(j)];
    } on FormatException {
      return [];
    }
  }

  static String encode(List<HistoryItem> items) =>
      jsonEncode([for (final i in items) i.toJson()]);
}

/// Keeps copies of finished videos in the app's documents folder.
class History {
  History(this.settings);

  final Settings settings;

  /// Newest first; videos whose file is gone are left out.
  List<HistoryItem> get items => [
        for (final i in HistoryItem.decode(settings.historyJson))
          if (File(i.path).existsSync()) i,
      ];

  Future<HistoryItem> add(String video, String label) async {
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/history');
    await dir.create(recursive: true);
    final now = DateTime.now();
    final copy = await File(video).copy('${dir.path}/voice_${now.millisecondsSinceEpoch}.mp4');
    final item = HistoryItem(path: copy.path, created: now, label: label);
    settings.historyJson = HistoryItem.encode([item, ...items]);
    return item;
  }

  Future<void> remove(HistoryItem item) async {
    settings.historyJson =
        HistoryItem.encode([for (final i in items) if (i.path != item.path) i]);
    final f = File(item.path);
    if (await f.exists()) await f.delete();
  }
}
