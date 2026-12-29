import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/l10n/app_locale_cubit.dart';
import '../../../../core/l10n/app_locale_state.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/duration_formatter.dart';
import '../../../../core/widgets/surface_components.dart';
import '../../../call_recorder/domain/entity/recording_entity.dart';
import '../audio_player_controller.dart';
import '../cubit/recordings_cubit.dart';
import '../cubit/recordings_state.dart';
import '../widgets/waveform_scrubber.dart';

class RecordingsScreen extends StatefulWidget {
  const RecordingsScreen({
    super.key,
    this.initialExpandedId,
    this.showOemSyncButton = true,
    this.onFixAudio,
  });

  final String? initialExpandedId;
  final bool showOemSyncButton;
  final VoidCallback? onFixAudio;

  @override
  State<RecordingsScreen> createState() => _RecordingsScreenState();
}

class _RecordingsScreenState extends State<RecordingsScreen> {
  late final AudioPlayerController _audioController;
  late final TextEditingController _searchController;
  String? _expandedId;

  @override
  void initState() {
    super.initState();
    _expandedId = widget.initialExpandedId;
    _searchController = TextEditingController();
    _audioController = AudioPlayerController()
      ..onStateChanged = () {
        if (mounted) setState(() {});
      };
  }

  @override
  void dispose() {
    _searchController.dispose();
    _audioController.dispose();
    super.dispose();
  }

  String _localizeNotice(RecordingsNotice notice, AppStrings strings) {
    return switch (notice) {
      OemSyncNotice(:final count) => count == 0
          ? strings.oemSyncEmptyBanner
          : strings.oemSyncImportedBanner(count),
      RecordingRenamedNotice() => strings.recordingRenamedNotice,
      RecordingDeletedNotice() => strings.recordingDeletedNotice,
      RecordingsErrorNotice(:final message) => message,
    };
  }

  void _collapseIfHidden(List<RecordingEntity> visible) {
    if (_expandedId != null && !visible.any((r) => r.id == _expandedId)) {
      _audioController.stop();
      setState(() => _expandedId = null);
    }
  }

  void _toggleExpand(String id) {
    setState(() {
      _expandedId = _expandedId == id ? null : id;
    });
    _audioController.stop();
  }

  Future<void> _deleteRecording(
    RecordingEntity record,
    AppStrings strings,
    AppTypography typo,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(strings.deleteDialogTitle, style: typo.headlineMd),
        content: Text(strings.deleteDialogBody, style: typo.bodyMd),
        actions: [
          AppTactileButton(
            label: strings.cancel,
            variant: AppButtonVariant.tertiary,
            minHeight: 40,
            onPressed: () => Navigator.pop(ctx, false),
          ),
          AppTactileButton(
            label: strings.deleteAction,
            variant: AppButtonVariant.primary,
            minHeight: 40,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    if (_expandedId == record.id) {
      await _audioController.stop();
      setState(() => _expandedId = null);
    }
    if (mounted) {
      await context.read<RecordingsCubit>().deleteRecording(record);
    }
  }

  Future<void> _renameRecording(
    RecordingEntity record,
    AppStrings strings,
    AppTypography typo,
  ) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => _RenameRecordingDialog(
        initialValue: record.callerName ?? '',
        strings: strings,
        typo: typo,
      ),
    );
    if (newName == null || !mounted) return;
    await context.read<RecordingsCubit>().renameRecording(record, newName);
  }

  void _onFilterSelected(
    RecordingsState state,
    RecordingsFilter filter,
  ) {
    if (state is RecordingsLoaded && _expandedId != null) {
      final projected = state.copyWith(activeFilter: filter).filteredRecordings;
      _collapseIfHidden(projected);
    }
    context.read<RecordingsCubit>().setFilter(filter);
  }

  void _onSearchChanged(RecordingsState state, String query) {
    if (state is RecordingsLoaded && _expandedId != null) {
      final projected = state.copyWith(searchQuery: query).filteredRecordings;
      _collapseIfHidden(projected);
    }
    context.read<RecordingsCubit>().setSearchQuery(query);
  }

