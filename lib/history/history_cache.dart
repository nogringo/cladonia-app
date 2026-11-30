import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'history_item.dart';

/// What the list showed last, so that it shows at once, even offline. Only
/// the engine of the app's window writes it.
abstract interface class HistoryCache {
  Future<List<HistoryItem>> load();
  Future<void> save(List<HistoryItem> items);
  Future<void> clear();
}

class FileHistoryCache implements HistoryCache {
  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/history.json');

  @override
  Future<List<HistoryItem>> load() async {
    final file = await _file();
    if (!await file.exists()) return [];
    try {
      final json = jsonDecode(await file.readAsString());
      if (json is! List<Object?>) return [];
      return [
        for (final item in json)
          if (item is Map<String, Object?>) ?_tryParse(item),
      ];
    } on FormatException {
      return [];
    }
  }

  @override
  Future<void> save(List<HistoryItem> items) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final next = File('${file.path}.next');
    await next.writeAsString(jsonEncode([for (final i in items) i.toJson()]));
    await next.rename(file.path);
  }

  @override
  Future<void> clear() async {
    final file = await _file();
    if (await file.exists()) await file.delete();
  }
}

HistoryItem? _tryParse(Map<String, Object?> json) {
  try {
    return HistoryItem.fromJson(json);
  } on FormatException {
    return null;
  }
}
