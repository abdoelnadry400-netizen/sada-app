import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import 'services.dart';

// ===== نظام التصميم من تصميم المستخدم =====
const kPage = Color(0xFFF7F8F9);
const kCard = Color(0xFFFFFFFF);
const kInk = Color(0xFF111827);
const kMuted = Color(0xFF6B7280);
const kTeal = Color(0xFF0F766E);
const kTealDeep = Color(0xFF115E59);
const kTealBright = Color(0xFF14B8A6);
const kSoft = Color(0xFFE6F2F1);
const kBorder = Color(0xFFEEF0F2);
const kTrack = Color(0xFFE9EBEE);
const kGray = Color(0xFF8A919C);

const kShadow = BoxShadow(color: Color(0x0F0F172A), blurRadius: 16, offset: Offset(0, 6));
const kShadowSoft = BoxShadow(color: Color(0x0D0F172A), blurRadius: 14, offset: Offset(0, 4));

void main() {
  runApp(const SadaApp());
}

class SadaApp extends StatelessWidget {
  const SadaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'صدى',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: kPage,
        colorScheme: const ColorScheme.light(
          primary: kTeal,
          secondary: kTeal,
          surface: kCard,
        ),
        useMaterial3: true,
        fontFamily: 'Tajawal',
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox(),
      ),
      home: const HomeShell(),
    );
  }
}

/* ============================================================
   الهيكل: ٤ تبويبات + مشغل مصغّر عائم + تاب بار عائم
   ============================================================ */
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;
  bool ready = false;
  final _searchKey = GlobalKey<SearchScreenState>();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await Store.I.load();
    YtService.I.bind();
    if (mounted) setState(() => ready = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: kTeal)));
    }
    final pages = [const HomeScreen(), SearchScreen(key: _searchKey), const DownloadsScreen(), const LibraryScreen()];
    return Scaffold(
      backgroundColor: kPage,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            IndexedStack(index: tab, children: pages),
            Positioned(left: 0, right: 0, bottom: 0, child: const MiniPlayer()),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SadaNav(
                index: tab,
                onTap: (i) {
                  setState(() => tab = i);
                  if (i == 1) _searchKey.currentState?.focusField();
                },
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
  'رائجة': ['عمرو دياب', 'تامر حسني', 'محمد حماقي', 'شيرين عبد الوهاب'],
  'مصرية': ['محمد منير', 'أنغام', 'كايروكي', 'بهاء سلطان'],
  'طرب': ['أم كلثوم', 'عبد الحليم حافظ', 'محمد عبد الوهاب'],
  'راب': ['مروان بابلو', 'ويجز', 'أبو الأنوار'],
  'هادئة': ['موسيقى هادئة عربية', 'بيانو هادي', 'عود عربي'],
  'عالمي': ['The Weeknd', 'Adele', 'Coldplay'],
};

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _cat = 'رائجة';
  List<Track> _tracks = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load('رائجة');
  }

  Future<void> _load(String cat) async {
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
      if (!mounted) return;
      setState(() {
        _tracks = out;
        _loading = false;
        if (out.isEmpty) _error = 'مفيش نتايج. اتأكد من النت وجرّب تاني.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'البحث فشل: $e';
      });
    }
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'صباح الخير';
    if (h < 18) return 'مساء الخير';
    return 'مساء الخير';
  }

  @override
  Widget build(BuildContext context) {
    final featured = _tracks.isNotEmpty ? _tracks.first : null;
    return RefreshIndicator(
      color: kTeal,
      onRefresh: () => _load(_cat),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 190),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(_greeting,
                    style: const TextStyle(
                        fontSize: 23, fontWeight: FontWeight.w700, color: kInk)),
              ),
              IconButton(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
                icon: const Icon(Icons.settings_outlined, color: kMuted, size: 22),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _SearchPill(onTap: () => DefaultTabController.of(context)),
          const SizedBox(height: 13),
          _Chips(
            items: kCategories.keys.toList(),
            active: _cat,
            onTap: _load,
          ),
          const SizedBox(height: 13),
          if (featured != null)
            FeaturedCard(
              track: featured,
              subtitle: '${_cat} · ${_tracks.length} أغنية',
              onPlay: () => _play(featured, _tracks),
            ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('مقترح لك',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
                Text('${_tracks.length} أغنية',
                    style: const TextStyle(fontSize: 12, color: kMuted)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(color: kTeal)),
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
                  padding: const EdgeInsets.only(bottom: 6),
                  child: TrackRow(track: t, list: _tracks),
                )),
        ],
      ),
    );
  }

  void _play(Track t, List<Track> list) async {
    try {
      await PlayerService.I.playTrack(t, list);
      if (mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlayingScreen()));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('مش قادر يشغّل: $e'), backgroundColor: kInk));
      }
    }
  }
}

