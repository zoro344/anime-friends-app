import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../../app/app_colors.dart';
import '../../../anime/domain/models/anime_source_models.dart';
import '../../data/video_player_adapter.dart';
import '../../domain/anime_player.dart';

class AnimeVideoPlayerScreen extends StatefulWidget {
  final ResolvedAnimeEpisode episode;
  final AnimeVideoVariant initialVideo;

  const AnimeVideoPlayerScreen({
    super.key,
    required this.episode,
    required this.initialVideo,
  });

  @override
  State<AnimeVideoPlayerScreen> createState() =>
      _AnimeVideoPlayerScreenState();
}

class _AnimeVideoPlayerScreenState
    extends State<AnimeVideoPlayerScreen> {
  late final VideoPlayerAdapter _player;
  StreamSubscription<AnimePlayerState>? _subscription;

  AnimePlayerState _state = const AnimePlayerState(
    status: AnimePlayerStatus.loading,
  );

  AnimeVideoVariant? _selectedVideo;
  bool _controlsVisible = true;
  double _speed = 1.0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _player = VideoPlayerAdapter();
    _selectedVideo = widget.initialVideo;
    _subscription = _player.states.listen((state) {
      if (!mounted) return;
      setState(() => _state = state);
    });
    _initialize(widget.initialVideo);
  }

  Future<void> _initialize(AnimeVideoVariant video) async {
    setState(() {
      _error = null;
      _state = const AnimePlayerState(
        status: AnimePlayerStatus.loading,
      );
    });

    try {
      await _player.initialize(widget.episode, video);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _togglePlayback() async {
    if (_state.status == AnimePlayerStatus.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  String _time(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60);
    final seconds = value.inSeconds.remainder(60);
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:'
          '${seconds.toString().padLeft(2, '0')}';
    }
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _subscription?.cancel();
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _player.controller;
    final initialized =
        controller != null && controller.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.episode.episode.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _error != null
                    ? _errorView()
                    : initialized
                        ? AspectRatio(
                            aspectRatio:
                                controller.value.aspectRatio > 0
                                    ? controller.value.aspectRatio
                                    : 16 / 9,
                            child: GestureDetector(
                              onTap: () => setState(
                                () => _controlsVisible =
                                    !_controlsVisible,
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  VideoPlayer(controller),
                                  if (_controlsVisible)
                                    _centerControls(),
                                ],
                              ),
                            ),
                          )
                        : const CircularProgressIndicator(
                            color: AppColors.secondary,
                          ),
              ),
            ),
            if (initialized) _playbackControls(controller),
          ],
        ),
      ),
    );
  }

  Widget _centerControls() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.38),
      ),
      child: SizedBox.expand(
        child: Center(
          child: IconButton(
            iconSize: 58,
            color: Colors.white,
            onPressed: _togglePlayback,
            icon: Icon(
              _state.status == AnimePlayerStatus.playing
                  ? Icons.pause_circle_filled
                  : Icons.play_circle_fill,
            ),
          ),
        ),
      ),
    );
  }

  Widget _playbackControls(VideoPlayerController controller) {
    final position = _state.position;
    final duration = _state.duration;
    final max = duration.inMilliseconds > 0
        ? duration.inMilliseconds.toDouble()
        : 1.0;
    final value = position.inMilliseconds
        .clamp(0, duration.inMilliseconds)
        .toDouble();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
      color: const Color(0xFF111820),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                _time(position),
                style: const TextStyle(color: Colors.white70),
              ),
              Expanded(
                child: Slider(
                  value: value.clamp(0.0, max),
                  max: max,
                  activeColor: AppColors.secondary,
                  onChanged: (next) => _player.seek(
                    Duration(milliseconds: next.round()),
                  ),
                ),
              ),
              Text(
                _time(duration),
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                color: Colors.white,
                onPressed: () => _player.seek(
                  position - const Duration(seconds: 10),
                ),
                icon: const Icon(Icons.replay_10),
              ),
              IconButton(
                color: Colors.white,
                onPressed: _togglePlayback,
                icon: Icon(
                  _state.status == AnimePlayerStatus.playing
                      ? Icons.pause
                      : Icons.play_arrow,
                ),
              ),
              IconButton(
                color: Colors.white,
                onPressed: () => _player.seek(
                  position + const Duration(seconds: 10),
                ),
                icon: const Icon(Icons.forward_10),
              ),
              const Spacer(),
              PopupMenuButton<double>(
                initialValue: _speed,
                color: const Color(0xFF202B35),
                onSelected: (speed) async {
                  setState(() => _speed = speed);
                  await _player.setPlaybackSpeed(speed);
                },
                itemBuilder: (_) => [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                    .map(
                      (speed) => PopupMenuItem(
                        value: speed,
                        child: Text(
                          '${speed}x',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    )
                    .toList(),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    '${_speed}x',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
          if (widget.episode.videos.length > 1)
            Row(
              children: [
                const Icon(
                  Icons.high_quality_outlined,
                  color: Colors.white70,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButton<AnimeVideoVariant>(
                    isExpanded: true,
                    dropdownColor: const Color(0xFF202B35),
                    value: _selectedVideo,
                    style: const TextStyle(color: Colors.white),
                    items: widget.episode.videos
                        .map(
                          (video) => DropdownMenuItem(
                            value: video,
                            child: Text(video.quality),
                          ),
                        )
                        .toList(),
                    onChanged: (video) {
                      if (video == null) return;
                      setState(() => _selectedVideo = video);
                      _initialize(video);
                    },
                  ),
                ),
              ],
            ),
          if (widget.episode.subtitles.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${widget.episode.subtitles.length} subtitle track(s) '
                'available from source',
                style: const TextStyle(color: Colors.white54),
              ),
            ),
        ],
      ),
    );
  }

  Widget _errorView() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.error_outline,
            color: Colors.orangeAccent,
            size: 42,
          ),
          const SizedBox(height: 12),
          const Text(
            'Unable to play this video',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _error ?? 'The selected source could not be opened.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => _initialize(_selectedVideo!),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
