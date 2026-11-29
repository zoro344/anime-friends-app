import 'dart:async';

import 'package:video_player/video_player.dart';

import '../../anime/domain/models/anime_source_models.dart';
import '../domain/anime_player.dart';

/// Native-backed Flutter video playback adapter.
///
/// Accepts only ordinary HTTP(S) media URLs supplied by a source
/// that the user is authorized to access.
class VideoPlayerAdapter implements AnimePlayer {
  VideoPlayerController? _controller;
  final StreamController<AnimePlayerState> _states =
      StreamController<AnimePlayerState>.broadcast();

  AnimePlayerState _currentState = const AnimePlayerState();
  bool _disposed = false;

  VideoPlayerController? get controller => _controller;

  @override
  Stream<AnimePlayerState> get states => _states.stream;

  @override
  AnimePlayerState get currentState => _currentState;

  void _emit(AnimePlayerState state) {
    if (_disposed || _states.isClosed) return;
    _currentState = state;
    _states.add(state);
  }

  void _syncState() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final value = controller.value;
    final status = value.hasError
        ? AnimePlayerStatus.error
        : value.isPlaying
            ? AnimePlayerStatus.playing
            : value.duration > Duration.zero &&
                    value.position >= value.duration
                ? AnimePlayerStatus.completed
                : AnimePlayerStatus.paused;

    _emit(
      AnimePlayerState(
        status: status,
        position: value.position,
        duration: value.duration,
        errorMessage: value.hasError ? value.errorDescription : null,
      ),
    );
  }

  @override
  Future<void> initialize(
    ResolvedAnimeEpisode episode,
    AnimeVideoVariant selectedVideo,
  ) async {
    final uri = Uri.tryParse(selectedVideo.url);
    if (uri == null ||
        !uri.hasAuthority ||
        !const ['http', 'https'].contains(uri.scheme)) {
      throw const FormatException('The video URL is invalid.');
    }

    _emit(const AnimePlayerState(status: AnimePlayerStatus.loading));

    final previous = _controller;
    if (previous != null) {
      previous.removeListener(_syncState);
      await previous.dispose();
    }

    final next = VideoPlayerController.networkUrl(
      uri,
      httpHeaders: selectedVideo.headers,
    );

    _controller = next;
    next.addListener(_syncState);

    try {
      await next.initialize();
      await next.setLooping(false);
      _syncState();
    } catch (error) {
      _emit(
        AnimePlayerState(
          status: AnimePlayerStatus.error,
          errorMessage: error.toString(),
        ),
      );
      rethrow;
    }
  }

  @override
  Future<void> play() async {
    await _controller?.play();
    _syncState();
  }

  @override
  Future<void> pause() async {
    await _controller?.pause();
    _syncState();
  }

  @override
  Future<void> seek(Duration position) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final duration = controller.value.duration;
    final target = Duration(
      milliseconds: position.inMilliseconds
          .clamp(0, duration.inMilliseconds).toInt(),
    );
    await controller.seekTo(target);
    _syncState();
  }

  @override
  Future<void> setVolume(double volume) async {
    await _controller?.setVolume(volume.clamp(0.0, 1.0).toDouble());
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    await _controller?.setPlaybackSpeed(speed.clamp(0.25, 2.0).toDouble());
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;

    final controller = _controller;
    _controller = null;

    if (controller != null) {
      controller.removeListener(_syncState);
      await controller.dispose();
    }

    await _states.close();
  }
}