/// خانة بحث شكلها زي التصميم — بتودّي لتبويب البحث.
class _SearchPill extends StatelessWidget {
  final VoidCallback onTap;
  const _SearchPill({required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(23),
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(23),
          boxShadow: const [kShadowSoft],
        ),
        child: const Row(
          children: [
            Icon(Icons.search, size: 20, color: kMuted),
            SizedBox(width: 10),
            Expanded(
              child: Text('ابحث عن أغنية أو فنان',
                  style: TextStyle(fontSize: 13, color: kMuted)),
            ),
          ],
        ),
      ),
    );
  }
}

/// شريط التصنيفات: خلفية رمادية وفيه شريحة بيضا للتصنيف المفتوح.
class _Chips extends StatelessWidget {
  final List<String> items;
  final String active;
  final ValueChanged<String> onTap;
  const _Chips({required this.items, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: kTrack, borderRadius: BorderRadius.circular(99)),
      child: Row(
        children: [
          for (final c in items)
            Expanded(
              child: GestureDetector(
                onTap: () => onTap(c),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: c == active ? kCard : Colors.transparent,
                    borderRadius: BorderRadius.circular(99),
                    boxShadow: c == active ? const [kShadowSoft] : null,
                  ),
                  child: Text(c,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12,
                          color: c == active ? kTeal : kMuted,
                          fontWeight: c == active ? FontWeight.w700 : FontWeight.w400)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// الكارت المميز: تيل بتدرّج + دوائر + عنوان + زر تشغيل أبيض.
class FeaturedCard extends StatelessWidget {
  final Track track;
  final String subtitle;
  final VoidCallback onPlay;
  const FeaturedCard({super.key, required this.track, required this.subtitle, required this.onPlay});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: SizedBox(
        height: 146,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _FeaturedPainter()),
            Positioned(
              right: 24,
              bottom: 20,
              left: 90,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 11)),
                ],
              ),
            ),
            Positioned(
              left: 18,
              bottom: 18,
              child: GestureDetector(
                onTap: onPlay,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 6))],
                  ),
                  child: const Icon(Icons.play_arrow, color: kTeal, size: 26),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeaturedPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = kTeal);
    canvas.drawCircle(Offset(size.width * 0.2, size.height * 0.2), size.height * 0.62,
        Paint()..color = kTealDeep);
    canvas.drawCircle(Offset(size.width * 0.2, size.height * 0.2), size.height * 0.41,
        Paint()..color = kTealBright);
    canvas.drawCircle(Offset(size.width * 0.2, size.height * 0.2), size.height * 0.21,
        Paint()..color = const Color(0xFFFDE68A));
    final wave = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.72)
      ..quadraticBezierTo(size.width * 0.26, size.height * 0.45, size.width * 0.53, size.height * 0.74)
      ..quadraticBezierTo(size.width * 0.8, size.height, size.width, size.height * 0.62)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(wave, Paint()..color = const Color(0xA6042F2E));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/* ============================================================
   صف الأغنية
   ============================================================ */
class TrackRow extends StatefulWidget {
  final Track track;
  final List<Track> list;
  final String? trailingNote;
  const TrackRow({super.key, required this.track, required this.list, this.trailingNote});

  @override
  State<TrackRow> createState() => _TrackRowState();
}

