import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import 'services.dart';

const kBg = Color(0xFF0C0D10);
const kBg2 = Color(0xFF14161C);
const kBg3 = Color(0xFF1B1E26);
const kGold = Color(0xFFE5A93C);
const kText = Color(0xFFF4F1EA);
const kMuted = Color(0xFF9A9AA6);
const kLine = Color(0xFF252833);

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
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.dark(
          primary: kGold,
          secondary: kGold,
          surface: kBg2,
        ),
        fontFamily: 'Cairo',
        useMaterial3: true,
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox(),
      ),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;
  bool ready = false;
  final _exploreKey = GlobalKey<ExploreScreenState>();

  int _pageFor(int t) => t <= 1 ? 0 : t - 1;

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
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: kGold)),
      );
    }
    final pages = [
      ExploreScreen(key: _exploreKey),
      const DownloadsScreen(),
      const LibraryScreen(),
    ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const _TopBar(),
            Expanded(child: IndexedStack(index: _pageFor(tab), children: pages)),
            const PlayerBar(),
          ],
        ),
      ),
      bottomNavigationBar: SadaTabBar(
        index: tab,
        onTap: (i) {
          setState(() => tab = i);
          if (i == 1) _exploreKey.currentState?.focusSearch();
        },
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Row(
        children: [
          const Icon(Icons.graphic_eq, color: kGold, size: 26),
          const SizedBox(width: 8),
          const Text('صدى',
              style: TextStyle(
                  color: kGold, fontSize: 24, fontWeight: FontWeight.w800)),
          const Spacer(),
          Text('يوتيوب · أغاني كاملة',
              style: TextStyle(color: kMuted.withValues(alpha: .9), fontSize: 11)),
        ],
      ),
    );
  }
}

/* ------------------------------ استكشاف ------------------------------ */

const kCategories = <String, List<String>>{
  'رائجة': ['عمرو دياب', 'تامر حسني', 'محمد حماقي', 'شيرين عبد الوهاب'],
  'مصرية': ['محمد منير', 'أنغام', 'كايروكي', 'بهاء سلطان'],
  'طرب وكلاسيكيات': ['أم كلثوم', 'عبد الحليم حافظ', 'محمد عبد الوهاب', 'فريد الأطرش'],
  'راب عربي': ['مروان بابلو', 'ويجز', 'أبو الأنوار', 'مسار إجباري'],
  'هادئة': ['موسيقى هادئة عربية', 'بيانو هادي', 'عود عربي'],
  'عالمي': ['The Weeknd', 'Adele', 'Coldplay', 'Dua Lipa'],
};

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});
  @override
  State<ExploreScreen> createState() => ExploreScreenState();
}

class ExploreScreenState extends State<ExploreScreen> {
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();

  void focusSearch() {
    _searchFocus.requestFocus();
  }

  Timer? _debounce;
  String _category = 'رائجة';
  String _filter = 'all';
  String _title = 'أغاني رائجة';
  List<Track> _all = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCategory('رائجة');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _loadCategory(String cat) async {
    setState(() {
      _loading = true;
      _error = null;
      _category = cat;
      _title = cat == 'رائجة' ? 'أغاني رائجة' : cat;
    });
    final terms = kCategories[cat] ?? const <String>[];
    final out = <Track>[];
    final seen = <String>{};
    try {
      final lists = await Future.wait(
          terms.map((t) => YtService.I.search(t, limit: 6).catchError((_) => <Track>[])));
      final maxLen = lists.fold<int>(0, (m, l) => l.length > m ? l.length : m);
      for (var i = 0; i < maxLen; i++) {
        for (final l in lists) {
          if (i < l.length && seen.add(l[i].id)) out.add(l[i]);
        }
      }
      if (!mounted) return;
      setState(() {
        _all = out;
        _loading = false;
        _error = out.isEmpty ? 'مفيش نتايج. اتأكد من النت وجرّب تاني.' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'البحث فشل: $e';
      });
    }
  }

