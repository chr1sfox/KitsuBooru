import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'features/feed/feed.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  applyImageCacheLimits(
      PaintingBinding.instance.imageCache, const RamBudgetConfig());
  runApp(const ProviderScope(child: KitsuApp()));
}