class _TrackRowState extends State<TrackRow> {
  StreamSubscription? _sub;
  double? _pct;
  bool _fav = false;

  @override
  void initState() {
    super.initState();
    _fav = Store.I.isFav(widget.track.id);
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
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('التنزيل فشل: $e'), backgroundColor: kInk));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PlayerService.I;
    final isCurrent = p.current?.id == widget.track.id;
    final playing = isCurrent && p.player.playing;
    final saved = Store.I.isDownloaded(widget.track.id);
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: kBorder),
        boxShadow: const [kShadowSoft],
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Image.network(widget.track.thumb,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                    width: 48, height: 48, color: kSoft, child: const Icon(Icons.music_note, color: kTeal))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              onTap: () => _play(context),
              behavior: HitTestBehavior.opaque,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
                  const SizedBox(height: 3),
                  Text(widget.trailingNote ?? widget.track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: kMuted)),
                ],
              ),
            ),
          ),
          if (_pct != null)
            SizedBox(
              width: 40,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: LinearProgressIndicator(
                        value: _pct! / 100, minHeight: 4, backgroundColor: kTrack, valueColor: const AlwaysStoppedAnimation(kTeal)),
                  ),
                  const SizedBox(height: 3),
                  Text('${_pct!.toInt()}%', style: const TextStyle(fontSize: 9, color: kTeal)),
                ],
              ),
            )
          else
            IconButton(
              onPressed: saved ? null : _download,
              icon: Icon(saved ? Icons.check_circle : Icons.download_outlined,
                  size: 20, color: saved ? kTeal : kMuted),
              splashRadius: 20,
            ),
          GestureDetector(
            onTap: () => _play(context),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: playing ? kTeal : kSoft, shape: BoxShape.circle),
              child: Icon(playing ? Icons.pause : Icons.play_arrow,
                  size: 19, color: playing ? Colors.white : kTeal),
            ),
          ),
          const SizedBox(width: 4),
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
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('مش قادر يشغّل: $e'), backgroundColor: kInk));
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
    try {
      final list = await YtService.I.search(q, limit: 25);
      await Store.I.addRecent(q.trim());
      if (!mounted) return;
      setState(() {
        _results = list;
        _loading = false;
        if (list.isEmpty) _error = 'مفيش نتايج للبحث ده.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'البحث فشل: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
              color: kCard, borderRadius: BorderRadius.circular(23), boxShadow: const [kShadowSoft]),
          child: Row(
            children: [
              const Icon(Icons.search, size: 20, color: kMuted),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(fontSize: 13, color: kInk),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'ابحث عن أغنية أو فنان',
                    hintStyle: TextStyle(fontSize: 13, color: kMuted),
                  ),
                  onSubmitted: _search,
                  onChanged: (v) {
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
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(color: kTrack, shape: BoxShape.circle),
                    child: const Icon(Icons.close, size: 13, color: kMuted),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_results.isEmpty && _error == null && Store.I.recent.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Text('آخر بحث',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: Store.I.recent
                .map((q) => GestureDetector(
                      onTap: () {
                        _ctrl.text = q;
                        _search(q);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                            color: kCard,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: kBorder)),
                        child: Text(q, style: const TextStyle(fontSize: 12, color: kMuted)),
                      ),
                    ))
                .toList(),
          ),
        ],
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator(color: kTeal)),
          )
        else if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Center(
                child: Text(_error!, style: const TextStyle(color: kMuted))),
          )
        else
          ..._results.map((t) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: TrackRow(track: t, list: _results),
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
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        Row(
          children: [
            const Text('التنزيلات',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: kInk)),
            const Spacer(),
            Text('${(_bytes / 1048576).toStringAsFixed(1)} ميجا',
                style: const TextStyle(fontSize: 12, color: kTeal)),
          ],
        ),
        const SizedBox(height: 4),
        Text('${list.length} أغنية محفوظة على جهازك',
            style: const TextStyle(fontSize: 12, color: kMuted)),
        const SizedBox(height: 14),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(
                child: Text('مفيش حاجة محفوظة لسه. دوس التنزيل على أي أغنية.',
                    style: TextStyle(color: kMuted, fontSize: 13))),
          ),
        ...list.map((t) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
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
                  padding: const EdgeInsets.only(left: 20),
                  decoration: BoxDecoration(color: const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(30)),
                  child: const Icon(Icons.delete_outline, color: Color(0xFFB91C1C)),
                ),
                child: TrackRow(track: t, list: list),
              ),
            )),
      ],
    );
  }
}

