import 'package:flutter/material.dart';

import 'app_localization.dart';
import 'app_identity.dart';

/// The destinations offered on the first settings page.
enum SettingsSection {
  appearance,
  audio,
  profile,
  ai,
  roleplay,
  data,
  about,
  pcAgent;

  static SettingsSection? fromName(String? name) {
    for (final section in values) {
      if (section.name == name) return section;
    }
    return null;
  }
}

extension SettingsSectionDetails on SettingsSection {
  String title(AppLanguage language) => switch (this) {
    SettingsSection.appearance => language.text(
      '介面與場景',
      'Appearance & scene',
      '表示とシーン',
    ),
    SettingsSection.audio => language.text(
      '聲音與語音',
      'Sound & speech',
      'サウンドと音声',
    ),
    SettingsSection.profile => language.text('使用者設定', 'Your profile', 'ユーザー設定'),
    SettingsSection.ai => language.text('AI 介面與金鑰', 'AI connections', 'AI接続'),
    SettingsSection.roleplay => language.text(
      '角色與世界觀',
      'Character & world',
      'キャラクターと世界',
    ),
    SettingsSection.data => language.text('資料與記憶管理', 'Local data', 'データ管理'),
    SettingsSection.about => language.text('關於', 'About', 'このアプリについて'),
    SettingsSection.pcAgent => language.text(
      'PC Agent 聯動',
      'PC Agent link',
      'PC Agent 連携',
    ),
  };

  String description(AppLanguage language) => switch (this) {
    SettingsSection.appearance => language.text(
      '主題、語言、玻璃效果、視線與幀率',
      'Theme, languages, glass, gaze and frame rate',
      'テーマ、言語、ガラス、視線、フレームレート',
    ),
    SettingsSection.audio => language.text(
      '點擊語音、背景音樂、環境音與 TTS',
      'Tap voice, music, ambience and TTS',
      'タップ音声、BGM、環境音、TTS',
    ),
    SettingsSection.profile => language.text(
      '稱呼、自畫像、關係與互動偏好',
      'Name, self-description and interaction preferences',
      '呼び方、プロフィール、関係、会話の好み',
    ),
    SettingsSection.ai => language.text(
      '模型服務、金鑰槽位、推理、上下文與 Agent',
      'Providers, key slots, reasoning, context and agent tools',
      'モデル、推論、コンテキスト、エージェント',
    ),
    SettingsSection.roleplay => language.text(
      '人物設定、人格傾向、世界書與 NPC',
      'Persona, personality, world book and NPCs',
      '人物設定、性格傾向、ワールドブック、NPC',
    ),
    SettingsSection.data => language.text(
      '長期記憶、本地匯入匯出與聊天紀錄',
      'Memory, local import, export and chat history',
      '長期記憶、データの読み込み・書き出し、会話履歴',
    ),
    SettingsSection.about => '$appDisplayName · 2.0.0',
    SettingsSection.pcAgent => language.text(
      '掃碼綁定、前台問答、任務與通知',
      'Pairing, questions, tasks and notifications',
      'ペアリング、質問、タスク、通知',
    ),
  };

  IconData get icon => switch (this) {
    SettingsSection.appearance => Icons.palette_outlined,
    SettingsSection.audio => Icons.headphones_outlined,
    SettingsSection.profile => Icons.badge_outlined,
    SettingsSection.ai => Icons.hub_outlined,
    SettingsSection.roleplay => Icons.auto_stories_outlined,
    SettingsSection.data => Icons.inventory_2_outlined,
    SettingsSection.about => Icons.info_outline,
    SettingsSection.pcAgent => Icons.computer,
  };
}
