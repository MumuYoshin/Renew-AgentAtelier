import 'package:flutter/material.dart';

import '../../../core/theme/atelier_semantic_colors.dart';
import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../../src/local_scene_store.dart';

/// M3E x GNOME HIG scene and lighting time-of-day selector panel.
class SceneSelectorPanel extends StatelessWidget {
  const SceneSelectorPanel({
    super.key,
    required this.controller,
    required this.onOpenImport,
  });

  final AppController controller;
  final VoidCallback onOpenImport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final lang = controller.interfaceLanguage;

    return AnimatedBuilder(
      animation: Listenable.merge([controller, LocalSceneStore.instance]),
      builder: (context, _) {
        final scenes = LocalSceneStore.instance.availableSceneIds;
        final currentStageId = controller.selectedStageId;

        return ListView(
          key: const Key('scene_selector_panel'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          children: [
            Material(
              color: semantics.tonalCard,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                key: const Key('scene_auto_time_switch'),
                title: Text(
                  lang.text('自動跟隨真實時段', 'Follow local time of day', '現在時刻に自動連動'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  lang.text(
                    '依系統時間自動調整舞台色溫與氛圍',
                    'Automatically tint stage lighting by time of day',
                    '時刻に応じてステージの照明と雰囲気を調整',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                value: controller.automaticSceneTime,
                onChanged: controller.setAutomaticSceneTime,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              lang.text('舞台時段氛圍', 'Stage Atmosphere', '時間帯の雰囲気'),
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<SceneTime>(
              key: const Key('scene_time_selector'),
              segments: [
                ButtonSegment(
                  value: SceneTime.morning,
                  icon: const Icon(Icons.wb_twilight_rounded, size: 16),
                  label: Text(lang.text('晨', 'AM', '朝')),
                ),
                ButtonSegment(
                  value: SceneTime.afternoon,
                  icon: const Icon(Icons.wb_sunny_outlined, size: 16),
                  label: Text(lang.text('午', 'Day', '昼')),
                ),
                ButtonSegment(
                  value: SceneTime.evening,
                  icon: const Icon(Icons.nights_stay_outlined, size: 16),
                  label: Text(lang.text('暮', 'Eve', '夕')),
                ),
                ButtonSegment(
                  value: SceneTime.night,
                  icon: const Icon(Icons.dark_mode_outlined, size: 16),
                  label: Text(lang.text('夜', 'Night', '夜')),
                ),
              ],
              selected: {controller.sceneTime},
              onSelectionChanged: (values) {
                controller.setAutomaticSceneTime(false);
                controller.setSceneTime(values.first);
              },
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    lang.text('已導入場景', 'Imported Scenes', '導入済みシーン'),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const Key('scene_import_shortcut_btn'),
                  onPressed: onOpenImport,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(lang.text('導入場景', 'Import', '導入')),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (scenes.isEmpty)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: semantics.tonalCard,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  lang.text(
                    '尚未導入自訂場景 ZIP，目前使用自適應純色微漸層背景。',
                    'No scene ZIP imported. Using adaptive tonal gradient backdrop.',
                    'シーン ZIP は未導入です。現在は適応型グラデーション背景を使用しています。',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              )
            else
              for (final sceneId in scenes) ...[
                Material(
                  color: currentStageId == sceneId
                      ? theme.colorScheme.primaryContainer.withValues(
                          alpha: 0.6,
                        )
                      : semantics.tonalCard,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.landscape_outlined),
                    title: Text(sceneId),
                    trailing: currentStageId == sceneId
                        ? Icon(
                            Icons.check_circle_rounded,
                            color: theme.colorScheme.primary,
                          )
                        : null,
                    onTap: () => controller.selectLocation(
                      areaId: 'imported_scene',
                      stageId: sceneId,
                      stageName: sceneId,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
          ],
        );
      },
    );
  }
}
