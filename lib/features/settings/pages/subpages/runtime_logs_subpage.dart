import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/platform_layout.dart';
import '../../../../core/theme/atelier_semantic_colors.dart';
import '../../../../src/app_localization.dart';
import '../../../../src/runtime_log.dart';
import '../../widgets/atelier_settings_subpage.dart';

/// M3E × GNOME HIG sub-page for inspecting, filtering, copying, and clearing
/// live runtime logs.
class RuntimeLogsSubpage extends StatefulWidget {
  const RuntimeLogsSubpage({
    super.key,
    required this.language,
    this.leftHanded = false,
    this.onBack,
    this.shellModeOverride,
  });

  final AppLanguage language;
  final bool leftHanded;
  final VoidCallback? onBack;
  final AtelierShellMode? shellModeOverride;

  @override
  State<RuntimeLogsSubpage> createState() => _RuntimeLogsSubpageState();
}

class _RuntimeLogsSubpageState extends State<RuntimeLogsSubpage> {
  RuntimeLogModule? _module;
  RuntimeLogLevel? _level;
  bool _filtersExpanded = false;
  final _scrollController = ScrollController(keepScrollOffset: false);
  final _filterScrollController = ScrollController();

  AppLanguage get _lang => widget.language;
  String _t(String zh, String en, String ja) => _lang.text(zh, en, ja);

  @override
  void dispose() {
    _scrollController.dispose();
    _filterScrollController.dispose();
    super.dispose();
  }

  void _changeFilters({RuntimeLogModule? module, RuntimeLogLevel? level}) {
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    setState(() {
      _module = module;
      _level = level;
    });
  }

  String _moduleLabel(RuntimeLogModule module) => switch (module) {
    RuntimeLogModule.llm => 'LLM',
    RuntimeLogModule.tts => 'TTS',
    RuntimeLogModule.expression => _t('表情規劃', 'Expression', '表情計画'),
    RuntimeLogModule.action => _t('動作規劃', 'Action', '動作計画'),
    RuntimeLogModule.speech => _t('語音規劃', 'Speech planning', '音声計画'),
    RuntimeLogModule.memory => _t('記憶', 'Memory', '記憶'),
    RuntimeLogModule.translation => _t('翻譯', 'Translation', '翻訳'),
    RuntimeLogModule.character => _t('角色', 'Character', 'キャラクター'),
    RuntimeLogModule.storage => _t('資料', 'Data', 'データ'),
    RuntimeLogModule.singing => _t('歌唱規劃', 'Singing', '歌唱計画'),
    RuntimeLogModule.soundscape => _t('場景音訊', 'Soundscape', '環境音'),
    RuntimeLogModule.alarm => _t('鬧鐘', 'Alarm', 'アラーム'),
    RuntimeLogModule.relay => _t('PC 聯動', 'PC Agent', 'PC 連携'),
    RuntimeLogModule.system => _t('系統 / 其他', 'System / Other', 'システム / その他'),
  };

