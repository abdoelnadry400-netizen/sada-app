import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'services.dart';

// ===== التصميم الداكن من شاشات المستخدم =====
const kPage = Color(0xFF0F0F0F);
const kCard = Color(0xFF161616);
const kCard2 = Color(0xFF1C1C1C);
const kInk = Color(0xFFF5F5F5);
const kMuted = Color(0xFF9A9A9A);
const kLine = Color(0xFF242424);
const kPill = Color(0xFF2A2A2A);

/// سجل بسيط: بيحتفظ بآخر الأحداث في الذاكرة، وبيحاول يكتبها في ملف داخل مجلد التطبيق.
class AppLog {
  static final List<String> lines = <String>[];
  static String? _filePath;
  static bool _initTried = false;

  static final Set<String> _seen = <String>{};

  /// يسجّل مرة واحدة بس لكل مفتاح (عشان نبني سجل مفيد من غير سبام).
  static void once(String key, String msg) {
    if (_seen.add(key)) write(msg);
  }

  static void write(String msg) {
    final ts = DateTime.now().toIso8601String().substring(11, 19);
    final line = '$ts  $msg';
    lines.add(line);
    if (lines.length > 300) lines.removeAt(0);
    // ignore: avoid_print
    print('[esma3] $line');
    _flush();
  }

  static Future<void> _flush() async {
    try {
      if (!_initTried) {
        _initTried = true;
        final dir = await getApplicationDocumentsDirectory();
        _filePath = '${dir.path}/esma3_log.txt';
      }
      final path = _filePath;
      if (path == null) return;
      await File(path).writeAsString(lines.join('\n'), flush: true);
    } catch (_) {
      // لو الكتابة فشلت مفيش مشكلة، السجل في الذاكرة كفاية
    }
  }

  static Future<String> dump() async {
    final buf = StringBuffer();
    buf.writeln('esma3 log');
    buf.writeln('time: ${DateTime.now().toIso8601String()}');
    buf.writeln('---');
    for (final l in lines) {
      buf.writeln(l);
    }
    try {
      final dir = await getApplicationDocumentsDirectory();
      buf.writeln('--- file: ${dir.path}/esma3_log.txt');
    } catch (_) {}
    return buf.toString();
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // أي خطأ في الواجهة يتسجل بدل ما يقفل التطبيق
  ErrorWidget.builder = (FlutterErrorDetails details) {
    AppLog.write('WIDGET ERROR: ${details.exceptionAsString()}');
    return Container(
      color: kPage,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Text(
        'حصل خطأ في الشاشة دي.\n${details.exceptionAsString()}',
        textAlign: TextAlign.center,
        style: const TextStyle(color: kMuted, fontSize: 12),
      ),
    );
  };

  FlutterError.onError = (FlutterErrorDetails details) {
    AppLog.write('FLUTTER ERROR: ${details.exceptionAsString()}');
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    AppLog.write('UNCAUGHT: $error');
    return true;
  };

  appLogger = AppLog.write;
  runZonedGuarded(
    () {
      AppLog.write('app start');
      runApp(const SadaApp());
    },
    (Object error, StackTrace stack) {
      AppLog.write('ZONE ERROR: $error');
    },
  );
}

/// بيسجل كل انتقال بين الشاشات في السجل.
class LogNavObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    AppLog.write('route push: ${route.settings.name ?? route.runtimeType}');
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    AppLog.write('route pop: ${route.settings.name ?? route.runtimeType}');
    super.didPop(route, previousRoute);
  }
}

class SadaApp extends StatelessWidget {
  const SadaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'esma3',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kPage,
        colorScheme: const ColorScheme.dark(
          primary: kInk,
          secondary: kInk,
          surface: kCard,
        ),
        useMaterial3: true,
        fontFamily: 'Tajawal',
        splashFactory: NoSplash.splashFactory,
      ),
      navigatorObservers: [LogNavObserver()],
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox(),
      ),
      home: const HomeShell(),
    );
  }
}