  Future<void> _doSearch(String q) async {
    if (q.trim().isEmpty) {
      _loadCategory(_category);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _title = 'نتايج: $q';
    });
    try {
      final list = await YtService.I.search(q, limit: 25);
      await Store.I.addRecent(q.trim());
      if (!mounted) return;
      setState(() {
        _all = list;
        _loading = false;
        _error = list.isEmpty ? 'مفيش نتايج للبحث ده.' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'البحث فشل: $e';
      });
    }
  }

  List<Track> get _filtered {
    var list = List<Track>.from(_all);
    if (_filter == 'popular') {
      list.sort((a, b) => b.views.compareTo(a.views));
      if (list.length > 20) list = list.sublist(0, 20);
    } else if (_filter == 'full') {
      list = list.where((t) => t.duration >= 90).toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    return RefreshIndicator(
      color: kGold,
      backgroundColor: kBg2,
      onRefresh: () => _loadCategory(_category),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: [
          TextField(
            controller: _searchCtrl,
            focusNode: _searchFocus,
            textInputAction: TextInputAction.search,
            onSubmitted: _doSearch,
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 450), () {
                if (v.trim().length >= 2) _doSearch(v);
              });
            },
            decoration: InputDecoration(
              hintText: 'دوّر على أغنية أو مطرب…',
              hintStyle: const TextStyle(color: kMuted),
              filled: true,
              fillColor: kBg2,
              prefixIcon: const Icon(Icons.search, color: kMuted),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: kLine),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: kLine),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: kGold),
              ),
            ),
            style: const TextStyle(color: kText),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final f in const {
                'all': 'الكل',
                'popular': 'أشهر',
                'full': 'كاملة'
              }.entries) ...[
                _ChipBtn(
                  label: f.value,
                  active: _filter == f.key,
                  onTap: () => setState(() => _filter = f.key),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final c in kCategories.keys) ...[
                  _MoodBtn(
                    label: c,
                    active: _category == c && _searchCtrl.text.isEmpty,
                    onTap: () {
                      _searchCtrl.clear();
                      _loadCategory(c);
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(_title,
              style: const TextStyle(
                  color: kText, fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(color: kGold)),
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
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 190,
                mainAxisExtent: 236,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: list.length,
              itemBuilder: (c, i) => TrackCard(track: list[i], list: list),
            ),
        ],
      ),
    );
  }
}