/* ============================================================
   المفضلة وقوائم التشغيل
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
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        const Text('المفضلة',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 12),
        if (Store.I.favorites.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text('مفيش مفضلة لسه.', style: TextStyle(color: kMuted, fontSize: 13)),
          ),
        ...Store.I.favorites.map((t) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: TrackRow(
                track: t,
                list: Store.I.favorites,
                trailingNote: '${t.artist} · ${t.durationText}',
              ),
            )),
        const SizedBox(height: 22),
        const Text('قوائم التشغيل',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: kInk)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                    color: kCard, borderRadius: BorderRadius.circular(22), border: Border.all(color: kBorder)),
                child: TextField(
                  controller: _name,
                  style: const TextStyle(fontSize: 13, color: kInk),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'اسم قائمة جديدة…',
                    hintStyle: TextStyle(fontSize: 13, color: kMuted),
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
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(color: kTeal, borderRadius: BorderRadius.circular(22)),
                alignment: Alignment.center,
                child: const Text('إنشاء',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...Store.I.playlists.map((p) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                  color: kCard, borderRadius: BorderRadius.circular(24), border: Border.all(color: kBorder)),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                iconColor: kTeal,
                collapsedIconColor: kMuted,
                title: Text(p.name,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk)),
                subtitle: Text('${p.tracks.length} أغنية',
                    style: const TextStyle(fontSize: 11, color: kMuted)),
                children: p.tracks
                    .map((t) => Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                          child: TrackRow(track: t, list: p.tracks),
                        ))
                    .toList(),
              ),
            )),
      ],
    );
  }
}

/* ============================================================
   الإعدادات
   ============================================================ */
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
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
    return Scaffold(
      backgroundColor: kPage,
      appBar: AppBar(
        backgroundColor: kPage,
        elevation: 0,
        title: const Text('الإعدادات',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: kInk)),
        iconTheme: const IconThemeData(color: kInk),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          _card([
            _row('التنزيلات', '${Store.I.downloads.length} أغنية · ${(_bytes / 1048576).toStringAsFixed(1)} ميجا'),
            _row('المفضلة', '${Store.I.favorites.length} أغنية'),
            _row('قوائم التشغيل', '${Store.I.playlists.length} قائمة'),
          ]),
          const SizedBox(height: 12),
          _card([
            _row('المصدر', 'يوتيوب — تشغيل وتنزيل على الجهاز'),
            _row('الذاكرة', 'محفوظة على جهازك بس'),
          ]),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () async {
              for (final t in List<Track>.from(Store.I.downloads)) {
                await Store.I.removeDownload(t);
              }
              setState(() {});
              _calc();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('مسحت كل التنزيلات'), backgroundColor: kInk));
              }
            },
            child: Container(
              height: 52,
              decoration: BoxDecoration(
                  color: kCard, borderRadius: BorderRadius.circular(26), border: Border.all(color: kBorder)),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.delete_outline, color: Color(0xFFB91C1C), size: 20),
                  SizedBox(width: 8),
                  Text('مسح كل التنزيلات',
                      style: TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w700, fontSize: 13)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Center(
            child: Text('صدى · 1.0.0',
                style: TextStyle(fontSize: 11, color: kMuted)),
          ),
        ],
      ),
    );
  }

  Widget _card(List<Widget> children) => Container(
        decoration: BoxDecoration(
            color: kCard, borderRadius: BorderRadius.circular(24), border: Border.all(color: kBorder)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(children: children),
      );

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Text(label, style: const TextStyle(fontSize: 13, color: kInk, fontWeight: FontWeight.w600)),
            const Spacer(),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.left,
                  style: const TextStyle(fontSize: 12, color: kMuted)),
            ),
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
  @override
  Widget build(BuildContext context) {
    final p = PlayerService.I;
    final t = p.current;
    if (t == null) {
      return const Scaffold(body: Center(child: Text('مفيش أغنية شغالة')));
    }
    return Scaffold(
      backgroundColor: kPage,
      appBar: AppBar(
        backgroundColor: kPage,
        elevation: 0,
        iconTheme: const IconThemeData(color: kInk),
        actions: [
          IconButton(
            onPressed: () => showModalBottomSheet(
              context: context,
              backgroundColor: kPage,
              builder: (_) => SafeArea(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(14),
                  children: [
                    const Text('قائمة الانتظار',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kInk)),
                    const SizedBox(height: 10),
                    ...p.queue.asMap().entries.map((e) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: TrackRow(track: e.value, list: p.queue),
                        )),
                  ],
                ),
              ),
            ),
            icon: const Icon(Icons.queue_music, color: kMuted),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: Image.network(t.thumb,
                height: 296,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                    height: 296, color: kSoft, child: const Icon(Icons.music_note, size: 60, color: kTeal))),
          ),
          const SizedBox(height: 18),
          Text(t.title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: kInk)),
          const SizedBox(height: 5),
          Text(t.artist,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: kMuted)),
          const SizedBox(height: 14),
          const Viz(height: 56),
          const SizedBox(height: 6),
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
                      trackHeight: 4,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                      activeTrackColor: kTeal,
                      inactiveTrackColor: const Color(0xFFE5E7EB),
                      thumbColor: kTeal,
                    ),
                    child: Slider(
                      value: val,
                      max: max,
                      onChanged: (v) => p.player.seek(Duration(milliseconds: v.toInt())),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_fmt(pos), style: const TextStyle(fontSize: 11, color: kMuted)),
                        Text(_fmt(dur), style: const TextStyle(fontSize: 11, color: kMuted)),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                onPressed: () => setState(p.toggleShuffle),
                icon: Icon(Icons.shuffle, size: 20, color: p.shuffle ? kTeal : kMuted),
              ),
              IconButton(
                onPressed: () => p.next(step: -1),
                icon: const Icon(Icons.skip_previous, size: 30, color: kInk),
              ),
              StreamBuilder<PlayerState>(
                stream: p.player.playerStateStream,
                builder: (c, s) {
                  final playing = s.data?.playing ?? false;
                  return GestureDetector(
                    onTap: () => p.toggle(),
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(color: kTeal, shape: BoxShape.circle),
                      child: Icon(playing ? Icons.pause : Icons.play_arrow,
                          color: Colors.white, size: 34),
                    ),
                  );
                },
              ),
              IconButton(
                onPressed: () => p.next(),
                icon: const Icon(Icons.skip_next, size: 30, color: kInk),
              ),
              IconButton(
                onPressed: () => setState(p.cycleRepeat),
                icon: Icon(p.repeatMode == 2 ? Icons.repeat_one : Icons.repeat,
                    size: 20, color: p.repeatMode == 0 ? kMuted : kTeal),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

/// مؤشر ترددات حقيقي من صوت المشغل (Android Visualizer).
class Viz extends StatefulWidget {
  final double height;
  const Viz({super.key, this.height = 56});
  @override
  State<Viz> createState() => _VizState();
}

class _VizState extends State<Viz> {
  static const _viz = MethodChannel('sada/viz');
  static const _stream = EventChannel('sada/vizStream');
  StreamSubscription? _sub;
  List<int> _bars = List<int>.filled(40, 0);
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final ok = await _viz.invokeMethod<bool>('requestAudioPermission') ?? false;
      if (!ok) return;
    } catch (_) {}
    try {
      final sid = await PlayerService.I.player.androidAudioSessionId;
      if (sid != null) {
        await _viz.invokeMethod('start', {'sessionId': sid});
        _started = true;
      }
    } catch (_) {}
    _sub = _stream.receiveBroadcastStream().listen((e) {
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
      child: CustomPaint(painter: _VizPainter(_bars)),
    );
  }
}