/* ============================================================
   الهيكل
   ============================================================ */
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;
  int _tick = 0;
  String? _initError;
  final _searchKey = GlobalKey<SearchScreenState>();

  @override
  void initState() {
    super.initState();
    // مفيش أي تهيئة قبل أول إطار: التطبيق بيفتح فورًا وبعدها بنحمّل في الخلفية
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  Future<void> _init() async {
    AppLog.write('init: start');
    try {
      await _initInner();
    } catch (e) {
      AppLog.write('init: FATAL $e');
      if (mounted) setState(() => _initError = 'التهيئة فشلت: $e');
    }
  }

  Future<void> _initInner() async {
    try {
      YtService.I.bind();
      AppLog.write('init: channels bound');
    } catch (e) {
      AppLog.write('init: bind failed $e');
    }
    try {
      await Store.I.load().timeout(const Duration(seconds: 10));
      AppLog.write('init: store loaded');
    } catch (e) {
      AppLog.write('init: store failed $e');
      _initError = 'التخزين المحلي مش شغال';
    }
    if (!mounted) return;
    AppLog.write('init: done, rendering shell');
    setState(() => _tick++);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppLog.write('ui: shell frame drawn');
    });
  }

  void _openLog() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LogScreen()));
  }

  @override
  Widget build(BuildContext context) {
    AppLog.once('shell_build', 'ui: shell build');
    final pages = [
      const HomeScreen(),
      SearchScreen(key: _searchKey),
      const SettingsScreen(),
      const AboutScreen(),
    ];
    return Scaffold(
      backgroundColor: kPage,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            IndexedStack(key: ValueKey(_tick), index: tab, children: pages),
            if (_initError != null)
              Positioned(
                left: 12,
                right: 12,
                top: 6,
                child: GestureDetector(
                  onTap: _openLog,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                        color: kCard2, borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, size: 16, color: kMuted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('$_initError - دوس للسجل',
                              style: const TextStyle(fontSize: 11, color: kMuted)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Positioned(left: 0, right: 0, bottom: 0, child: const MiniPlayer()),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: GestureDetector(
                onLongPress: _openLog,
                child: SadaNav(
                  index: tab,
                  onTap: (i) {
                    setState(() => tab = i);
                    if (i == 1) _searchKey.currentState?.focusField();
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ============================================================
   الرئيسية
   ============================================================ */
const kCategories = <String, List<String>>{
  'الكل': ['عمرو دياب', 'تامر حسني', 'محمد حماقي', 'شيرين عبد الوهاب'],
  'هادي': ['موسيقى هادئة عربية', 'بيانو هادي', 'عود عربي'],
  'طرب': ['أم كلثوم', 'عبد الحليم حافظ', 'محمد عبد الوهاب'],
  'بوب': ['أنغام', 'نانسي عجرم', 'إليسا'],
  'تركيز': ['موسيقى تركيز', 'لو فاي', 'ambient study'],
};

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _cat = 'الكل';
  List<Track> _tracks = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load('الكل');
  }

  Future<void> _load(String cat) async {
    AppLog.write('home: load "$cat"');
    setState(() {
      _cat = cat;
      _loading = true;
      _error = null;
    });
    try {
      final terms = kCategories[cat] ?? const <String>[];
      final lists = await Future.wait(
          terms.map((t) => YtService.I.search(t, limit: 5).catchError((_) => <Track>[])));
      final out = <Track>[];
      final seen = <String>{};
      final maxLen = lists.fold<int>(0, (m, l) => l.length > m ? l.length : m);
      for (var i = 0; i < maxLen; i++) {
        for (final l in lists) {
          if (i < l.length && seen.add(l[i].id)) out.add(l[i]);
        }
      }
      AppLog.write('home: got ${out.length} tracks for "$cat"');
      if (!mounted) return;
      setState(() {
        _tracks = out;
        _loading = false;
        if (out.isEmpty) _error = 'مفيش نتايج. جرّب تاني أو بص على سجل التشخيص (ضغطة مطوّلة على التاب بار).';
      });
    } catch (e) {
      AppLog.write('home: load failed $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'مش قادر أجيب نتايج. اتأكد من النت وجرّب تاني.';
      });
    }
  }

  String get _greeting => DateTime.now().hour < 12 ? 'صباح الخير' : 'مساء الخير';

  @override
  Widget build(BuildContext context) {
    AppLog.once('home_build', 'ui: home build');
    final featured = _tracks.isNotEmpty ? _tracks.first : null;
    return RefreshIndicator(
      color: kInk,
      backgroundColor: kCard,
      onRefresh: () => _load(_cat),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 190),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_greeting,
                        style: const TextStyle(
                            fontSize: 26, fontWeight: FontWeight.w700, color: kInk)),
                    const SizedBox(height: 2),
                    const Text('تحب تسمع إيه النهارده؟',
                        style: TextStyle(fontSize: 13, color: kMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SearchPill(onTap: () => _searchKeyTap(context)),
          const SizedBox(height: 14),
          _Chips(items: kCategories.keys.toList(), active: _cat, onTap: _load),
          const SizedBox(height: 16),
          if (featured != null)
            FeaturedCard(
              track: featured,
              label: 'ألبوم جديد',
              onPlay: () => _play(featured, _tracks),
            ),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(color: kInk)),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Center(
                  child: Text(_error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: kMuted))),
            )
          else
            ..._tracks.map((t) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TrackRow(track: t, list: _tracks),
                )),
        ],
      ),
    );
  }

  void _searchKeyTap(BuildContext context) {
    // بينقل لتبويب البحث
    final shell = context.findAncestorStateOfType<_HomeShellState>();
    shell?.setState(() => shell.tab = 1);
  }

  void _play(Track t, List<Track> list) async {
    try {
      await PlayerService.I.playTrack(t, list);
    } catch (e) {
      if (mounted) {
        _snack(context, 'مش قادر يشغّل: $e');
      }
    }
  }
}

class _SearchPill extends StatelessWidget {
  final VoidCallback onTap;
  const _SearchPill({required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(27)),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(color: kCard2, shape: BoxShape.circle),
              child: const Icon(Icons.search, size: 20, color: kInk),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('دوّر على أغنية أو فنان',
                  style: TextStyle(fontSize: 14, color: kMuted)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chips extends StatelessWidget {
  final List<String> items;
  final String active;
  final ValueChanged<String> onTap;
  const _Chips({required this.items, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: items.map((label) {
          final on = label == active;
          return GestureDetector(
            onTap: () => onTap(label),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: on ? const Color(0xFF1F1F1F) : Colors.transparent,
                borderRadius: BorderRadius.circular(21),
              ),
              child: Text(label,
                  style: TextStyle(
                      fontSize: 14,
                      color: on ? kInk : kMuted,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// الكارت المميز: أسطوانة (فينيل) على اليمين + اسم الألبوم + زر تشغيل.
class FeaturedCard extends StatelessWidget {
  final Track track;
  final String label;
  final VoidCallback onPlay;
  const FeaturedCard({super.key, required this.track, required this.label, required this.onPlay});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 140,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(26)),
      child: Row(
        children: [
          SizedBox(width: 104, height: 104, child: CustomPaint(painter: _VinylPainter())),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: kMuted)),
                const SizedBox(height: 4),
                Text(track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700, color: kInk)),
                const SizedBox(height: 2),
                Text(track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 12, color: kMuted)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: onPlay,
            child: Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(color: kCard2, shape: BoxShape.circle),
              child: const Icon(Icons.play_arrow, color: kInk, size: 26),
            ),
          ),
        ],
      ),
    );
  }
}

class _VinylPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF1B1B1B));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF2C2C2C);
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(c, r * (0.62 + 0.075 * i), ring);
    }
    canvas.drawCircle(c, r * 0.46, Paint()..color = kInk);
    canvas.drawCircle(c, r * 0.11, Paint()..color = const Color(0xFF161616));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class TrackRow extends StatefulWidget {
  final Track track;
  final List<Track> list;
  final bool showDownload;
  const TrackRow({super.key, required this.track, required this.list, this.showDownload = true});

  @override
  State<TrackRow> createState() => _TrackRowState();
}

class _TrackRowState extends State<TrackRow> {
  StreamSubscription? _sub;
  double? _pct;