  void _showPlaybackMessage(PlaybackOutcome outcome, AppStrings strings) {
    if (!mounted) return;
    final message = switch (outcome) {
      PlaybackOutcome.fileNotFound => strings.fileNotFoundMessage,
      PlaybackOutcome.playbackError => strings.playbackErrorMessage,
      _ => null,
    };
    if (message == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _onTogglePlayback(
    RecordingEntity record,
    AppStrings strings,
  ) async {
    final outcome = await _audioController.toggle(record.filePath);
    _showPlaybackMessage(outcome, strings);
  }

  Future<void> _onSeek(
    RecordingEntity record,
    Duration target,
    Duration fallbackDuration,
    AppStrings strings,
  ) async {
    final outcome = await _audioController.seekTo(
      record.filePath,
      target,
      fallbackDuration: fallbackDuration,
    );
    _showPlaybackMessage(outcome, strings);
  }

  Future<void> _onSkip(
    RecordingEntity record,
    Duration delta,
    Duration fallbackDuration,
    AppStrings strings,
  ) async {
    final outcome = await _audioController.skipBy(
      record.filePath,
      delta,
      fallbackDuration: fallbackDuration,
    );
    _showPlaybackMessage(outcome, strings);
  }

  Future<void> _shareRecording(
    RecordingEntity record,
    AppStrings strings,
  ) async {
    if (!await File(record.filePath).exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(strings.fileNotFoundMessage)),
          );
      }
      return;
    }
    try {
      final xFile = XFile(record.filePath);
      final name =
          record.callerName ?? record.callerNumber ?? strings.unknownCaller;
      final date = strings.formatTimestamp(record.timestamp);
      await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
          text: strings.shareText(name, date),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(strings.genericErrorBanner)),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppLocaleCubit, AppLocaleState>(
      builder: (context, localeState) {
        final strings = AppStrings.of(localeState.isArabic);
        final typo = AppTypography.forLanguage(localeState.isArabic);

        return BlocConsumer<RecordingsCubit, RecordingsState>(
          listenWhen: (prev, curr) {
            if (curr is! RecordingsLoaded) return false;
            final prevNotice = prev is RecordingsLoaded ? prev.notice : null;
            return curr.notice != null && curr.notice != prevNotice;
          },
          listener: (context, state) {
            if (state is RecordingsLoaded && state.notice != null) {
              final text = _localizeNotice(state.notice!, strings);
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(text)));
              context.read<RecordingsCubit>().clearStatusMessage();
            }
          },
          builder: (context, state) {
            final isSyncing = state is RecordingsLoaded && state.isSyncing;
            final activeFilter = state is RecordingsLoaded
                ? state.activeFilter
                : RecordingsFilter.all;
            final searchQuery =
                state is RecordingsLoaded ? state.searchQuery : '';
            final totalCount =
                state is RecordingsLoaded ? state.recordings.length : 0;

            return Scaffold(
              backgroundColor: AppColors.canvas,
              body: SafeArea(
                child: Column(
                  children: [
                    // ── Header ─────────────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                      child: Row(
                        children: [
                          AppCircleIconButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: strings.backTooltip,
                            onPressed: () => Navigator.maybePop(context),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  strings.recordingsTitle,
                                  style: typo.headlineLg,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (totalCount > 0)
                                  Text(
                                    strings.recordingsCountLabel(totalCount),
                                    style: typo.bodySm,
                                  ),
                              ],
                            ),
                          ),
                          if (widget.showOemSyncButton) ...[
                            const SizedBox(width: 8),
                            _SyncOemButton(
                              label: strings.syncOem,
                              isSyncing: isSyncing,
                              typo: typo,
                              onPressed: isSyncing
                                  ? null
                                  : () => context
                                      .read<RecordingsCubit>()
                                      .syncOemNow(),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // ── Search Bar ─────────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.outline),
                        ),
                        child: TextField(
                          controller: _searchController,
                          style: typo.bodyMd.copyWith(
                            color: AppColors.textPrimary,
                          ),
                          cursorColor: AppColors.signalCrimson,
                          onChanged: (value) => _onSearchChanged(state, value),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 11),
                            hintText: strings.searchRecordingsHint,
                            hintStyle: typo.bodyMd.copyWith(
                              color: AppColors.textMuted,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 19,
                              color: AppColors.textMuted,
                            ),
                            suffixIcon: searchQuery.isNotEmpty
                                ? IconButton(
                                    tooltip: strings.clearSearchTooltip,
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: AppColors.textSecondary,
                                    ),
                                    onPressed: () {
                                      _searchController.clear();
                                      _onSearchChanged(state, '');
                                    },
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),

                    // ── Filter Chips ───────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _FilterChip(
                                label: strings.filterAll,
                                selected: activeFilter == RecordingsFilter.all,
                                typo: typo,
                                onTap: () => _onFilterSelected(
                                  state,
                                  RecordingsFilter.all,
                                ),
                              ),
                              const SizedBox(width: 8),
                              _FilterChip(
                                label: strings.filterOem,
                                selected:
                                    activeFilter == RecordingsFilter.oemNative,
                                typo: typo,
                                onTap: () => _onFilterSelected(
                                  state,
                                  RecordingsFilter.oemNative,
                                ),
                              ),
                              const SizedBox(width: 8),
                              _FilterChip(
                                label: strings.filterOnDevice,
                                selected:
                                    activeFilter == RecordingsFilter.onDevice,
                                typo: typo,
                                onTap: () => _onFilterSelected(
                                  state,
                                  RecordingsFilter.onDevice,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // ── Recordings List ────────────────────────────────────
                    Expanded(
                      child: switch (state) {
                        RecordingsInitial() || RecordingsLoading() =>
                          const Center(
                            child: CircularProgressIndicator(
                              color: AppColors.signalCrimson,
                            ),
                          ),
                        RecordingsError(:final message) => Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                message,
                                style: typo.bodyMd,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        RecordingsLoaded() => () {
                            final items = state.filteredRecordings;
                            if (state.recordings.isEmpty) {
                              return _EmptyLibraryState(
                                message: strings.emptyRecordings,
                                typo: typo,
                              );
                            }
                            if (items.isEmpty) {
                              return _EmptyLibraryState(
                                message: state.searchQuery.trim().isNotEmpty
                                    ? strings.emptySearchRecordings
                                    : strings.emptyFilteredRecordings,
                                typo: typo,
                              );
                            }
                            return RefreshIndicator(
                              color: AppColors.signalCrimson,
                              backgroundColor: AppColors.surface,
                              onRefresh: () => context
                                  .read<RecordingsCubit>()
                                  .loadRecordings(),
                              child: ListView.builder(
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                padding:
                                    const EdgeInsets.fromLTRB(20, 4, 20, 24),
                                itemCount: items.length,
                                itemBuilder: (context, index) {
                                  final record = items[index];
                                  return _RecordingCard(
                                    record: record,
                                    isExpanded: _expandedId == record.id,
                                    audioController: _audioController,
                                    strings: strings,
                                    typo: typo,
                                    onTap: () => _toggleExpand(record.id),
                                    onTogglePlay: () =>
                                        _onTogglePlayback(record, strings),
                                    onSeek: (target, dur) =>
                                        _onSeek(record, target, dur, strings),
                                    onSkip: (delta, dur) =>
                                        _onSkip(record, delta, dur, strings),
                                    onRename: () =>
                                        _renameRecording(record, strings, typo),
                                    onDelete: () =>
                                        _deleteRecording(record, strings, typo),
                                    onShare: () =>
                                        _shareRecording(record, strings),
                                    onFixAudio: widget.onFixAudio == null
                                        ? null
                                        : () async {
                                            await _audioController.stop();
                                            if (!context.mounted) return;
                                            Navigator.of(context).pop();
                                            widget.onFixAudio?.call();
                                          },
                                  );
                                },
                              ),
                            );
                          }(),
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SyncOemButton extends StatelessWidget {
  const _SyncOemButton({
    required this.label,
    required this.isSyncing,
    required this.typo,
    required this.onPressed,
  });

  final String label;
  final bool isSyncing;
  final AppTypography typo;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceSecondary,
      shape: const StadiumBorder(side: BorderSide(color: AppColors.outline)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isSyncing)
                const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.studioEmerald,
                  ),
                )
              else
                const Icon(
                  Icons.sync_rounded,
                  size: 18,
                  color: AppColors.studioEmerald,
                ),
              const SizedBox(width: 6),
              Text(
                label,
                style: typo.labelMd.copyWith(color: AppColors.textPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.typo,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final AppTypography typo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.surfaceSecondary : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.outline : AppColors.outlineSubtle,
          ),
        ),
        child: Text(
          label,
          style: typo.labelMd.copyWith(
            color: selected ? AppColors.textPrimary : AppColors.textSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _EmptyLibraryState extends StatelessWidget {
  const _EmptyLibraryState({
    required this.message,
    required this.typo,
  });

  final String message;
  final AppTypography typo;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AppSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.graphic_eq_rounded,
                size: 32,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: typo.bodyMd,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordingCard extends StatelessWidget {
  const _RecordingCard({
    required this.record,
    required this.isExpanded,
    required this.audioController,
    required this.strings,
    required this.typo,
    required this.onTap,
    required this.onTogglePlay,
    required this.onSeek,
    required this.onSkip,
    required this.onRename,
    required this.onDelete,
    required this.onShare,
    this.onFixAudio,
  });

  final RecordingEntity record;
  final bool isExpanded;
  final AudioPlayerController audioController;
  final AppStrings strings;
  final AppTypography typo;
  final VoidCallback onTap;
  final VoidCallback onTogglePlay;
  final void Function(Duration target, Duration fallbackDuration) onSeek;
  final void Function(Duration delta, Duration fallbackDuration) onSkip;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final VoidCallback onShare;
  final VoidCallback? onFixAudio;

  @override
  Widget build(BuildContext context) {
    final hasName =
        record.callerName != null && record.callerName!.trim().isNotEmpty;
    final hasNumber =
        record.callerNumber != null && record.callerNumber!.trim().isNotEmpty;
    final title = hasName
        ? record.callerName!
        : (hasNumber ? record.callerNumber! : strings.unknownCaller);
    final isOem = record.source == RecordingSource.oemNative;

    final avatarBg = isOem
        ? AppColors.studioEmeraldContainer
        : AppColors.signalCrimsonContainer;
    final avatarFg =
        isOem ? AppColors.studioEmerald : AppColors.signalCrimson;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppSurfaceCard(
        onTap: onTap,
        borderRadius: isExpanded ? 20 : 16,
        borderColor: isExpanded
            ? AppColors.signalCrimson.withValues(alpha: 0.6)
            : AppColors.outline,
        boxShadow: isExpanded
            ? [
                BoxShadow(
                  color: AppColors.signalCrimson.withValues(alpha: 0.1),
                  blurRadius: 28,
                ),
              ]
            : null,
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: avatarBg,
                    border: Border.all(
                      color: avatarFg.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Icon(
                    isOem ? Icons.verified_rounded : Icons.mic_rounded,
                    size: 20,
                    color: avatarFg,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!hasName && hasNumber)
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            title,
                            style: typo.monoMd.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        )
                      else
                        Text(
                          title,
                          style: typo.titleMd,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      if (hasName && hasNumber) ...[
                        const SizedBox(height: 2),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            record.callerNumber!,
                            style: typo.monoSm,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      const SizedBox(height: 2),
                      Text(
                        strings.formatTimestamp(record.timestamp),
                        style: typo.bodySm,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (isOem)
                            AppPillBadge(
                              label: strings.badgeOemNative,
                              backgroundColor: AppColors.studioEmeraldContainer,
                              foregroundColor:
                                  AppColors.onStudioEmeraldContainer,
                              borderColor: AppColors.studioEmerald
                                  .withValues(alpha: 0.32),
                              textStyle: typo.labelSm,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                            )
                          else
                            AppPillBadge(
                              label: record.audioSourceUsed != null
                                  ? strings.plainAudioSourceLabel(
                                      record.audioSourceUsed!,
                                    )
                                  : strings.badgeOnDevice,
                              backgroundColor: AppColors.surfaceSecondary,
                              foregroundColor: AppColors.textSecondary,
                              borderColor: AppColors.outlineSubtle,
                              textStyle: typo.labelSm,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                            ),
                          AppPillBadge(
                            label: AppStrings.audioFormatLabel(
                              record.filePath,
                              record.source,
                            ),
                            backgroundColor: AppColors.canvas,
                            foregroundColor: AppColors.textMuted,
                            borderColor: AppColors.outlineSubtle,
                            textStyle: typo.monoSm,
                            forceLtr: true,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                          ),
                          if (record.wasSilenced)
                            AppPillBadge(
                              label: strings.badgeSilenced,
                              backgroundColor: AppColors.warmAmberContainer,
                              foregroundColor: AppColors.onWarmAmberContainer,
                              borderColor:
                                  AppColors.warmAmber.withValues(alpha: 0.32),
                              textStyle: typo.labelSm,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    formatDuration(record.duration),
                    style: typo.monoMd,
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: const Cubic(0.2, 0.0, 0.0, 1.0),
              alignment: Alignment.topCenter,
              child: isExpanded
                  ? _buildExpandedPlayer(context)
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpandedPlayer(BuildContext context) {
    final isPlaying = audioController.isPlaying;
    final pos = audioController.position;
    final dur = audioController.duration.inMilliseconds > 0
        ? audioController.duration
        : record.duration;

    final double fraction = dur.inMilliseconds > 0
        ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.outlineSubtle),
            ),
            child: Column(
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    children: [
                      Material(
                        color: AppColors.primaryBtn,
                        shape: CircleBorder(
                          side: BorderSide(
                            color:
                                AppColors.signalCrimson.withValues(alpha: 0.45),
                          ),
                        ),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: onTogglePlay,
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: AppColors.onPrimaryBtn,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: WaveformScrubber(
                          seedId: record.id,
                          progress: fraction,
                          onSeekFraction: (next) {
                            if (dur.inMilliseconds > 0) {
                              final newMs =
                                  (next * dur.inMilliseconds).round();
                              onSeek(Duration(milliseconds: newMs), dur);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${formatDuration(pos)} / ${formatDuration(dur)}',
                            style: typo.monoSm,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: strings.rewindTooltip,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(
                            Icons.replay_10_rounded,
                            size: 19,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () =>
                              onSkip(const Duration(seconds: -10), dur),
                        ),
                        IconButton(
                          tooltip: strings.forwardTooltip,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(
                            Icons.forward_10_rounded,
                            size: 19,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () =>
                              onSkip(const Duration(seconds: 10), dur),
                        ),
                        const SizedBox(width: 4),
                        Tooltip(
                          message: strings.speedTooltip,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: audioController.cyclePlaybackRate,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceSecondary,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: AppColors.outline),
                              ),
                              child: Text(
                                _formatRate(audioController.playbackRate),
                                style: typo.monoSm.copyWith(
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (record.wasSilenced) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warmAmberContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.warmAmber.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.volume_off_rounded,
                        size: 16,
                        color: AppColors.warmAmber,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          strings.silencedFixTitle,
                          style: typo.labelLg.copyWith(
                            color: AppColors.onWarmAmberContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    strings.silencedFixBody,
                    style: typo.bodySm.copyWith(
                      color: AppColors.onWarmAmberContainer,
                    ),
                  ),
                  if (onFixAudio != null) ...[
                    const SizedBox(height: 10),
                    AppTactileButton(
                      label: strings.silencedFixBtn,
                      variant: AppButtonVariant.amberOutline,
                      minHeight: 36,
                      onPressed: onFixAudio,
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(color: AppColors.outlineSubtle, height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 4,
                  runSpacing: 6,
                  children: [
                    AppTactileButton(
                      label: strings.deleteAction,
                      icon: Icons.delete_outline_rounded,
                      variant: AppButtonVariant.tertiary,
                      minHeight: 40,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      onPressed: onDelete,
                    ),
                    AppTactileButton(
                      label: strings.renameAction,
                      icon: Icons.edit_outlined,
                      variant: AppButtonVariant.tertiary,
                      minHeight: 40,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      onPressed: onRename,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppTactileButton(
                label: strings.shareAction,
                icon: Icons.share_rounded,
                variant: AppButtonVariant.secondary,
                minHeight: 40,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                onPressed: onShare,
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatRate(double rate) {
    if (rate == rate.roundToDouble()) {
      return '${rate.toInt()}×';
    }
    return '$rate×';
  }
}

class _RenameRecordingDialog extends StatefulWidget {
  const _RenameRecordingDialog({
    required this.initialValue,
    required this.strings,
    required this.typo,
  });

  final String initialValue;
  final AppStrings strings;
  final AppTypography typo;

  @override
  State<_RenameRecordingDialog> createState() => _RenameRecordingDialogState();
}

class _RenameRecordingDialogState extends State<_RenameRecordingDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.strings.renameDialogTitle, style: widget.typo.headlineMd),
      content: TextField(
        controller: _controller,
        autofocus: true,
        style: widget.typo.bodyMd.copyWith(color: AppColors.textPrimary),
        cursorColor: AppColors.signalCrimson,
        textInputAction: TextInputAction.done,
        onSubmitted: (value) => Navigator.pop(context, value),
        decoration: InputDecoration(
          hintText: widget.strings.renameFieldHint,
          hintStyle: widget.typo.bodyMd.copyWith(color: AppColors.textMuted),
          filled: true,
          fillColor: AppColors.canvas,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.outline),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.outline),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.signalCrimson),
          ),
        ),
      ),
      actions: [
        AppTactileButton(
          label: widget.strings.cancel,
          variant: AppButtonVariant.tertiary,
          minHeight: 40,
          onPressed: () => Navigator.pop(context),
        ),
        AppTactileButton(
          label: widget.strings.saveAction,
          variant: AppButtonVariant.primary,
          minHeight: 40,
          onPressed: () => Navigator.pop(context, _controller.text),
        ),
      ],
    );
  }
}
