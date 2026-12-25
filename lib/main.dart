
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:async';
import 'dart:ui';
import 'core/theme/app_theme.dart';
import 'core/routing/app_router.dart';
import 'core/services/fcm_notification_service.dart';
import 'core/config/app_config.dart';
import 'core/services/realtime_service.dart';
import 'features/helping_hand/data/helping_hand_repository.dart';
import 'core/services/background_service.dart';
import 'package:workmanager/workmanager.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Background message handler - must be top-level function
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    await FCMNotificationService.handleBackgroundMessage(message);
  } catch (e) {
    debugPrint('Firebase background initialization failed: $e');
  }
}

void main() async {
  runZonedGuarded(() async {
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

    try {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    } catch (e) {
      debugPrint('Orientation setup failed: $e');
    }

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

    try {
      PaintingBinding.instance.imageCache.maximumSizeBytes = 100 << 20;
    } catch (e) {
      debugPrint('Image cache setup failed: $e');
    }

    var firebaseReady = false;
    try {
      await Firebase.initializeApp();
      firebaseReady = true;
    } catch (e) {
      debugPrint('Firebase initialization failed; continuing offline: $e');
    }

    try {
      const initializationSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await FlutterLocalNotificationsPlugin().initialize(initializationSettings);
    } catch (e) {
      debugPrint('Local notifications setup failed: $e');
    }

    try {
      await Workmanager().initialize(callbackDispatcher);
    } catch (e) {
      debugPrint('Background worker setup failed: $e');
    }
    try {
      await registerPeriodicFlush();
    } catch (e) {
      debugPrint('Background task registration failed: $e');
    }

    if (firebaseReady) {
      try {
        FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
      } catch (e) {
        debugPrint('Firebase message handler setup failed: $e');
      }
    }

    runApp(const ProviderScope(child: AppInit()));
  }, (Object error, StackTrace stack) {
    debugPrint('Uncaught app error: $error');
    debugPrintStack(stackTrace: stack);
  });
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
    // Delay connecting until first frame to ensure providers are ready
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _realtime = ref.read(realtimeServiceProvider);
      // on connect, flush queued HelpingHand locations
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
      // On resume, attempt to flush queued locations
      final repo = ref.read(helpingHandRepositoryProvider);
      repo.flushQueuedLocations();
    }
  }

  @override
  Widget build(BuildContext context) {
    return const MyApp();
  }
}