  @override
  void initState() {
    super.initState();
    _sub = YtService.I.progress.listen((e) {
      if (e['id'] == widget.track.id && mounted) {
        setState(() => _pct = (e['pct'] as num?)?.toDouble());
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _download() async {
    setState(() => _pct = 0);
    try {
      final dir = await Store.I.downloadsDir();
      final path = await YtService.I.download(widget.track, dir);
      await Store.I.addDownload(widget.track.copyWith(localPath: path));
      if (mounted) setState(() => _pct = null);
    } catch (e) {
      if (mounted) {
        setState(() => _pct = null);
        _snack(context, 'التنزيل فشل: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PlayerService.I;
    final isCurrent = p.current?.id == widget.track.id;
    final saved = Store.I.isDownloaded(widget.track.id);
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(26)),
      child: Row(
        children: [
          ClipOval(
            child: Image.network(widget.track.thumb,
                width: 52,
                height: 52,
                fit: BoxFit.cover,
                frameBuilder: (c, child, frame, sync) => frame == null
                    ? Container(
                        width: 52,
                        height: 52,
                        color: kCard2,
                        child: const Icon(Icons.music_note, color: kMuted, size: 22))
                    : child,
                errorBuilder: (_, __, ___) => Container(
                    width: 52,
                    height: 52,
                    color: kCard2,
                    child: const Icon(Icons.music_note, color: kMuted, size: 22))),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 4,
            child: GestureDetector(
              onTap: () => _play(context),
              behavior: HitTestBehavior.opaque,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(widget.track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
                  const SizedBox(height: 2),
                  Text(widget.track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: kMuted)),
                ],
              ),
            ),
          ),
          const Spacer(),
          if (widget.showDownload) ...[
            GestureDetector(
              onTap: saved ? null : _download,
              child: Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(color: kCard2, shape: BoxShape.circle),
                child: _pct != null
                    ? Center(
                        child: Text('${_pct!.toInt()}',
                            style: const TextStyle(fontSize: 10, color: kInk)))
                    : Icon(saved ? Icons.check : Icons.download,
                        size: 20, color: kInk),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => _play(context),
              child: Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(color: kCard2, shape: BoxShape.circle),
                child: Icon(isCurrent && p.player.playing ? Icons.pause : Icons.play_arrow,
                    size: 22, color: kInk),
              ),
            ),
          ] else
            GestureDetector(
              onTap: () => _play(context),
              child: Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(color: kCard2, shape: BoxShape.circle),
                child: Icon(isCurrent && p.player.playing ? Icons.pause : Icons.play_arrow,
                    size: 22, color: kInk),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _play(BuildContext context) async {
    final p = PlayerService.I;
    if (p.current?.id == widget.track.id) {
      await p.toggle();
      setState(() {});
      return;
    }
    try {
      await p.playTrack(widget.track, widget.list);
      setState(() {});
    } catch (e) {
      if (context.mounted) {
        _snack(context, 'مش قادر يشغّل: $e');
      }
    }
  }
}

/* ============================================================
   البحث
   ============================================================ */
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => SearchScreenState();
}

class SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  List<Track> _results = [];
  bool _loading = false;
  String? _error;
  String _filter = 'الكل';

  void focusField() => _focus.requestFocus();

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    if (q.trim().isEmpty) {
      setState(() {
        _results = [];
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final raw = q.trim();
    var query = raw;
    if (_filter == 'أغاني') query = '$raw song';
    if (_filter == 'ألبومات') query = '$raw album';
    if (_filter == 'فنانين') query = '$raw artist';
    try {
      final list = await YtService.I.search(query, limit: 25);
      await Store.I.addRecent(raw);
      if (!mounted) return;
      setState(() {
        _results = list;
        _loading = false;
        if (list.isEmpty) _error = 'مفيش نتايج للبحث ده.';
      });
    } catch (e) {
      AppLog.write('search "$q" failed: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'مش قادر أجيب نتايج. اتأكد من النت وجرّب تاني.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 190),
      children: [
        Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(27)),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: kCard2, shape: BoxShape.circle),
                child: const Icon(Icons.search, size: 20, color: kInk),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(fontSize: 14, color: kInk),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'دوّر على أغنية أو فنان',
                    hintStyle: TextStyle(fontSize: 14, color: kMuted),
                  ),
                  onSubmitted: _search,
                  onChanged: (v) {
                    setState(() {});
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 500), () {
                      if (v.trim().length >= 2) _search(v);
                    });
                  },
                ),
              ),
              if (_ctrl.text.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _ctrl.clear();
                    setState(() => _results = []);
                  },
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(color: kCard2, shape: BoxShape.circle),
                    child: const Icon(Icons.close, size: 16, color: kInk),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (Store.I.recent.isNotEmpty) ...[
          ...Store.I.recent.map((q) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GestureDetector(
                  onTap: () {
                    _ctrl.text = q;
                    _search(q);
                  },
                  child: Container(
                    height: 56,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration:
                        BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(26)),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration:
                              const BoxDecoration(color: kCard2, shape: BoxShape.circle),
                          child: const Icon(Icons.history, size: 17, color: kInk),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(q,
                              style: const TextStyle(fontSize: 15, color: kInk)),
                        ),
                      ],
                    ),
                  ),
                ),
              )),
          const SizedBox(height: 6),
        ],
        _Chips(
          items: const ['الكل', 'أغاني', 'ألبومات', 'فنانين'],
          active: _filter,
          onTap: (v) {
            setState(() => _filter = v);
            if (_ctrl.text.trim().length >= 2) _search(_ctrl.text);
          },
        ),
        const SizedBox(height: 14),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator(color: kInk)),
          )
        else if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Center(child: Text(_error!, style: const TextStyle(color: kMuted))),
          )
        else
          ..._results.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TrackRow(track: t, list: _results, showDownload: false),
              )),
      ],
    );
  }
}