class _ChipBtn extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _ChipBtn({required this.label, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? kGold.withValues(alpha: .15) : kBg2,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: active ? kGold : kLine),
        ),
        child: Text(label,
            style: TextStyle(
                color: active ? kGold : kMuted,
                fontSize: 13,
                fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class _MoodBtn extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _MoodBtn({required this.label, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: active ? kGold : kBg2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? kGold : kLine),
        ),
        child: Text(label,
            style: TextStyle(
                color: active ? const Color(0xFF1A1206) : kText,
                fontSize: 13.5,
                fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/* ------------------------------ كارت الأغنية ------------------------------ */

class TrackCard extends StatefulWidget {
  final Track track;
  final List<Track> list;
  const TrackCard({super.key, required this.track, required this.list});

  @override
  State<TrackCard> createState() => _TrackCardState();
}

class _TrackCardState extends State<TrackCard> {
  Track get track => widget.track;
  List<Track> get list => widget.list;

  @override
  Widget build(BuildContext context) {
    final isFav = Store.I.isFav(track.id);
    return InkWell(
      onTap: () => _play(context, track, list),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: kBg2,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: PlayerService.I.current?.id == track.id ? kGold : kLine),
        ),
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Image.network(track.thumb,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                            color: kBg3,
                            child: const Icon(Icons.music_note, color: kMuted))),
                  ),
                ),
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                        color: kGold, shape: BoxShape.circle),
                    child: const Icon(Icons.play_arrow,
                        color: Color(0xFF191004), size: 22),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: kText, fontSize: 13, fontWeight: FontWeight.w700)),
            Text(track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: kMuted, fontSize: 11.5)),
            const Spacer(),
            Row(
              children: [
                DownloadButton(track: track),
                const Spacer(),
                InkWell(
                  onTap: () async {
                    await Store.I.toggleFav(track);
                    if (mounted) setState(() {});
                  },
                  child: Icon(isFav ? Icons.favorite : Icons.favorite_border,
                      size: 17, color: isFav ? kGold : kMuted),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => _addToPlaylist(context, track),
                  child: const Icon(Icons.playlist_add, size: 18, color: kMuted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _play(BuildContext context, Track t, List<Track> l) async {
    try {
      await PlayerService.I.playTrack(t, l);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('مش قادر يشغّل: $e'), backgroundColor: kBg3));
      }
    }
  }

  void _addToPlaylist(BuildContext context, Track t) {
    showModalBottomSheet(
      context: context,
      backgroundColor: kBg2,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('ضيف لقائمة',
                  style: TextStyle(
                      color: kText, fontSize: 15, fontWeight: FontWeight.w800)),
            ),
            ...Store.I.playlists.map((p) => ListTile(
                  title: Text(p.name, style: const TextStyle(color: kText)),
                  subtitle: Text('${p.tracks.length} أغنية',
                      style: const TextStyle(color: kMuted, fontSize: 11)),
                  onTap: () async {
                    if (!p.tracks.any((e) => e.id == t.id)) p.tracks.add(t);
                    await Store.I.savePlaylists();
                    if (context.mounted) Navigator.pop(context);
                  },
                )),
            ListTile(
              leading: const Icon(Icons.add, color: kGold),
              title: const Text('قائمة جديدة',
                  style: TextStyle(color: kGold, fontWeight: FontWeight.w700)),
              onTap: () async {
                final name = 'قائمة ${Store.I.playlists.length + 1}';
                Store.I.playlists.add(Playlist(name: name, tracks: [t]));
                await Store.I.savePlaylists();
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class DownloadButton extends StatefulWidget {
  final Track track;
  const DownloadButton({super.key, required this.track});
  @override
  State<DownloadButton> createState() => _DownloadButtonState();
}

class _DownloadButtonState extends State<DownloadButton> {
  double? _pct;
  bool _done = false;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _done = Store.I.isDownloaded(widget.track.id);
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

  Future<void> _start() async {
    setState(() => _pct = 0);
    try {
      final dir = await Store.I.downloadsDir();
      final path = await YtService.I.download(widget.track, dir);
      final t = widget.track.copyWith(localPath: path);
      await Store.I.addDownload(t);
      if (mounted) setState(() { _done = true; _pct = null; });
    } catch (e) {
      if (mounted) {
        setState(() => _pct = null);
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('التنزيل فشل: $e'), backgroundColor: kBg3));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return Row(mainAxisSize: MainAxisSize.min, children: const [
        Icon(Icons.check_circle, color: kGold, size: 15),
        SizedBox(width: 3),
        Text('محفوظة', style: TextStyle(color: kGold, fontSize: 10.5)),
      ]);
    }
    if (_pct != null) {
      return SizedBox(
        width: 44,
        height: 18,
        child: Row(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: _pct! / 100,
                minHeight: 5,
                backgroundColor: kBg3,
                valueColor: const AlwaysStoppedAnimation(kGold),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Text('${_pct!.toInt()}%',
              style: const TextStyle(color: kGold, fontSize: 9.5)),
        ]),
      );
    }
    return InkWell(
      onTap: _start,
      child: const Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.download, size: 15, color: kMuted),
        SizedBox(width: 3),
        Text('تنزيل', style: TextStyle(color: kMuted, fontSize: 10.5)),
      ]),
    );
  }
}

/* ------------------------------ المشغل السفلي ------------------------------ */