class _VizPainter extends CustomPainter {
  final List<int> bars;
  _VizPainter(this.bars);
  @override
  void paint(Canvas canvas, Size size) {
    final n = bars.isEmpty ? 1 : bars.length;
    final bw = size.width / n;
    for (var i = 0; i < n; i++) {
      final v = (bars[i].clamp(0, 255)) / 255.0;
      final h = math.max(3.0, v * size.height);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(i * bw + bw * 0.2, (size.height - h) / 2, bw * 0.6, h),
        const Radius.circular(2),
      );
      canvas.drawRRect(rect, Paint()..color = kTeal.withValues(alpha: .35 + v * .65));
    }
  }

  @override
  bool shouldRepaint(covariant _VizPainter old) => true;
}

/* ============================================================
   المشغل المصغّر العائم
   ============================================================ */
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PlayerService.I;
    return StreamBuilder<Track?>(
      stream: p.currentStream,
      builder: (context, snap) {
        final t = p.current;
        if (t == null) return const SizedBox(height: 84);
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 84),
          child: GestureDetector(
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const PlayingScreen())),
            child: Container(
              height: 60,
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(30),
                boxShadow: const [BoxShadow(color: Color(0x1F0F172A), blurRadius: 24, offset: Offset(0, 8))],
              ),
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Image.network(t.thumb,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(width: 44, height: 44, color: kSoft)),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kInk)),
                        const SizedBox(height: 2),
                        Text(t.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: kMuted)),
                      ],
                    ),
                  ),
                  StreamBuilder<PlayerState>(
                    stream: p.player.playerStateStream,
                    builder: (c, s) {
                      final playing = s.data?.playing ?? false;
                      return GestureDetector(
                        onTap: () => p.toggle(),
                        child: Container(
                          width: 34,
                          height: 34,
                          margin: const EdgeInsets.only(left: 6),
                          decoration: const BoxDecoration(color: kTeal, shape: BoxShape.circle),
                          child: Icon(playing ? Icons.pause : Icons.play_arrow,
                              color: Colors.white, size: 19),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 10),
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
   التاب بار العائم (٤ أيقونات، المفتوح في pill تيل)
   ============================================================ */
class SadaNav extends StatefulWidget {
  final int index;
  final ValueChanged<int> onTap;
  const SadaNav({super.key, required this.index, required this.onTap});

  @override
  State<SadaNav> createState() => _SadaNavState();
}

class _SadaNavState extends State<SadaNav> with SingleTickerProviderStateMixin {
  static const _items = <(IconData, String)>[
    (Icons.home_rounded, 'الرئيسية'),
    (Icons.search_rounded, 'البحث'),
    (Icons.download_rounded, 'التنزيلات'),
    (Icons.favorite_rounded, 'المفضلة'),
  ];

  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    _c.value = 1;
  }

  @override
  void didUpdateWidget(covariant SadaNav old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, 14 + MediaQuery.of(context).padding.bottom * 0.4),
      child: Container(
        height: 68,
        decoration: BoxDecoration(
          color: kCard,
          borderRadius: BorderRadius.circular(34),
          boxShadow: const [BoxShadow(color: Color(0x240F172A), blurRadius: 30, offset: Offset(0, 10))],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (var i = 0; i < _items.length; i++) _item(i),
          ],
        ),
      ),
    );
  }

  Widget _item(int i) {
    final active = widget.index == i;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onTap(i),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final scale = active ? 1 + 0.14 * math.sin(math.pi * math.min(1, t * 1.5)) : 1.0;
          return SizedBox(
            width: 62,
            height: 44,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: active ? 60 : 44,
                height: 42,
                decoration: BoxDecoration(
                  color: active ? kTeal : Colors.transparent,
                  borderRadius: BorderRadius.circular(21),
                ),
                child: Transform.scale(
                  scale: scale,
                  child: Icon(_items[i].$1, size: 21, color: active ? Colors.white : kGray),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