/* ============================================================
   التنزيلات
   ============================================================ */
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  int _bytes = 0;

  @override
  void initState() {
    super.initState();
    _calc();
  }

  Future<void> _calc() async {
    var total = 0;
    for (final t in Store.I.downloads) {
      if (t.localPath != null) {
        final f = File(t.localPath!);
        if (f.existsSync()) total += await f.length();
      }
    }
    if (mounted) setState(() => _bytes = total);
  }

  @override
  Widget build(BuildContext context) {
    final list = Store.I.downloads;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 190),
      children: [
        Row(
          children: [
            const Text('التنزيلات',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: kInk)),
            const Spacer(),
            Text('${(_bytes / 1048576).toStringAsFixed(1)} ميجا',
                style: const TextStyle(fontSize: 13, color: kMuted)),
          ],
        ),
        const SizedBox(height: 4),
        Text('${list.length} أغنية محفوظة على جهازك',
            style: const TextStyle(fontSize: 13, color: kMuted)),
        const SizedBox(height: 16),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(
                child: Text('مفيش حاجة محفوظة لسه.',
                    style: TextStyle(color: kMuted, fontSize: 14))),
          ),
        ...list.map((t) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Dismissible(
                key: ValueKey(t.id),
                direction: DismissDirection.endToStart,
                onDismissed: (_) async {
                  await Store.I.removeDownload(t);
                  setState(() {});
                  _calc();
                },
                background: Container(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.only(left: 22),
                  decoration:
                      BoxDecoration(color: const Color(0xFF2A1414), borderRadius: BorderRadius.circular(26)),
                  child: const Icon(Icons.delete_outline, color: Color(0xFFEF4444)),
                ),
                child: TrackRow(track: t, list: list, showDownload: false),
              ),
            )),
      ],
    );
  }
}

/* ============================================================
   المكتبة
   ============================================================ */
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _name = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 190),
      children: [
        const Text('مكتبتي',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 16),
        const Text('المفضلة',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 10),
        if (Store.I.favorites.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Text('مفيش مفضلة لسه.', style: TextStyle(color: kMuted, fontSize: 13)),
          ),
        ...Store.I.favorites.map((t) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TrackRow(track: t, list: Store.I.favorites, showDownload: false),
            )),
        const SizedBox(height: 22),
        const Text('قوائم التشغيل',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(25)),
                child: TextField(
                  controller: _name,
                  style: const TextStyle(fontSize: 14, color: kInk),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'اسم قائمة جديدة…',
                    hintStyle: TextStyle(fontSize: 14, color: kMuted),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () async {
                final name = _name.text.trim();
                if (name.isEmpty) return;
                Store.I.playlists.add(Playlist(name: name));
                await Store.I.savePlaylists();
                _name.clear();
                setState(() {});
              },
              child: Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: 22),
                decoration: BoxDecoration(color: kPill, borderRadius: BorderRadius.circular(25)),
                alignment: Alignment.center,
                child: const Text('إنشاء',
                    style: TextStyle(color: kInk, fontWeight: FontWeight.w700, fontSize: 14)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...Store.I.playlists.map((p) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(24)),
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  iconColor: kInk,
                  collapsedIconColor: kMuted,
                  title: Text(p.name,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
                  subtitle: Text('${p.tracks.length} أغنية',
                      style: const TextStyle(fontSize: 12, color: kMuted)),
                  children: p.tracks
                      .map((t) => Padding(
                            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                            child: TrackRow(track: t, list: p.tracks, showDownload: false),
                          ))
                      .toList(),
                ),
              ),
            )),
      ],
    );
  }
}

/* ============================================================
   الإعدادات
   ============================================================ */
/* ============================================================
   عناصر مشتركة لشاشات الإعدادات/عني
   ============================================================ */
BoxDecoration get _setCardDeco =>
    BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(24));

Widget _setLabel(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
      child: Text(text, style: const TextStyle(fontSize: 13, color: kMuted)),
    );

Widget _setRow({
  required IconData icon,
  required String title,
  String? subtitle,
  Widget? trailing,
  VoidCallback? onTap,
}) {
  final row = Container(
    height: 64,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    margin: const EdgeInsets.only(bottom: 10),
    decoration: _setCardDeco,
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(color: kPill, shape: BoxShape.circle),
          child: Icon(icon, size: 20, color: kInk),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(title,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
              if (subtitle != null)
                Text(subtitle,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: kMuted)),
            ],
          ),
        ),
        const SizedBox(width: 10),
        trailing ?? const Icon(Icons.chevron_left, size: 20, color: kMuted),
      ],
    ),
  );
  if (onTap == null) return row;
  return GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row);
}

Widget _setSwitch(bool value, ValueChanged<bool> onChanged) {
  return GestureDetector(
    onTap: () => onChanged(!value),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 46,
      height: 26,
      padding: const EdgeInsets.all(3),
      alignment: value ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: value ? const Color(0xFFBDBDBD) : kPill,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
            color: value ? kInk : kMuted, shape: BoxShape.circle),
      ),
    ),
  );
}

/// رسالة قصيرة عائمة فوق التاب بار (مش بتغطيه).
void _snack(BuildContext context, String msg) {
  try {
    final bottom = MediaQuery.of(context).padding.bottom;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg, style: const TextStyle(fontSize: 13)),
          backgroundColor: kCard2,
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(16, 0, 16, 98 + bottom),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          duration: const Duration(seconds: 3),
        ),
      );
  } catch (_) {}
}

/// صفحة مدفوعة (التنزيلات/المكتبة) بظهر وشريط علوي عشان تفتح من بره التاب بار.
class _PushedPage extends StatelessWidget {
  final String title;
  final Widget child;
  const _PushedPage({required this.title, required this.child});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPage,
      appBar: AppBar(
        backgroundColor: kPage,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: kInk),
        title: Text(title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kInk)),
      ),
      body: child,
    );
  }
}