class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PlayerService.I;
    return StreamBuilder<Track?>(
      stream: p.currentStream,
      builder: (context, snap) {
        final t = p.current;
        if (t == null) return const SizedBox.shrink();
        return Container(
          decoration: const BoxDecoration(
            color: kBg2,
            border: Border(top: BorderSide(color: kLine)),
          ),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Image.network(t.thumb,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            Container(width: 44, height: 44, color: kBg3)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(t.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: kText,
                                fontSize: 13,
                                fontWeight: FontWeight.w700)),
                        Text(t.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: kMuted, fontSize: 11)),
                      ],
                    ),
                  ),
                  StreamBuilder<PlayerState>(
                    stream: p.player.playerStateStream,
                    builder: (c, s) {
                      final playing = s.data?.playing ?? false;
                      return IconButton(
                        onPressed: () => p.toggle(),
                        icon: Icon(playing ? Icons.pause_circle : Icons.play_circle,
                            color: kGold, size: 38),
                      );
                    },
                  ),
                  IconButton(
                    onPressed: () => p.next(),
                    icon: const Icon(Icons.skip_next, color: kText),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const NowPlaying())),
                    icon: const Icon(Icons.open_in_full, color: kMuted, size: 20),
                  ),
                ],
              ),
              StreamBuilder<Duration>(
                stream: p.player.positionStream,
                builder: (c, s) {
                  final pos = s.data ?? Duration.zero;
                  final dur = p.player.duration ?? Duration.zero;
                  final max = dur.inMilliseconds.toDouble().clamp(1.0, double.infinity).toDouble();
                  return SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 12),
                      activeTrackColor: kGold,
                      inactiveTrackColor: kBg3,
                      thumbColor: kGold,
                    ),
                    child: Slider(
                      value: pos.inMilliseconds.toDouble().clamp(0.0, max).toDouble(),
                      max: max,
                      onChanged: (v) =>
                          p.player.seek(Duration(milliseconds: v.toInt())),
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

/* ------------------------------ شاشة الاستماع ------------------------------ */

class NowPlaying extends StatefulWidget {
  const NowPlaying({super.key});
  @override
  State<NowPlaying> createState() => _NowPlayingState();
}

class _NowPlayingState extends State<NowPlaying> {
  @override
  Widget build(BuildContext context) {
    final p = PlayerService.I;
    final t = p.current;
    if (t == null) return const Scaffold(body: Center(child: Text('مفيش أغنية')));
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.expand_more, color: kText)),
        actions: [
          IconButton(
            onPressed: () => showModalBottomSheet(
              context: context,
              backgroundColor: kBg2,
              builder: (_) => SafeArea(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('قائمة الانتظار',
                          style: TextStyle(
                              color: kText,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                    ),
                    ...p.queue.asMap().entries.map((e) => ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(e.value.thumb,
                                width: 40, height: 40, fit: BoxFit.cover),
                          ),
                          title: Text(e.value.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: e.key == p.index ? kGold : kText,
                                  fontSize: 13)),
                          subtitle: Text(e.value.artist,
                              style:
                                  const TextStyle(color: kMuted, fontSize: 11)),
                          onTap: () {
                            p.index = e.key;
                            p.playTrack(e.value, p.queue);
                            Navigator.pop(context);
                          },
                        )),
                  ],
                ),
              ),
            ),
            icon: const Icon(Icons.queue_music, color: kText),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Column(
          children: [
            const Spacer(),
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Image.network(t.thumb,
                  width: 280,
                  height: 280,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      Container(width: 280, height: 280, color: kBg3)),
            ),
            const SizedBox(height: 22),
            Text(t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: kText, fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(t.artist,
                style: const TextStyle(color: kMuted, fontSize: 13)),
            const SizedBox(height: 14),
            const Viz(height: 70),
            StreamBuilder<Duration>(
              stream: p.player.positionStream,
              builder: (c, s) {
                final pos = s.data ?? Duration.zero;
                final dur = p.player.duration ?? Duration.zero;
                final max = dur.inMilliseconds.toDouble().clamp(1.0, double.infinity).toDouble();
                return Column(
                  children: [
                    Slider(
                      value: pos.inMilliseconds.toDouble().clamp(0.0, max).toDouble(),
                      max: max,
                      activeColor: kGold,
                      inactiveColor: kBg3,
                      onChanged: (v) =>
                          p.player.seek(Duration(milliseconds: v.toInt())),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_fmt(pos), style: const TextStyle(color: kMuted, fontSize: 11)),
                          Text(_fmt(dur), style: const TextStyle(color: kMuted, fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  onPressed: () => setState(p.toggleShuffle),
                  icon: Icon(Icons.shuffle,
                      color: p.shuffle ? kGold : kMuted, size: 22),
                ),
                IconButton(
                  onPressed: () => p.next(step: -1),
                  icon: const Icon(Icons.skip_previous, color: kText, size: 34),
                ),
                StreamBuilder<PlayerState>(
                  stream: p.player.playerStateStream,
                  builder: (c, s) {
                    final playing = s.data?.playing ?? false;
                    return IconButton(
                      onPressed: () => p.toggle(),
                      icon: Icon(playing ? Icons.pause_circle : Icons.play_circle,
                          color: kGold, size: 68),
                    );
                  },
                ),
                IconButton(
                  onPressed: () => p.next(),
                  icon: const Icon(Icons.skip_next, color: kText, size: 34),
                ),
                IconButton(
                  onPressed: () => setState(p.cycleRepeat),
                  icon: Icon(
                      p.repeatMode == 2
                          ? Icons.repeat_one
                          : Icons.repeat,
                      color: p.repeatMode == 0 ? kMuted : kGold,
                      size: 22),
                ),
              ],
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

/// مؤشر ترددات حقيقي من صوت المشغل (Android Visualizer).
class Viz extends StatefulWidget {
  final double height;
  const Viz({super.key, this.height = 70});
  @override
  State<Viz> createState() => _VizState();
}

class _VizState extends State<Viz> {
  static const _viz = MethodChannel('sada/viz');
  static const _stream = EventChannel('sada/vizStream');
  StreamSubscription? _sub;
  List<int> _bars = List<int>.filled(48, 0);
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
        final vals = e.map((v) => (v as num).toInt()).toList();
        setState(() => _bars = vals);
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
    final paint = Paint()..color = kGold;
    for (var i = 0; i < n; i++) {
      final v = (bars[i].clamp(0, 255)) / 255.0;
      final h = math.max(3.0, v * size.height);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(i * bw + bw * 0.18, (size.height - h) / 2, bw * 0.64, h),
        const Radius.circular(2),
      );
      canvas.drawRRect(rect, paint..color = kGold.withValues(alpha: .35 + v * .65));
    }
  }

  @override
  bool shouldRepaint(covariant _VizPainter old) => true;
}

/* ------------------------------ التنزيلات ------------------------------ */

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});
  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  int _totalBytes = 0;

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
    if (mounted) setState(() => _totalBytes = total);
  }

  @override
  Widget build(BuildContext context) {
    final list = Store.I.downloads;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        Row(
          children: [
            const Text('التنزيلات',
                style: TextStyle(
                    color: kText, fontSize: 17, fontWeight: FontWeight.w800)),
            const Spacer(),
            Text(
                '${list.length} أغنية · ${(_totalBytes / 1048576).toStringAsFixed(1)} ميجا',
                style: const TextStyle(color: kGold, fontSize: 12)),
          ],
        ),
        const SizedBox(height: 6),
        const Text('الملفات على جهازك وتشتغل من غير نت.',
            style: TextStyle(color: kMuted, fontSize: 12)),
        const SizedBox(height: 12),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(
                child: Text('مفيش حاجة محفوظة لسه. دوس «تنزيل» على أي أغنية.',
                    style: TextStyle(color: kMuted))),
          ),
        ...list.map((t) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: kBg2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kLine)),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(t.thumb,
                        width: 46,
                        height: 46,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            Container(width: 46, height: 46, color: kBg3)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: kText,
                                fontSize: 13,
                                fontWeight: FontWeight.w700)),
                        Text(t.artist,
                            style:
                                const TextStyle(color: kMuted, fontSize: 11)),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => PlayerService.I.playTrack(t, list),
                    icon: const Icon(Icons.play_arrow, color: kGold),
                  ),
                  IconButton(
                    onPressed: () async {
                      await Store.I.removeDownload(t);
                      setState(() {});
                      _calc();
                    },
                    icon: const Icon(Icons.delete_outline, color: kMuted),
                  ),
                ],
              ),
            )),
      ],
    );
  }
}

