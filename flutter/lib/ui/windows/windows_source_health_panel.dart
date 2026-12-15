// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/source_health_service.dart';
import '../../core/storage_service.dart';
import 'windows_fluent_tokens.dart';

/// Zero-blur Fluent 2 source reachability & speed audit panel.
///
/// Allows concurrent probing of all active sites, one-click hiding of
/// unreachable sources, and one-click restoration.
class WindowsSourceHealthPanel extends StatefulWidget {
  final List<CmsSite> Function() sitesProvider;
  final StorageService storage;
  final bool isPrivate;
  final VoidCallback onSitesMutated;
  final SourceHealthController? controller;

  const WindowsSourceHealthPanel({
    super.key,
    required this.sitesProvider,
    required this.storage,
    required this.isPrivate,
    required this.onSitesMutated,
    this.controller,
  });

  @override
  State<WindowsSourceHealthPanel> createState() =>
      _WindowsSourceHealthPanelState();
}

class _WindowsSourceHealthPanelState extends State<WindowsSourceHealthPanel> {
  late final SourceHealthController _controller =
      widget.controller ?? SourceHealthController();
  bool get _ownsController => widget.controller == null;
  String _filter = 'all';

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  Future<void> _startProbe() async {
    final sites = widget.sitesProvider();
    await _controller.probeAll(sites);
  }

  Future<void> _hideAllUnreachable() async {
    final count = await _controller.hideUnreachableSites(widget.storage);
    if (count > 0) {
      widget.onSitesMutated();
    }
  }

  Future<void> _restoreHidden() async {
    await _controller.restoreAllHiddenSites(
      widget.storage,
      privateMode: widget.isPrivate,
    );
    widget.onSitesMutated();
  }

  @override
  Widget build(BuildContext context) {
    final t = WinFluentTokens.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final entries = _controller.sortedEntries;
        final filtered = switch (_filter) {
          'healthy' => entries.where((e) => e.isReachable).toList(),
          'unreachable' => entries.where((e) => e.isUnreachable).toList(),
          _ => entries,
        };
        final hiddenCount = _controller.hiddenSiteCount(
          widget.storage,
          privateMode: widget.isPrivate,
        );

        return Column(
          key: const ValueKey('win-source-health-panel'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                WinFluentButton(
                  _controller.isRunning ? '停止测速' : '开始一键体检',
                  key: const ValueKey('win-source-health-start-btn'),
                  icon: _controller.isRunning
                      ? CupertinoIcons.stop_fill
                      : CupertinoIcons.play_arrow_solid,
                  primary: !_controller.isRunning,
                  danger: _controller.isRunning,
                  onPressed: _controller.isRunning
                      ? _controller.cancel
                      : () => unawaited(_startProbe()),
                ),
                if (_controller.unreachableCount > 0)
                  WinFluentButton(
                    '隐藏全部失联 (${_controller.unreachableCount})',
                    key: const ValueKey('win-source-health-hide-btn'),
                    icon: CupertinoIcons.eye_slash,
                    danger: true,
                    onPressed: () => unawaited(_hideAllUnreachable()),
                  ),
                if (hiddenCount > 0)
                  WinFluentButton(
                    '恢复已隐藏 ($hiddenCount)',
                    key: const ValueKey('win-source-health-restore-btn'),
                    icon: CupertinoIcons.arrow_counterclockwise,
                    onPressed: () => unawaited(_restoreHidden()),
                  ),
              ],
            ),
            if (_controller.totalCount > 0) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: _controller.progress,
                        minHeight: 5,
                        color: t.accent,
                        backgroundColor: t.controlFill,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${_controller.completedCount}/${_controller.totalCount} · 正常 ${_controller.healthyCount} · 失联 ${_controller.unreachableCount}',
                    style: TextStyle(color: t.inkSecondary, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  for (final item in [
                    ('all', '全部 (${entries.length})'),
                    ('healthy', '可用 (${_controller.healthyCount})'),
                    ('unreachable', '失联 (${_controller.unreachableCount})'),
                  ])
                    WinFluentButton(
                      item.$2,
                      compact: true,
                      selected: _filter == item.$1,
                      onPressed: () => setState(() => _filter = item.$1),
                    ),
                ],
              ),
            ],
            if (_controller.lastActionMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                _controller.lastActionMessage!,
                style: TextStyle(
                  color: t.accent,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              WinFluentSurface(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      CupertinoIcons.waveform_path_ecg,
                      size: 28,
                      color: t.inkTertiary,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      entries.isEmpty
                          ? '点击上方「开始一键体检」并发测试当前全部片源连通性与延迟。'
                          : '当前筛选条件下没有片源。',
                      style: TextStyle(color: t.inkSecondary, fontSize: 13),
                    ),
                  ],
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, idx) {
                  final entry = filtered[idx];
                  final statusColor = switch (entry.status) {
                    SourceProbeStatus.reachable => t.success,
                    SourceProbeStatus.slow => t.warning,
                    SourceProbeStatus.unreachable => t.danger,
                    _ => t.inkTertiary,
                  };
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: t.cardSurface,
                      borderRadius:
                          BorderRadius.circular(WinFluentTokens.radiusCard),
                      border: Border.all(color: t.strokeSubtle),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.site.name.isNotEmpty
                                    ? entry.site.name
                                    : entry.site.key,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: t.inkPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                entry.targetHost,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: t.inkTertiary,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        WinFluentBadge(
                          entry.conciseStatusLabel,
                          color: statusColor,
                          backgroundColor: statusColor.withValues(alpha: 0.14),
                        ),
                        if (entry.isUnreachable) ...[
                          const SizedBox(width: 8),
                          WinFluentButton(
                            '隐藏',
                            compact: true,
                            onPressed: () async {
                              await _controller.hideSite(
                                widget.storage,
                                entry.site,
                              );
                              widget.onSitesMutated();
                            },
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}