/* ============================================================
   الإعدادات (تصميم المستخدم)
   ============================================================ */
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _bytes = 0;
  bool _hq = true;
  bool _wifiOnly = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _hq = Store.I.getFlag('hq', def: true);
      _wifiOnly = Store.I.getFlag('wifi_only');
      await _calc();
    } catch (e) {
      AppLog.write('settings: load failed $e');
    }
  }

  Future<void> _calc() async {
    var total = 0;
    for (final t in Store.I.downloads) {
      if (t.localPath != null) {
        final f = File(t.localPath!);
        if (f.existsSync()) total += await f.length();
      }
    }
    if (mounted) setState(() => _bytes = total);
  }

  void _openDownloads() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const _PushedPage(title: 'التنزيلات', child: DownloadsScreen()),
    ));
  }

  @override
  Widget build(BuildContext context) {
    AppLog.once('settings_build', 'ui: settings build');
    final usedMb = (_bytes / 1048576).toStringAsFixed(1);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 200),
      children: [
        const Text('الإعدادات',
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 14),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _snack(context, 'الحساب مش متاح في النسخة دي'),
          child: Container(
            height: 84,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: _setCardDeco,
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(color: kPill, shape: BoxShape.circle),
                  child: const Icon(Icons.person, size: 22, color: kInk),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('عبدالرحمن',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700, color: kInk)),
                      SizedBox(height: 2),
                      Text('عرض الحساب',
                          style: TextStyle(fontSize: 12, color: kMuted)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left, size: 20, color: kMuted),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _setLabel('الصوت والتنزيل'),
        _setRow(
          icon: Icons.volume_up,
          title: 'جودة صوت عالية',
          trailing: _setSwitch(_hq, (v) async {
            setState(() => _hq = v);
            await Store.I.setFlag('hq', v);
          }),
        ),
        _setRow(
          icon: Icons.wifi,
          title: 'التنزيل على الواي فاي بس',
          trailing: _setSwitch(_wifiOnly, (v) async {
            setState(() => _wifiOnly = v);
            await Store.I.setFlag('wifi_only', v);
          }),
        ),
        _setRow(
          icon: Icons.storage,
          title: 'مساحة التخزين',
          subtitle: '$usedMb ميجا مستخدمة',
          onTap: _openDownloads,
        ),
        const SizedBox(height: 8),
        _setLabel('التطبيق'),
        _setRow(
          icon: Icons.dark_mode,
          title: 'المظهر',
          subtitle: 'داكن',
          onTap: () => _snack(context, 'المظهر الداكن بس دلوقتي'),
        ),
        _setRow(
          icon: Icons.notifications_none,
          title: 'الإشعارات',
          onTap: () => _snack(context, 'الإشعارات مش متاحة في النسخة دي'),
        ),
        _setRow(
          icon: Icons.info_outline,
          title: 'عن التطبيق',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AboutScreen()),
          ),
        ),
      ],
    );
  }
}

/* ============================================================
   عني
   ============================================================ */
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 200),
      children: [
        const Text('عني',
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 4),
        const Text('esma3 — مشغل موسيقى عربي على الجهاز',
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 13, color: kMuted)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: _setCardDeco,
          child: Column(
            children: [
              _aboutInfo('الإصدار', '1.0.0'),
              _aboutInfo('المصدر', 'يوتيوب'),
              _aboutInfo('التشغيل', 'على الجهاز - من غير سيرفر'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _setRow(
          icon: Icons.download_outlined,
          title: 'التنزيلات',
          subtitle: '${Store.I.downloads.length} أغنية',
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => const _PushedPage(title: 'التنزيلات', child: DownloadsScreen()),
          )),
        ),
        _setRow(
          icon: Icons.favorite_border,
          title: 'مكتبتي',
          subtitle: '${Store.I.favorites.length} مفضلة · ${Store.I.playlists.length} قائمة',
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => const _PushedPage(title: 'مكتبتي', child: LibraryScreen()),
          )),
        ),
        _setRow(
          icon: Icons.bug_report_outlined,
          title: 'سجل التشخيص',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const LogScreen()),
          ),
        ),
      ],
    );
  }

  Widget _aboutInfo(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Text(label, style: const TextStyle(fontSize: 14, color: kInk)),
            const Spacer(),
            Text(value, style: const TextStyle(fontSize: 13, color: kMuted)),
          ],
        ),
      );
}

/* ============================================================
   قيد التشغيل
   ============================================================ */
class PlayingScreen extends StatefulWidget {
  const PlayingScreen({super.key});
  @override
  State<PlayingScreen> createState() => _PlayingScreenState();
}

class _PlayingScreenState extends State<PlayingScreen> {
  bool _vizOn = false;

