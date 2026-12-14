import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// أغنية واحدة زي ما بترجع من يوتيوب.
class Track {
  final String id;
  final String title;
  final String artist;
  final int duration; // ثواني
  final int views;
  final String thumb;
  final String? localPath; // لو محفوظة أوفلاين

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.duration,
    required this.views,
    required this.thumb,
    this.localPath,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'duration': duration,
        'views': views,
        'thumb': thumb,
        'localPath': localPath,
      };

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        id: j['id'] as String,
        title: (j['title'] ?? '') as String,
        artist: (j['artist'] ?? '') as String,
        duration: (j['duration'] ?? 0) as int,
        views: (j['views'] ?? 0) as int,
        thumb: (j['thumb'] ?? '') as String,
        localPath: j['localPath'] as String?,
      );

  Track copyWith({String? localPath}) => Track(
        id: id,
        title: title,
        artist: artist,
        duration: duration,
        views: views,
        thumb: thumb,
        localPath: localPath ?? this.localPath,
      );

  String get durationText {
    final m = duration ~/ 60;
    final s = duration % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

class Playlist {
  String name;
  List<Track> tracks;
  Playlist({required this.name, List<Track>? tracks}) : tracks = tracks ?? [];

  Map<String, dynamic> toJson() =>
      {'name': name, 'tracks': tracks.map((t) => t.toJson()).toList()};

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        name: j['name'] as String,
        tracks: (j['tracks'] as List? ?? [])
            .map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// كل التعامل مع yt-dlp على الجهاز (بحث/استخراج/تنزيل) عبر قنوات المنصة.
class YtService {
  static const _ch = MethodChannel('sada/yt');
  static const _dlEvents = EventChannel('sada/dl');
  static final YtService I = YtService._();
  YtService._();

  final _progress = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get progress => _progress.stream;
  bool _bound = false;

  void bind() {
    if (_bound) return;
    _bound = true;
    _dlEvents.receiveBroadcastStream().listen((e) {
      if (e is Map) _progress.add(Map<String, dynamic>.from(e));
    });
  }

  Future<List<Track>> search(String query, {int limit = 20}) async {
    bind();
    final res = await _ch.invokeMethod<List<dynamic>>('search', {
      'query': query,
      'limit': limit,
    });
    return (res ?? [])
        .map((e) => Track.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// بيرجّع رابط الصوت المباشر (للتشغيل من غير تنزيل).
  Future<String> directUrl(String id) async {
    bind();
    final res = await _ch.invokeMethod<String>('extract', {'id': id});
    if (res == null || res.isEmpty) throw Exception('مفيش رابط صوت');
    return res;
  }

  Future<String> download(Track t, String dir) async {
    bind();
    final path = await _ch.invokeMethod<String>('download', {
      'id': t.id,
      'dir': dir,
    });
    if (path == null) throw Exception('التنزيل فشل');
    return path;
  }
}

/// المشغل: قائمة انتظار + تكرار + عشوائي + مستوى صوت.
class PlayerService {
  static final PlayerService I = PlayerService._();
  PlayerService._();

  final AudioPlayer player = AudioPlayer();
  final List<Track> queue = [];
  int index = -1;
  int repeatMode = 0; // 0 off, 1 all, 2 one
  bool shuffle = false;

  final _current = StreamController<Track?>.broadcast();
  Stream<Track?> get currentStream => _current.stream;
  Track? get current => (index >= 0 && index < queue.length) ? queue[index] : null;

  Future<void> playTrack(Track t, List<Track> list) async {
    if (list.isNotEmpty) {
      queue
        ..clear()
        ..addAll(list);
      index = queue.indexWhere((e) => e.id == t.id);
      if (index < 0) {
        queue.insert(0, t);
        index = 0;
      }
    } else if (queue.isEmpty) {
      queue.add(t);
      index = 0;
    }
    await _load();
  }

  Future<void> _load() async {
    final t = current;
    if (t == null) return;
    _current.add(t);
    try {
      if (t.localPath != null && File(t.localPath!).existsSync()) {
        await player.setFilePath(t.localPath!);
      } else {
        final url = await YtService.I.directUrl(t.id);
        await player.setUrl(url);
      }
      await player.play();
    } catch (e) {
      // مفيش نت أو الرابط فشل: نبلغ الواجهة
      _current.add(t);
      rethrow;
    }
  }

  int _nextIndex(int step) {
    if (queue.isEmpty) return -1;
    if (shuffle) {
      if (queue.length == 1) return 0;
      var i = DateTime.now().microsecondsSinceEpoch % queue.length;
      if (i == index) i = (i + 1) % queue.length;
      return i;
    }
    var i = index + step;
    if (i >= queue.length) i = repeatMode == 1 ? 0 : -1;
    if (i < 0 && repeatMode == 1) i = queue.length - 1;
    return i;
  }

  Future<void> next({int step = 1}) async {
    final i = _nextIndex(step);
    if (i < 0) {
      await player.pause();
      return;
    }
    index = i;
    await _load();
  }

  Future<void> toggle() async {
    if (player.playing) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  void cycleRepeat() => repeatMode = (repeatMode + 1) % 3;
  void toggleShuffle() => shuffle = !shuffle;
}

/// التخزين المحلي: مفضلة، قوائم تشغيل، وفهرس التنزيلات.
class Store {
  static final Store I = Store._();
  Store._();

  SharedPreferences? _p;
  List<Track> favorites = [];
  List<Playlist> playlists = [];
  List<Track> downloads = [];
  List<String> recent = [];

  bool getFlag(String k, {bool def = false}) {
    try {
      return _p?.getBool('f_$k') ?? def;
    } catch (_) {
      return def;
    }
  }

  Future<void> setFlag(String k, bool v) async {
    try {
      await _p?.setBool('f_$k', v);
    } catch (_) {}
  }

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    favorites = _readList('fav');
    downloads = _readList('dl');
    playlists = (_p!.getStringList('pl') ?? [])
        .map((s) => Playlist.fromJson(Map<String, dynamic>.from(jsonDecode(s))))
        .toList();
    recent = _p!.getStringList('recent') ?? [];
  }

  List<Track> _readList(String key) => (_p!.getStringList(key) ?? [])
      .map((s) => Track.fromJson(Map<String, dynamic>.from(jsonDecode(s))))
      .toList();

  Future<void> _saveList(String key, List<Track> list) async {
    await _p!.setStringList(key, list.map((t) => jsonEncode(t.toJson())).toList());
  }

  bool isFav(String id) => favorites.any((t) => t.id == id);

  Future<void> toggleFav(Track t) async {
    if (isFav(t.id)) {
      favorites.removeWhere((e) => e.id == t.id);
    } else {
      favorites.insert(0, t);
    }
    await _saveList('fav', favorites);
  }

  bool isDownloaded(String id) => downloads.any((t) => t.id == id);

  Future<void> addDownload(Track t) async {
    downloads.removeWhere((e) => e.id == t.id);
    downloads.insert(0, t);
    await _saveList('dl', downloads);
  }

  Future<void> removeDownload(Track t) async {
    downloads.removeWhere((e) => e.id == t.id);
    await _saveList('dl', downloads);
    if (t.localPath != null) {
      final f = File(t.localPath!);
      if (f.existsSync()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> savePlaylists() async {
    await _p!.setStringList(
        'pl', playlists.map((p) => jsonEncode(p.toJson())).toList());
  }

  Future<void> addRecent(String q) async {
    recent.remove(q);
    recent.insert(0, q);
    if (recent.length > 6) recent = recent.sublist(0, 6);
    await _p!.setStringList('recent', recent);
  }

  Future<String> downloadsDir() async {
    final dir = await getApplicationSupportDirectory();
    final d = Directory('${dir.path}/audio');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d.path;
  }
}
