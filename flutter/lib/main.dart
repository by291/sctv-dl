import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sctv_mobile/core/data/data.dart';
import 'package:sctv_mobile/core/media/sctv_audio_handler.dart';

import 'app/providers.dart';
import 'app/sctv_app.dart';

/// Application entry point bootstrapping persistent preferences, OS media
/// session integration, and launching [SctvApp].
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferencesRepository = await PreferencesRepository.create();
  final audioHandler = await _initAudioHandlerQuietly();

  final container = ProviderContainer(
    overrides: [
      preferencesRepositoryProvider.overrideWithValue(preferencesRepository),
      sctvMediaSessionSinkProvider.overrideWithValue(audioHandler),
    ],
  );

  // Start background download recovery off the critical path so first frame
  // rendering is never delayed by native downloader initialization.
  unawaited(_initializeDownloadsQuietly(container));

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const SctvApp(),
    ),
  );
}

Future<SctvAudioHandler?> _initAudioHandlerQuietly() async {
  try {
    return await initSctvAudioHandler();
  } catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'sctv_mobile',
        context: ErrorDescription('while initializing audio_service handler'),
      ),
    );
    return null;
  }
}

Future<void> _initializeDownloadsQuietly(ProviderContainer container) async {
  try {
    await container.read(downloadRepositoryProvider).initialize();
  } catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'sctv_mobile',
        context: ErrorDescription('while initializing download repository'),
      ),
    );
  }
}