  void _showQueue() {
    final p = PlayerService.I;
    showModalBottomSheet(
      context: context,
      backgroundColor: kPage,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(14),
          children: [
            const Text('قائمة الانتظار',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kInk)),
            const SizedBox(height: 10),
            ...p.queue.asMap().entries.map((e) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TrackRow(track: e.value, list: p.queue, showDownload: false),
                )),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AppLog.once('playing_build', 'ui: playing build');
    final p = PlayerService.I;
    final t = p.current;
    if (t == null) {
      return const Scaffold(
        backgroundColor: kPage,
        body: Center(child: Text('مفيش أغنية شغالة', style: TextStyle(color: kMuted))),
      );
    }
    final next = (p.index + 1 < p.queue.length) ? p.queue[p.index + 1] : null;
    final w = MediaQuery.of(context).size.width;
    final cover = (w - 36).clamp(180.0, 400.0).toDouble();
    return Scaffold(
      backgroundColor: kPage,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
          children: [
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(Icons.arrow_back, color: kInk, size: 24),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: _showQueue,
                    child: const Icon(Icons.more_vert, color: kMuted, size: 22),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Center(child: _vinyl(cover)),
            const SizedBox(height: 26),
            Text(t.title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: kInk)),
            const SizedBox(height: 6),
            Text(t.artist,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: kMuted)),
            const SizedBox(height: 18),
            StreamBuilder<Duration>(
              stream: p.player.positionStream,
              builder: (c, s) {
                final pos = s.data ?? Duration.zero;
                final dur = p.player.duration ?? Duration.zero;
                final max = dur.inMilliseconds.toDouble().clamp(1.0, double.infinity).toDouble();
                final val = pos.inMilliseconds.toDouble().clamp(0.0, max).toDouble();
                return Column(
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                        activeTrackColor: kInk,
                        inactiveTrackColor: const Color(0xFF333333),
                        thumbColor: kInk,
                      ),
                      child: Slider(
                        value: val,
                        max: max,
                        onChanged: (v) => p.player.seek(Duration(milliseconds: v.toInt())),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(_fmt(pos), style: const TextStyle(fontSize: 12, color: kMuted)),
                            Text(_fmt(dur), style: const TextStyle(fontSize: 12, color: kMuted)),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(34)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _iconBtn(
                      icon: Icons.shuffle,
                      active: p.shuffle,
                      onTap: () => setState(p.toggleShuffle)),
                  _iconBtn(icon: Icons.skip_previous, onTap: () => p.next(step: -1)),
                  StreamBuilder<PlayerState>(
                    stream: p.player.playerStateStream,
                    builder: (c, s) {
                      final playing = s.data?.playing ?? false;
                      return GestureDetector(
                        onTap: () => p.toggle(),
                        child: Container(
                          width: 62,
                          height: 62,
                          decoration: const BoxDecoration(color: kPill, shape: BoxShape.circle),
                          child: Icon(playing ? Icons.pause : Icons.play_arrow,
                              color: kInk, size: 32),
                        ),
                      );
                    },
                  ),
                  _iconBtn(icon: Icons.skip_next, onTap: () => p.next()),
                  _iconBtn(
                      icon: p.repeatMode == 2 ? Icons.repeat_one : Icons.repeat,
                      active: p.repeatMode != 0,
                      onTap: () => setState(p.cycleRepeat)),
                ],
              ),
            ),
            if (next != null) ...[
              const SizedBox(height: 18),
              const Text('التالي في القائمة',
                  textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: kMuted)),
              const SizedBox(height: 8),
              Container(
                height: 68,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(30)),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.network(next.thumb,
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                          frameBuilder: (c, child, frame, sync) => frame == null
                              ? Container(
                                  width: 44,
                                  height: 44,
                                  color: kCard2,
                                  child: const Icon(Icons.graphic_eq,
                                      size: 20, color: kMuted))
                              : child,
                          errorBuilder: (_, __, ___) => Container(
                              width: 44,
                              height: 44,
                              color: kCard2,
                              child: const Icon(Icons.graphic_eq, size: 20, color: kMuted))),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(next.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w700, color: kInk)),
                          const SizedBox(height: 2),
                          Text(next.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: const TextStyle(fontSize: 11, color: kMuted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    GestureDetector(
                      onTap: () => p.playTrack(next, p.queue),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(color: kPill, shape: BoxShape.circle),
                        child: const Icon(Icons.play_arrow, color: kInk, size: 22),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// الغلاف: كارت مربع بحواف مدورة جواه دواير متحدة المركز ودايرة بيضا في النص.
  Widget _vinyl(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(30)),
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(size: Size(size, size), painter: _DiscPainter()),
          Container(
            width: size * 0.27,
            height: size * 0.27,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: kInk, shape: BoxShape.circle),
            child: Container(
              width: size * 0.045,
              height: size * 0.045,
              decoration: const BoxDecoration(color: Color(0xFF0F0F0F), shape: BoxShape.circle),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 4,
            child: GestureDetector(
              onTap: () => setState(() => _vizOn = true),
              child: Opacity(
                opacity: 0.22,
                child: Viz(height: 26, color: kMuted, request: _vizOn),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconBtn({required IconData icon, required VoidCallback onTap, bool active = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        child: Icon(icon, size: 24, color: active ? kInk : kMuted),
      ),
    );
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

/// رسم أسطوانة الفينيل: دواير متحدة المركز رفيعة.
class _DiscPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF2E2E2E);
    final maxR = size.width * 0.46;
    for (var i = 0; i < 8; i++) {
      canvas.drawCircle(c, maxR * (0.30 + 0.088 * i), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// مؤشر ترددات حقيقي من صوت المشغل (Android Visualizer).
class Viz extends StatefulWidget {
  final double height;
  final Color color;
  /// لو false مش بنلمس المايك ولا بنشغّل المؤشر خالص (عشان الإقلاع يبقى آمن).
  final bool request;
  const Viz({super.key, this.height = 70, this.color = kInk, this.request = false});
  @override
  State<Viz> createState() => _VizState();
}

class _VizState extends State<Viz> {
  static const _viz = MethodChannel('esma3/viz');
  static const _stream = EventChannel('esma3/vizStream');
  StreamSubscription? _sub;
  List<int> _bars = List<int>.filled(36, 0);
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(covariant Viz old) {
    super.didUpdateWidget(old);
    if (widget.request && !old.request) _start();
  }

  Future<void> _start() async {
    if (!widget.request) return;
    try {
      final ok = await _viz.invokeMethod<bool>('requestAudioPermission') ?? false;
      AppLog.write('viz: permission=$ok');
      if (!ok) return;
    } catch (e) {
      AppLog.write('viz: permission error $e');
      return;
    }
    try {
      final sid = await PlayerService.I.player.androidAudioSessionId;
      if (sid != null) {
        final ok = await _viz.invokeMethod('start', {'sessionId': sid});
        _started = ok == true;
        AppLog.write('viz: start=$_started');
      }
    } catch (e) {
      AppLog.write('viz: start error $e');
    }
    _sub ??= _stream.receiveBroadcastStream().listen((e) {
      if (!mounted) return;
      if (e is List) {
        setState(() => _bars = e.map((v) => (v as num).toInt()).toList());
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    if (_started) _viz.invokeMethod('stop');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: CustomPaint(painter: _VizPainter(_bars, widget.color)),
    );
  }
}

class _VizPainter extends CustomPainter {
  final List<int> bars;
  final Color color;
  _VizPainter(this.bars, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final n = bars.isEmpty ? 1 : bars.length;
    final bw = size.width / n;
    for (var i = 0; i < n; i++) {
      final v = (bars[i].clamp(0, 255)) / 255.0;
      final h = math.max(4.0, v * size.height);
      canvas.drawLine(
        Offset(i * bw + bw / 2, (size.height - h) / 2),
        Offset(i * bw + bw / 2, (size.height + h) / 2),
        Paint()
          ..color = color.withValues(alpha: .45 + v * .55)
          ..strokeWidth = math.max(1.6, bw * 0.18)
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VizPainter old) => true;
}

/* ============================================================
   المشغل المصغّر
   ============================================================ */
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    AppLog.once('mini_build', 'ui: mini player build');
    final p = PlayerService.I;
    return StreamBuilder<Track?>(
      stream: p.currentStream,
      builder: (context, snap) {
        final t = p.current;
        if (t == null) return const SizedBox(height: 8);
        return Padding(
          padding: EdgeInsets.fromLTRB(18, 0, 18, 96 + MediaQuery.of(context).padding.bottom),
          child: GestureDetector(
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const PlayingScreen())),
            child: Container(
              height: 72,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(26)),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => p.toggle(),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(color: kCard2, shape: BoxShape.circle),
                      child: StreamBuilder<PlayerState>(
                        stream: p.player.playerStateStream,
                        builder: (c, s) {
                          final playing = s.data?.playing ?? false;
                          return Icon(playing ? Icons.pause : Icons.play_arrow,
                              size: 22, color: kInk);
                        },
                      ),
                    ),
                  ),
                  const Spacer(),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700, color: kInk)),
                      const SizedBox(height: 2),
                      Text(t.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: kMuted)),
                    ],
                  ),
                  const SizedBox(width: 12),
                  ClipOval(
                    child: Image.network(t.thumb,
                        width: 52,
                        height: 52,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            Container(width: 52, height: 52, color: kCard2)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/* ============================================================
   التاب بار
   ============================================================ */
/// بارسر صغير لمسارات SVG (M/L/H/V/Q/C/Z والصور النسبية) عشان نستخدم نفس
/// مسارات أيقونات ملف tabbar.html بالحرف.
Path _svgPath(String d) {
  final p = Path();
  final toks = RegExp(r'[MmLlHhVvQqCcSsTtZz]|-?\d*\.?\d+(?:[eE][-+]?\d+)?')
      .allMatches(d)
      .map((m) => m.group(0)!)
      .toList();
  var i = 0;
  double num() => double.parse(toks[i++]);
  var cx = 0.0, cy = 0.0, sx = 0.0, sy = 0.0;
  var cmd = '';
  while (i < toks.length) {
    final t = toks[i];
    if (RegExp(r'^[A-Za-z]$').hasMatch(t)) {
      cmd = t;
      i++;
      if (i >= toks.length) break;
    }
    switch (cmd) {
      case 'M':
        cx = num();
        cy = num();
        p.moveTo(cx, cy);
        sx = cx;
        sy = cy;
        cmd = 'L';
        break;
      case 'm':
        cx += num();
        cy += num();
        p.moveTo(cx, cy);
        sx = cx;
        sy = cy;
        cmd = 'l';
        break;
      case 'L':
        cx = num();
        cy = num();
        p.lineTo(cx, cy);
        break;
      case 'l':
        cx += num();
        cy += num();
        p.lineTo(cx, cy);
        break;
      case 'H':
        cx = num();
        p.lineTo(cx, cy);
        break;
      case 'h':
        cx += num();
        p.lineTo(cx, cy);
        break;
      case 'V':
        cy = num();
        p.lineTo(cx, cy);
        break;
      case 'v':
        cy += num();
        p.lineTo(cx, cy);
        break;
      case 'Q':
        {
          final x1 = num(), y1 = num(), x = num(), y = num();
          p.quadraticBezierTo(x1, y1, x, y);
          cx = x;
          cy = y;
        }
        break;
      case 'q':
        {
          final x1 = cx + num(), y1 = cy + num(), x = cx + num(), y = cy + num();
          p.quadraticBezierTo(x1, y1, x, y);
          cx = x;
          cy = y;
        }
        break;
      case 'C':
        {
          final x1 = num(), y1 = num(), x2 = num(), y2 = num(), x = num(), y = num();
          p.cubicTo(x1, y1, x2, y2, x, y);
          cx = x;
          cy = y;
        }
        break;
      case 'c':
        {
          final x1 = cx + num(), y1 = cy + num();
          final x2 = cx + num(), y2 = cy + num();
          final x = cx + num(), y = cy + num();
          p.cubicTo(x1, y1, x2, y2, x, y);
          cx = x;
          cy = y;
        }
        break;
      case 'Z':
      case 'z':
        p.close();
        cx = sx;
        cy = sy;
        break;
      default:
        i++;
    }
  }
  return p;
}

const kNavBar = Color(0xFF161616);
const kNavPill = Color(0xFF272727);
const kNavStroke = Color(0xFF8C8C8C);
const kNavStrokeOn = Color(0xFFEFEFEF);

/// شريط التبويب: نسخة حرفية من tabbar.html بتاع المستخدم (نفس الأيقونات والحركات).
class SadaNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const SadaNav({super.key, required this.index, required this.onTap});

  static const labels = ['الرئيسية', 'البحث', 'الإعدادات', 'عني'];

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        padding: EdgeInsets.only(top: 14, left: 8, right: 8, bottom: 18 + bottom),
        decoration: const BoxDecoration(
          color: kNavBar,
          borderRadius: BorderRadius.only(
              topLeft: Radius.circular(24), topRight: Radius.circular(24)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (var i = 0; i < 4; i++)
              _NavTab(
                key: ValueKey('nav$i'),
                index: i,
                label: labels[i],
                active: index == i,
                onTap: () => onTap(i),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavTab extends StatefulWidget {
  final int index;
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _NavTab({
    super.key,
    required this.index,
    required this.label,
    required this.active,
    required this.onTap,
  });
  @override
  State<_NavTab> createState() => _NavTabState();
}

class _NavTabState extends State<_NavTab> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.index == 2 ? 600 : (widget.index == 0 ? 450 : 550)),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.value = 1;
  }

  @override
  void didUpdateWidget(covariant _NavTab old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          width: 64,
          height: 48,
          child: Stack(
            children: [
              Positioned(left: 4, top: 5, child: _pill()),
              Positioned(
                left: 19,
                top: 11,
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (c, _) => CustomPaint(
                      painter: _NavIconPainter(
                        index: widget.index,
                        active: widget.active,
                        t: _c.value,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill() {
    final target = widget.active ? 1.0 : 0.0;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: const Duration(milliseconds: 200),
      builder: (c, o, child) => Opacity(opacity: o.clamp(0.0, 1.0), child: child),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: target),
        duration: const Duration(milliseconds: 300),
        curve: const Cubic(0.3, 1.4, 0.5, 1.0),
        builder: (c, v, _) => Transform.scale(
          scale: 0.6 + 0.4 * v,
          child: Container(
            width: 56,
            height: 38,
            decoration: BoxDecoration(
                color: kNavPill, borderRadius: BorderRadius.circular(19)),
          ),
        ),
      ),
    );
  }
}

class _NavIconPainter extends CustomPainter {
  final int index;
  final bool active;
  final double t;
  _NavIconPainter({required this.index, required this.active, required this.t});

  static final Path _home = _svgPath(
      'M4 10.8Q4 9.8 4.8 9.1L10.6 4.2Q12 3.1 13.4 4.2L19.2 9.1Q20 9.8 20 10.8V17.5Q20 20.5 17 20.5H7Q4 20.5 4 17.5Z');
  static final Path _door = _svgPath('M10 16.5h4');
  static final Path _lens =
      Path()..addOval(Rect.fromCircle(center: const Offset(10.5, 10.5), radius: 6.5));
  static final Path _handle = _svgPath('M15.8 15.8L20 20');
  static final Path _face =
      Path()..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 9));
  static final Path _eye1 = _svgPath('M9 9.5h.01');
  static final Path _eye2 = _svgPath('M15 9.5h.01');
  static final Path _smile = _svgPath('M8.5 14q3.5 3.5 7 0');
  static final Path _gearInner =
      Path()..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 3));
  static final Path _gear = _gearPath();

  /// نفس معادلة الملف: 6 أسنان، كل سن 4 نقط على نصف قطر 7.2 و 9.4.
  static Path _gearPath() {
    final b = StringBuffer();
    const pts = <List<double>>[
      [-26, 7.2],
      [-13, 9.4],
      [13, 9.4],
      [26, 7.2],
    ];
    var first = true;
    for (var i = 0; i < 6; i++) {
      for (final q in pts) {
        final a = (i * 60 + q[0] - 90) * math.pi / 180;
        final x = 12 + q[1] * math.cos(a);
        final y = 12 + q[1] * math.sin(a);
        b.write(first ? 'M' : 'L');
        first = false;
        b.write('${x.toStringAsFixed(2)} ${y.toStringAsFixed(2)}');
      }
    }
    b.write('Z');
    return _svgPath(b.toString());
  }

  double get _p {
    final raw = t.clamp(0.0, 1.0);
    if (index == 2) return const Cubic(0.3, 1.3, 0.5, 1.0).transform(raw);
    if (index == 0) return Curves.easeOut.transform(raw);
    return Curves.easeInOut.transform(raw);
  }

  static double _kf(double p, List<List<num>> f) {
    for (var i = 1; i < f.length; i++) {
      if (p <= f[i][0]) {
        final t0 = f[i - 1][0].toDouble(), v0 = f[i - 1][1].toDouble();
        final t1 = f[i][0].toDouble(), v1 = f[i][1].toDouble();
        if (t1 == t0) return v1;
        return v0 + (v1 - v0) * ((p - t0) / (t1 - t0));
      }
    }
    return f.last[1].toDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = _p;
    final k = size.width / 24.0;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = active ? kNavStrokeOn : kNavStroke;
    final cut = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = active ? 2.2 : 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = active ? kNavPill : kNavStroke;
    final fill = Paint()
      ..style = PaintingStyle.fill
      ..color = kNavStrokeOn;

    canvas.save();
    canvas.scale(k);
    canvas.save();
    canvas.translate(12, 12);
    if (index == 0) {
      canvas.scale(_kf(p, const [
        [0, 1],
        [0.35, 0.86],
        [0.70, 1.07],
        [1, 1]
      ]));
    } else if (index == 1) {
      canvas.translate(
          _kf(p, const [
            [0, 0],
            [0.25, -2],
            [0.55, 2],
            [0.80, 0],
            [1, 0]
          ]),
          _kf(p, const [
            [0, 0],
            [0.25, -1],
            [0.55, 1],
            [0.80, 0],
            [1, 0]
          ]));
      canvas.rotate(_kf(p, const [
            [0, 0],
            [0.25, -12],
            [0.55, 10],
            [0.80, -3],
            [1, 0]
          ]) *
          math.pi /
          180);
    } else if (index == 2) {
      canvas.rotate(-120 * (1 - p) * math.pi / 180);
    } else {
      canvas.rotate(_kf(p, const [
            [0, 0],
            [0.35, -12],
            [0.70, 5],
            [1, 0]
          ]) *
          math.pi /
          180);
      canvas.scale(_kf(p, const [
        [0, 1],
        [0.35, 1.07],
        [1, 1]
      ]));
    }
    canvas.translate(-12, -12);

    if (index == 0) {
      if (active) canvas.drawPath(_home, fill);
      canvas.drawPath(_home, stroke);
      final dy = _kf(p, const [
        [0, 0],
        [0.45, -2],
        [1, 0]
      ]);
      canvas.save();
      canvas.translate(0, dy);
      canvas.drawPath(_door, cut);
      canvas.restore();
    } else if (index == 1) {
      if (active) canvas.drawPath(_lens, fill);
      canvas.drawPath(_lens, stroke);
      canvas.drawPath(
        _handle,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round
          ..color = active ? kNavStrokeOn : kNavStroke,
      );
    } else if (index == 2) {
      if (active) canvas.drawPath(_gear, fill);
      canvas.drawPath(_gear, stroke);
      canvas.drawPath(_gearInner, cut);
    } else {
      if (active) canvas.drawPath(_face, fill);
      canvas.drawPath(_face, stroke);
      final eye = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round
        ..color = active ? kNavPill : kNavStroke;
      canvas.drawPath(_eye1, eye);
      final sy = _kf(p, const [
        [0, 1],
        [0.35, 0.15],
        [0.55, 0.15],
        [1, 1]
      ]);
      canvas.save();
      canvas.translate(15, 9.5);
      canvas.scale(1, sy);
      canvas.translate(-15, -9.5);
      canvas.drawPath(_eye2, eye);
      canvas.restore();
      canvas.drawPath(
        _smile,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = active ? 2.2 : 1.8
          ..strokeCap = StrokeCap.round
          ..color = active ? kNavPill : kNavStroke,
      );
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _NavIconPainter old) =>
      old.t != t || old.active != active || old.index != index;
}

/* ============================================================
   سجل التشخيص (اضغط مطوّل على التاب بار لفتحه)
   ============================================================ */
class LogScreen extends StatefulWidget {
  const LogScreen({super.key});
  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  String _text = '...';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final t = await AppLog.dump();
      if (mounted) setState(() => _text = t);
    } catch (e) {
      if (mounted) setState(() => _text = 'مش قادر أقرأ السجل: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPage,
      appBar: AppBar(
        backgroundColor: kPage,
        elevation: 0,
        iconTheme: const IconThemeData(color: kInk),
        title: const Text('سجل التشخيص', style: TextStyle(fontSize: 16, color: kInk)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: kMuted),
            onPressed: _load,
          ),
          IconButton(
            icon: const Icon(Icons.copy, color: kMuted),
            onPressed: () async {
              try {
                await Clipboard.setData(ClipboardData(text: _text));
                if (!mounted) return;
                _snack(context, 'اتنسخ');
              } catch (_) {}
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: SelectableText(
          _text,
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontSize: 11, color: kMuted),
        ),
      ),
    );
  }
}