/* ------------------------------ مكتبتي ------------------------------ */

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _nameCtrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        const Text('المفضلة',
            style: TextStyle(
                color: kText, fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (Store.I.favorites.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text('مفيش مفضلة لسه. دوس القلب على أي أغنية.',
                style: TextStyle(color: kMuted, fontSize: 12.5)),
          ),
        ...Store.I.favorites.map((t) => _row(t, Store.I.favorites, () async {
              await Store.I.toggleFav(t);
              setState(() {});
            })),
        const SizedBox(height: 22),
        const Text('قوائم التشغيل',
            style: TextStyle(
                color: kText, fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _nameCtrl,
                style: const TextStyle(color: kText),
                decoration: InputDecoration(
                  hintText: 'اسم قائمة جديدة…',
                  hintStyle: const TextStyle(color: kMuted),
                  filled: true,
                  fillColor: kBg2,
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: kLine)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: kLine)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: kGold, foregroundColor: const Color(0xFF1A1206)),
              onPressed: () async {
                final name = _nameCtrl.text.trim();
                if (name.isEmpty) return;
                Store.I.playlists.add(Playlist(name: name));
                await Store.I.savePlaylists();
                _nameCtrl.clear();
                setState(() {});
              },
              child: const Text('إنشاء'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...Store.I.playlists.map((p) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                  color: kBg2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kLine)),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                iconColor: kGold,
                collapsedIconColor: kMuted,
                title: Text(p.name,
                    style: const TextStyle(
                        color: kText,
                        fontSize: 14,
                        fontWeight: FontWeight.w700)),
                subtitle: Text('${p.tracks.length} أغنية',
                    style: const TextStyle(color: kMuted, fontSize: 11)),
                children: p.tracks
                    .map((t) => _row(t, p.tracks, () async {
                          p.tracks.removeWhere((e) => e.id == t.id);
                          await Store.I.savePlaylists();
                          setState(() {});
                        }))
                    .toList(),
              ),
            )),
      ],
    );
  }

  Widget _row(Track t, List<Track> list, VoidCallback onRemove) {
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
          color: kBg3, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.network(t.thumb,
                width: 40,
                height: 40,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Container(width: 40, height: 40, color: kBg2)),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: kText,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700)),
                Text(t.artist,
                    style: const TextStyle(color: kMuted, fontSize: 10.5)),
              ],
            ),
          ),
          IconButton(
              onPressed: () => PlayerService.I.playTrack(t, list),
              icon: const Icon(Icons.play_arrow, color: kGold, size: 20)),
          IconButton(
              onPressed: onRemove,
              icon: const Icon(Icons.close, color: kMuted, size: 18)),
        ],
      ),
    );
  }
}

