import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../call_recorder/models/recording_metadata.dart';
import '../call_recorder/services/recording_repository.dart';
import 'audio_player_controller.dart';

class RecordingsScreen extends StatefulWidget {
  const RecordingsScreen({super.key});

  @override
  State<RecordingsScreen> createState() => _RecordingsScreenState();
}

class _RecordingsScreenState extends State<RecordingsScreen> {
  final _repo = RecordingRepository();
  late final AudioPlayerController _audioController;

  List<RecordingMetadata> _recordings = [];
  String? _expandedId;

  @override
  void initState() {
    super.initState();
    _audioController = AudioPlayerController()
      ..onStateChanged = () {
        if (mounted) setState(() {});
      };
    _loadRecordings();
  }

  void _loadRecordings() {
    setState(() {
      _recordings = _repo.getAllRecordings();
    });
  }

  @override
  void dispose() {
    _audioController.dispose();
    super.dispose();
  }

  void _toggleExpand(String id, String path) {
    if (_expandedId == id) {
      _expandedId = null;
      _audioController.stop();
    } else {
      _expandedId = id;
      _audioController.stop();
      // Optionally start playing immediately when expanded:
      // _audioController.play(path);
    }
    setState(() {});
  }

  Future<void> _deleteRecording(RecordingMetadata record) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text('Delete Recording?'),
        content: const Text('This will permanently delete the audio file.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    if (_expandedId == record.id) {
      _audioController.stop();
      _expandedId = null;
    }

    await _repo.deleteRecording(record.id);
    final file = File(record.filePath);
    if (await file.exists()) {
      await file.delete();
    }
    _loadRecordings();
  }

  Future<void> _shareRecording(RecordingMetadata record) async {
    final xFile = XFile(record.filePath);
    final name = record.callerName ?? record.callerNumber ?? 'Unknown';
    final date = DateFormat('MMM d, yyyy').format(record.timestamp);
    await SharePlus.instance.share(
      ShareParams(
        files: [xFile],
        text: 'Call recording with $name on $date',
      )
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Recordings',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: _recordings.isEmpty
          ? Center(
              child: Text(
                'No recordings yet.',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _recordings.length,
              itemBuilder: (context, index) {
                final record = _recordings[index];
                final isExpanded = _expandedId == record.id;
                
                final title = record.callerName ?? record.callerNumber ?? 'Unknown Caller';
                final subtitle = DateFormat('MMM d, yyyy • h:mm a').format(record.timestamp);

                return AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141414),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isExpanded ? const Color(0xFFFF1744).withValues(alpha: 0.4) : Colors.white12,
                      width: 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        onTap: () => _toggleExpand(record.id, record.filePath),
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFFFF1744).withValues(alpha: 0.15),
                          child: const Icon(Icons.person, color: Color(0xFFFF1744)),
                        ),
                        title: Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                        ),
                        subtitle: Text(
                          subtitle,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 13),
                        ),
                        trailing: Text(
                          _formatDuration(record.duration),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.7),
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (isExpanded)
                        _buildPlaybackControls(record),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _buildPlaybackControls(RecordingMetadata record) {
    final isPlaying = _audioController.isPlaying;
    final pos = _audioController.position;
    final dur = _audioController.duration;
    
    // Protect against division by zero or weird states
    double sliderValue = 0;
    if (dur.inMilliseconds > 0 && pos.inMilliseconds <= dur.inMilliseconds) {
      sliderValue = pos.inMilliseconds / dur.inMilliseconds;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        children: [
          Divider(color: Colors.white.withValues(alpha: 0.08)),
          const SizedBox(height: 12),
          Row(
            children: [
              GestureDetector(
                onTap: () => _audioController.toggle(record.filePath),
                child: CircleAvatar(
                  radius: 24,
                  backgroundColor: const Color(0xFFFF1744),
                  child: Icon(
                    isPlaying ? Icons.pause : Icons.play_arrow,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 4,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                        activeTrackColor: const Color(0xFFFF1744),
                        inactiveTrackColor: Colors.white.withValues(alpha: 0.1),
                        thumbColor: Colors.white,
                      ),
                      child: Slider(
                        value: sliderValue.clamp(0.0, 1.0),
                        onChanged: (val) {
                          if (dur.inMilliseconds > 0) {
                            final newMs = (val * dur.inMilliseconds).round();
                            _audioController.seek(Duration(milliseconds: newMs));
                          }
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _formatDuration(pos),
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 12),
                          ),
                          Text(
                            _formatDuration(dur.inMilliseconds > 0 ? dur : record.duration),
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => _deleteRecording(record),
                icon: const Icon(Icons.delete_outline, size: 20, color: Colors.white54),
                label: const Text('Delete', style: TextStyle(color: Colors.white54)),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: () => _shareRecording(record),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.1),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.share, size: 18),
                label: const Text('Share'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