  Color _moduleColor(BuildContext context, RuntimeLogModule module) {
    final hue = switch (module) {
      RuntimeLogModule.llm => 210.0,
      RuntimeLogModule.tts => 150.0,
      RuntimeLogModule.expression => 290.0,
      RuntimeLogModule.action => 30.0,
      RuntimeLogModule.speech => 330.0,
      RuntimeLogModule.memory => 180.0,
      RuntimeLogModule.translation => 250.0,
      RuntimeLogModule.character => 70.0,
      RuntimeLogModule.storage => 10.0,
      RuntimeLogModule.singing => 310.0,
      RuntimeLogModule.soundscape => 165.0,
      RuntimeLogModule.alarm => 45.0,
      RuntimeLogModule.relay => 225.0,
      RuntimeLogModule.system => 0.0,
    };
    return HSLColor.fromAHSL(
      1,
      hue,
      module == RuntimeLogModule.system ? 0 : 0.65,
      Theme.of(context).brightness == Brightness.dark ? 0.72 : 0.36,
    ).toColor();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: RuntimeLog.instance,
      builder: (context, _) {
        final theme = Theme.of(context);
        final semantics = AtelierSemanticColors.of(context);
        final allEntries = RuntimeLog.instance.entries;
        final entries = allEntries.reversed
            .where(
              (entry) =>
                  (_module == null || entry.module == _module) &&
                  (_level == null || entry.level == _level),
            )
            .toList(growable: false);

        final moduleCounts = <RuntimeLogModule, int>{};
        var matchingLevelCount = 0;
        for (final entry in allEntries) {
          if (_level != null && entry.level != _level) continue;
          matchingLevelCount++;
          moduleCounts.update(
            entry.module,
            (count) => count + 1,
            ifAbsent: () => 1,
          );
        }
        final entryIndexes = {
          for (var i = 0; i < entries.length; i++) entries[i].identity: i,
        };

        return AtelierSettingsSubpage(
          pageKey: const Key('runtime_logs_subpage'),
          title: _t('運行日誌', 'Runtime Logs', '実行ログ'),
          subtitle: '${entries.length} / ${allEntries.length}',
          scrollable: false,
          maxWidth: 880,
          leftHanded: widget.leftHanded,
          onBack: widget.onBack,
          shellModeOverride: widget.shellModeOverride,
          headerActions: [
            IconButton(
              key: const Key('runtime_logs_copy_btn'),
              onPressed: entries.isEmpty
                  ? null
                  : () {
                      Clipboard.setData(
                        ClipboardData(
                          text: entries.map((e) => e.formatted).join('\n\n'),
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            _t('已複製篩選日誌', 'Copied filtered logs', 'ログをコピーしました'),
                          ),
                        ),
                      );
                    },
              tooltip: _t('複製篩選結果', 'Copy filtered logs', '絞り込み結果をコピー'),
              icon: const Icon(Icons.copy_outlined, size: 20),
            ),
            IconButton(
              key: const Key('runtime_logs_clear_btn'),
              onPressed: allEntries.isEmpty
                  ? null
                  : () => RuntimeLog.instance.clear(),
              tooltip: _t('清空全部日誌', 'Clear all logs', '全ログを消去'),
              icon: const Icon(Icons.delete_outline_rounded, size: 20),
            ),
          ],
          body: LayoutBuilder(
            builder: (context, constraints) => Column(
              children: [
                Material(
                  color: semantics.tonalCard,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        key: const ValueKey('runtime-log-filter-toggle'),
                        onTap: () => setState(
                          () => _filtersExpanded = !_filtersExpanded,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.filter_alt_outlined, size: 19),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${_module == null ? _t('全部分類', 'All categories', '全カテゴリ') : _moduleLabel(_module!)} · ${_level?.label ?? _t('全部級別', 'All levels', '全レベル')}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${entries.length} / ${allEntries.length}',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                _filtersExpanded
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                              ),
                            ],
                          ),
                        ),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 180),
                        alignment: Alignment.topCenter,
                        child: _filtersExpanded
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Divider(
                                    height: 1,
                                    color: semantics.subtleDivider,
                                  ),
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxHeight: constraints.maxHeight * 0.36,
                                    ),
                                    child: Scrollbar(
                                      controller: _filterScrollController,
                                      thumbVisibility: true,
                                      child: SingleChildScrollView(
                                        controller: _filterScrollController,
                                        key: const ValueKey(
                                          'runtime-log-categories',
                                        ),
                                        padding: const EdgeInsets.fromLTRB(
                                          14,
                                          8,
                                          14,
                                          6,
                                        ),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            children: [
                                              ChoiceChip(
                                                label: Text(
                                                  '${_t('全部', 'All', 'すべて')} ($matchingLevelCount)',
                                                ),
                                                selected: _module == null,
                                                onSelected: (_) =>
                                                    _changeFilters(
                                                      level: _level,
                                                    ),
                                              ),
                                              for (final module
                                                  in RuntimeLogModule.values)
                                                ChoiceChip(
                                                  key: ValueKey(
                                                    'runtime-log-filter-${module.name}',
                                                  ),
                                                  avatar: Icon(
                                                    Icons.circle,
                                                    size: 9,
                                                    color: _moduleColor(
                                                      context,
                                                      module,
                                                    ),
                                                  ),
                                                  label: Text(
                                                    '${_moduleLabel(module)} (${moduleCounts[module] ?? 0})',
                                                  ),
                                                  selected: _module == module,
                                                  onSelected: (_) =>
                                                      _changeFilters(
                                                        module: module,
                                                        level: _level,
                                                      ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      4,
                                      14,
                                      10,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child:
                                              DropdownButton<RuntimeLogLevel>(
                                                isExpanded: true,
                                                value: _level,
                                                hint: Text(
                                                  _t('全部級別', 'All levels', '全レベル'),
                                                ),
                                                items: [
                                                  DropdownMenuItem(
                                                    value: null,
                                                    child: Text(
                                                      _t(
                                                        '全部級別',
                                                        'All levels',
                                                        '全レベル',
                                                      ),
                                                    ),
                                                  ),
                                                  for (final level
                                                      in RuntimeLogLevel.values)
                                                    DropdownMenuItem(
                                                      value: level,
                                                      child: Text(level.label),
                                                    ),
                                                ],
                                                onChanged: (value) =>
                                                    _changeFilters(
                                                      module: _module,
                                                      level: value,
                                                    ),
                                              ),
                                        ),
                                        if (_module != null ||
                                            _level != null) ...[
                                          const SizedBox(width: 8),
                                          IconButton(
                                            key: const ValueKey(
                                              'runtime-log-reset-filters',
                                            ),
                                            tooltip: _t(
                                              '重設篩選',
                                              'Reset filters',
                                              'リセット',
                                            ),
                                            onPressed: () => _changeFilters(),
                                            icon: const Icon(
                                              Icons.filter_alt_off_outlined,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                      Divider(height: 1, color: semantics.subtleDivider),
                    ],
                  ),
                ),
                Expanded(
                  child: entries.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.receipt_long_outlined,
                                  size: 42,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  allEntries.isEmpty
                                      ? _t('尚無運行日誌', 'No logs yet', '実行ログなし')
                                      : _t(
                                          '沒有符合篩選條件的日誌',
                                          'No matching logs',
                                          '該当ログなし',
                                        ),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                if (allEntries.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  TextButton(
                                    onPressed: () => _changeFilters(),
                                    child: Text(
                                      _t('顯示全部日誌', 'Show all logs', 'すべて表示'),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          key: ValueKey('${_module?.name}:${_level?.name}'),
                          controller: _scrollController,
                          padding: const EdgeInsets.all(14),
                          itemCount: entries.length,
                          findChildIndexCallback: (key) {
                            if (key is! ValueKey<String>) return null;
                            return entryIndexes[key.value];
                          },
                          itemBuilder: (context, index) {
                            final entry = entries[index];
                            final text = entry.displayMessage;
                            final long =
                                text.length > 500 ||
                                '\n'.allMatches(text).length > 8;
                            final modColor = _moduleColor(
                              context,
                              entry.module,
                            );
                            final severityColor = switch (entry.level) {
                              RuntimeLogLevel.info => modColor,
                              RuntimeLogLevel.warning =>
                                theme.brightness == Brightness.dark
                                    ? Colors.amber.shade200
                                    : Colors.brown.shade700,
                              RuntimeLogLevel.error => theme.colorScheme.error,
                            };

                            return Padding(
                              key: ValueKey(entry.identity),
                              padding: EdgeInsets.only(
                                bottom: index == entries.length - 1 ? 0 : 10,
                              ),
                              child: Material(
                                key: ValueKey(
                                  'runtime-log-card-${entry.identity}',
                                ),
                                color: semantics.tonalCard,
                                borderRadius: BorderRadius.circular(16),
                                child: Padding(
                                  padding: const EdgeInsets.all(13),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            '${_moduleLabel(entry.module)} · ${entry.source}',
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  color: modColor,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          Text(
                                            entry.level.label,
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  color: severityColor,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          if (entry.repeatCount > 1)
                                            Text(
                                              _t(
                                                '重複 ${entry.repeatCount} 次',
                                                '×${entry.repeatCount}',
                                                '${entry.repeatCount}回',
                                              ),
                                              style: theme.textTheme.labelSmall,
                                            ),
                                          Text(
                                            entry.timestamp
                                                .toLocal()
                                                .toIso8601String()
                                                .replaceFirst('T', ' '),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      if (long)
                                        ExpansionTile(
                                          tilePadding: EdgeInsets.zero,
                                          shape: const Border(),
                                          collapsedShape: const Border(),
                                          title: Text(
                                            text.split('\n').take(3).join(' '),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall,
                                          ),
                                          children: [
                                            Align(
                                              alignment: Alignment.centerLeft,
                                              child: SelectableText(
                                                text,
                                                style: const TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 12,
                                                  height: 1.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                        )
                                      else
                                        SelectableText(
                                          text,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 12,
                                            height: 1.5,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
