// يبني صور لكل شاشة (golden) عشان نقدر نبص عليها من غير جهاز.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:esma3/main.dart';
import 'package:esma3/services.dart';

const _tracks = [
  {'id': 'aaaaaaaaaaa', 'title': 'موج بعيد', 'artist': 'سلامي وائل', 'duration': 232, 'views': 1200000, 'thumb': 'https://x/1.jpg'},
  {'id': 'bbbbbbbbbbb', 'title': 'رسالة قديمة', 'artist': 'آدم شرف', 'duration': 198, 'views': 900000, 'thumb': 'https://x/2.jpg'},
  {'id': 'ccccccccccc', 'title': 'تملي معاك', 'artist': 'عمرو دياب', 'duration': 265, 'views': 4400000, 'thumb': 'https://x/3.jpg'},
  {'id': 'ddddddddddd', 'title': 'نور العين', 'artist': 'محمد حماقي', 'duration': 244, 'views': 3100000, 'thumb': 'https://x/4.jpg'},
  {'id': 'eeeeeeeeeee', 'title': 'يا مرايتي', 'artist': 'أم كلثوم', 'duration': 301, 'views': 5000000, 'thumb': 'https://x/5.jpg'},
  {'id': 'fffffffffff', 'title': 'ليلة', 'artist': 'تامر حسني', 'duration': 210, 'views': 800000, 'thumb': 'https://x/6.jpg'},
];

Track _track(int i) => Track.fromJson(Map<String, dynamic>.from(_tracks[i % _tracks.length]));

Future<void> _loadMaterialIcons() async {
  try {
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root == null) return;
    final f = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (!f.existsSync()) return;
    final bytes = await f.readAsBytes();
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  } catch (_) {}
}

Future<void> _loadFonts() async {
  for (final name in ['Regular', 'Medium', 'Bold']) {
    try {
      final bytes = await File('assets/fonts/Tajawal-$name.ttf').readAsBytes();
      final loader = FontLoader('Tajawal')
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    } catch (_) {}
  }
}

Future<void> _pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SadaApp());
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 400));
}


Future<void> _tapTab(WidgetTester tester, int i) async {
  final box = tester.getRect(find.byType(SadaNav));
  final w = box.width / 4;
  await tester.tapAt(Offset(box.left + w * (i + 0.5), box.center.dy));
  await tester.pump(const Duration(milliseconds: 450));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await _loadFonts();
    await _loadMaterialIcons();
    SharedPreferences.setMockInitialValues({
      'fav': [jsonEncode(_tracks[0]), jsonEncode(_tracks[2]), jsonEncode(_tracks[4])],
      'dl': [jsonEncode(_tracks[1]), jsonEncode(_tracks[3])],
      'pl': [jsonEncode({'name': 'هدوء بالليل', 'tracks': [_tracks[0]]})],
      'recent': ['عمرو دياب', 'أغاني هادية'],
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('sada/dl'), (call) async => null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('sada/yt'), (call) async {
      if (call.method == 'search') return _tracks;
      if (call.method == 'extract') return 'https://example.com/a.m4a';
      if (call.method == 'download') return '/tmp/a.m4a';
      return null;
    });
    final prev = FlutterError.onError;
    FlutterError.onError = (details) {
      final s = details.exceptionAsString();
      if (s.contains('HTTP') || s.contains('NetworkImage') || s.contains('image')) return;
      prev?.call(details);
    };
  });

  testWidgets('01 home', (tester) async {
    await _pumpApp(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/01_home.png'));
  });

  testWidgets('02 search', (tester) async {
    await _pumpApp(tester);
    await _tapTab(tester, 1);
    await tester.enterText(find.byType(TextField).first, 'عمرو دياب');
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/02_search.png'));
  });

  testWidgets('03 settings', (tester) async {
    await _pumpApp(tester);
    await _tapTab(tester, 2);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/03_settings.png'));
  });

  testWidgets('04 about', (tester) async {
    await _pumpApp(tester);
    await _tapTab(tester, 3);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/04_about.png'));
  });

  testWidgets('05 downloads', (tester) async {
    await _pumpApp(tester);
    await _tapTab(tester, 2);
    final nav1 = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav1.push(MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: kPage,
        appBar: AppBar(backgroundColor: kPage, elevation: 0, title: const Text('التنزيلات')),
        body: const DownloadsScreen(),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/05_downloads.png'));
  });

  testWidgets('06 library', (tester) async {
    await _pumpApp(tester);
    await _tapTab(tester, 3);
    final nav2 = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav2.push(MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: kPage,
        appBar: AppBar(backgroundColor: kPage, elevation: 0, title: const Text('مكتبتي')),
        body: const LibraryScreen(),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/06_library.png'));
  });

  testWidgets('07 now playing', (tester) async {
    await _pumpApp(tester);
    PlayerService.I.queue
      ..clear()
      ..addAll(List.generate(4, _track));
    PlayerService.I.index = 0;
    await tester.pump(const Duration(milliseconds: 300));
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute(builder: (_) => const PlayingScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/07_now_playing.png'));
  });

  testWidgets('08 settings with snackbar', (tester) async {
    await _pumpApp(tester);
    await _tapTab(tester, 2);
    await tester.tap(find.text('المظهر'), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/08_settings_snack.png'));
  });
}
