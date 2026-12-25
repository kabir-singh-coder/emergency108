import 'dart:async';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/app_config.dart';
import 'core/routing/app_router.dart';
import 'core/services/realtime_service.dart';
import 'core/theme/app_theme.dart';
import 'features/helping_hand/data/helping_hand_repository.dart';

void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();

    FlutterError.onError = (FlutterErrorDetails details) {
      debugPrint('Flutter error: ${details.exception}');
      debugPrintStack(stackTrace: details.stack);
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      debugPrint('Platform error: $error');
      debugPrintStack(stackTrace: stack);
      return true;
    };

    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]).catchError((Object e) {
      debugPrint('Orientation setup failed: $e');
    });

    try {
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          systemNavigationBarColor: Colors.white,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
      );
    } catch (e) {
      debugPrint('System UI setup failed: $e');
    }

    PaintingBinding.instance.imageCache.maximumSizeBytes = 100 << 20;

    // Launch UI immediately so native background plugins can never block or crash startup
    runApp(const ProviderScope(child: AppInit()));

    // Initialize optional native services asynchronously after first frame
    unawaited(_initOptionalServices());
  }, (Object error, StackTrace stack) {
    debugPrint('Uncaught app error: $error');
    debugPrintStack(stackTrace: stack);
  });
}

Future<void> _initOptionalServices() async {
  try {
    await Firebase.initializeApp();
  } catch (e) {
    debugPrint('Firebase skipped (running in local mode): $e');
  }

  try {
    const initializationSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await FlutterLocalNotificationsPlugin().initialize(initializationSettings);
  } catch (e) {
    debugPrint('Local notifications skipped: $e');
  }
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Emergency 108',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: router,
    );
  }
}

class AppInit extends ConsumerStatefulWidget {
  const AppInit({super.key});

  @override
  ConsumerState<AppInit> createState() => _AppInitState();
}

class _AppInitState extends ConsumerState<AppInit> with WidgetsBindingObserver {
  RealtimeService? _realtime;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        _realtime = ref.read(realtimeServiceProvider);
        _realtime?.addOnConnect(() async {
          try {
            final repo = ref.read(helpingHandRepositoryProvider);
            await repo.flushQueuedLocations();
          } catch (_) {}
        });

        if (AppConfig.hasBackend) {
          final wsUrl = '${AppConfig.wsBaseUrl}/ws';
          _realtime?.connect(url: wsUrl, topic: '/topic/emergency-events');
        }
      } catch (e) {
        debugPrint('Realtime init skipped: $e');
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _realtime?.disconnect();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      try {
        final repo = ref.read(helpingHandRepositoryProvider);
        repo.flushQueuedLocations();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return const MyApp();
  }
}