/* ------------------------------ الشريط السفلي ------------------------------ */
/// شريط سفلي بأربع تبويبات وأيقونات متحركة (زي tabbar.html) بألوان صدى.
class SadaTabBar extends StatefulWidget {
  final int index;
  final ValueChanged<int> onTap;
  const SadaTabBar({super.key, required this.index, required this.onTap});

  @override
  State<SadaTabBar> createState() => _SadaTabBarState();
}

class _SadaTabBarState extends State<SadaTabBar>
    with SingleTickerProviderStateMixin {
  static const _items = <(IconData, String)>[
    (Icons.home_rounded, 'الرئيسية'),
    (Icons.search_rounded, 'البحث'),
    (Icons.download_rounded, 'التنزيلات'),
    (Icons.library_music_rounded, 'مكتبتي'),
  ];

  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 480));

  @override
  void initState() {
    super.initState();
    _c.value = 1;
  }

  @override
  void didUpdateWidget(covariant SadaTabBar old) {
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
    return Container(
      decoration: const BoxDecoration(
        color: kBg2,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: kLine)),
      ),
      padding: EdgeInsets.only(
          top: 8, bottom: 8 + MediaQuery.of(context).padding.bottom),
      child: Row(
        children: [
          for (var i = 0; i < _items.length; i++) Expanded(child: _tab(i)),
        ],
      ),
    );
  }

  Widget _tab(int i) {
    final active = widget.index == i;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onTap(i),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final bounce = active
              ? 1 + 0.16 * math.sin(math.pi * math.min(1, t * 1.5))
              : 1.0;
          final swing = active ? 0.14 * math.sin(math.pi * t) : 0.0;
          final dir = i.isEven ? 1.0 : -1.0;
          return SizedBox(
            height: 54,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      opacity: active ? 1 : 0,
                      child: Container(
                        width: 56,
                        height: 32,
                        decoration: BoxDecoration(
                          color: kGold.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                    Transform.rotate(
                      angle: swing * dir,
                      child: Transform.scale(
                        scale: bounce,
                        child: Icon(_items[i].$1,
                            color: active ? kGold : kMuted, size: 23),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(_items[i].$2,
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: active ? kGold : kMuted)),
              ],
            ),
          );
        },
      ),
    );
  }
}
