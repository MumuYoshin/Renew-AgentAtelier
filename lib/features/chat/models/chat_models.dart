import 'dart:convert';
import 'dart:typed_data';

import '../../../src/app_localization.dart';

enum SceneTime { morning, afternoon, evening, night }

enum CharacterMood { neutral, happy, concerned, excited }

enum ReasoningEffort { minimal, low, medium, high }

enum LlmProvider { openAiCompatible, gemini }

extension LlmProviderLabel on LlmProvider {
  String get label => switch (this) {
    LlmProvider.openAiCompatible => 'OpenAI 兼容接口',
    LlmProvider.gemini => 'Google Gemini',
  };
}

enum TtsProvider { fishAudio, generic }

enum TtsVoiceMode { normal, asmr }

enum NpcInteractionFrequency { restrained, normal, frequent, lively }

extension NpcInteractionFrequencyLabel on NpcInteractionFrequency {
  String label(AppLanguage language) => switch (this) {
    NpcInteractionFrequency.restrained => language.text(
      '克制',
      'Restrained',
      '控えめ',
    ),
    NpcInteractionFrequency.normal => language.text('正常', 'Normal', '標準'),
    NpcInteractionFrequency.frequent => language.text('频繁', 'Frequent', '多め'),
    NpcInteractionFrequency.lively => language.text('热闹', 'Lively', 'にぎやか'),
  };

  String get promptInstruction => switch (this) {
    NpcInteractionFrequency.restrained =>
      'NPC 互动频率为克制。只有用户主动提到候选角色，或当前场景有很强的叙事理由时，才让 1 名 NPC 搭话。',
    NpcInteractionFrequency.normal =>
      'NPC 互动频率为正常。候选角色可在话题与场景自然相关时偶尔加入，但不要抢走主角的主要回应。',
    NpcInteractionFrequency.frequent =>
      'NPC 互动频率为频繁。当前地图存在候选角色时，优先让 1 名合适的 NPC 每 2 至 3 轮自然搭话、追问、吐槽或回应现场变化；允许符合人物关系的好奇与闲谈，但不要篡改人物设定。',
    NpcInteractionFrequency.lively =>
      'NPC 互动频率为热闹。当前地图存在候选角色时，多数回复应让 1 名、必要时 2 名最相关的 NPC 主动搭话、插话、追问、议论或对用户与主角的互动作出鲜明反应；保持主角是核心，不要让所有候选人机械轮流出现，也不要篡改人物设定。',
  };
}

extension TtsVoiceModeLabel on TtsVoiceMode {
  String get label => switch (this) {
    TtsVoiceMode.normal => '普通模式',
    TtsVoiceMode.asmr => 'ASMR 模式',
  };

  String get description => switch (this) {
    TtsVoiceMode.normal => '使用普通 Voice model ID',
    TtsVoiceMode.asmr => '使用 ASMR 模式 Voice model ID',
  };
}

enum TtsEmotionIntensity { off, restrained, natural, vivid, dramatic }

enum TtsCueDensity { off, sparse, normal, frequent, everySentence }

extension TtsCueDensityLabel on TtsCueDensity {
  String get label => switch (this) {
    TtsCueDensity.off => '关闭',
    TtsCueDensity.sparse => '少量',
    TtsCueDensity.normal => '适中',
    TtsCueDensity.frequent => '较多',
    TtsCueDensity.everySentence => '每句',
  };

  String get promptInstruction => switch (this) {
    TtsCueDensity.off => '不要添加句内语气或停顿标签，只保留每条台词开头的主情绪标签。',
    TtsCueDensity.sparse => '句内标签尽量少用，每条台词最多选择一个真正必要的重音或停顿。',
    TtsCueDensity.normal => '适量加入句内重音或停顿，每句通常不超过一个。',
    TtsCueDensity.frequent => '可以较频繁地加入句内重音和停顿，每句最多两个。',
    TtsCueDensity.everySentence => '每句话都可以按语义安排重音或停顿，每句最多两个，避免无意义堆叠。',
  };
}

extension TtsEmotionIntensityLabel on TtsEmotionIntensity {
  String get label => switch (this) {
    TtsEmotionIntensity.off => '关闭',
    TtsEmotionIntensity.restrained => '克制',
    TtsEmotionIntensity.natural => '自然',
    TtsEmotionIntensity.vivid => '鲜明',
    TtsEmotionIntensity.dramatic => '戏剧化',
  };

  String get voiceInstruction => switch (this) {
    TtsEmotionIntensity.off => '',
    TtsEmotionIntensity.restrained => '情绪表达轻微克制，语调变化自然且幅度较小。',
    TtsEmotionIntensity.natural => '情绪表达自然清晰，语调有适度起伏，不要夸张。',
    TtsEmotionIntensity.vivid => '情绪表达鲜明，增强语调起伏、重音和节奏变化。',
    TtsEmotionIntensity.dramatic => '情绪表达强烈且富有戏剧性，明显加强语调、重音和节奏层次。',
  };

  double get fishTemperature => switch (this) {
    TtsEmotionIntensity.off => 0.55,
    TtsEmotionIntensity.restrained => 0.62,
    TtsEmotionIntensity.natural => 0.70,
    TtsEmotionIntensity.vivid => 0.80,
    TtsEmotionIntensity.dramatic => 0.90,
  };
}

extension TtsProviderLabel on TtsProvider {
  String get label => switch (this) {
    TtsProvider.fishAudio => 'Fish Audio',
    TtsProvider.generic => '通用 OpenAI TTS',
  };

  bool get requiresApiKey => true;
}

enum UserRelationshipRole {
  familiarPartner,
  adventureCompanion,
  alchemyAssistant,
}

enum UserInteractionStyle { balanced, lively, gentle, practical }

extension UserRelationshipRoleLabel on UserRelationshipRole {
  String get label => switch (this) {
    UserRelationshipRole.familiarPartner => '熟悉伙伴',
    UserRelationshipRole.adventureCompanion => '冒险搭档',
    UserRelationshipRole.alchemyAssistant => '炼金助手',
  };
}

extension UserInteractionStyleLabel on UserInteractionStyle {
  String get label => switch (this) {
    UserInteractionStyle.balanced => '自然均衡',
    UserInteractionStyle.lively => '活泼冒险',
    UserInteractionStyle.gentle => '温柔陪伴',
    UserInteractionStyle.practical => '直接实用',
  };
}

extension ReasoningEffortLabel on ReasoningEffort {
  String get label => switch (this) {
    ReasoningEffort.minimal => '最低',
    ReasoningEffort.low => '低',
    ReasoningEffort.medium => '中',
    ReasoningEffort.high => '高',
  };
}

extension CharacterMoodLabel on CharacterMood {
  String get label => switch (this) {
    CharacterMood.neutral => '平静',
    CharacterMood.happy => '开心',
    CharacterMood.concerned => '关心',
    CharacterMood.excited => '兴奋',
  };
}

extension SceneTimeLabel on SceneTime {
  String get label => switch (this) {
    SceneTime.morning => '早晨',
    SceneTime.afternoon => '午后',
    SceneTime.evening => '傍晚',
    SceneTime.night => '夜晚',
  };
}

class ChatAttachment {
  const ChatAttachment({
    required this.name,
    required this.mimeType,
    required this.size,
    this.bytes,
    this.thumbnailBytes,
    this.thumbnailKey,
    this.generatedImageTaskId,
  });

  factory ChatAttachment.fromJson(Map<String, dynamic> json) => ChatAttachment(
    name: json['name'] as String? ?? '附件',
    mimeType: json['mimeType'] as String? ?? 'application/octet-stream',
    size: json['size'] as int? ?? 0,
    thumbnailBytes: _decodeThumbnail(json['thumbnailBase64']),
    thumbnailKey: json['thumbnailKey'] as String?,
    generatedImageTaskId: json['generatedImageTaskId'] as String?,
  );

  final String name;
  final String mimeType;
  final int size;
  final Uint8List? bytes;
  final Uint8List? thumbnailBytes;
  final String? thumbnailKey;
  final String? generatedImageTaskId;

  bool get isImage => mimeType.startsWith('image/');
  Uint8List? get previewBytes => thumbnailBytes ?? bytes;

  static Uint8List? _decodeThumbnail(Object? value) {
    if (value is! String || value.length > 3 * 1024 * 1024) return null;
    try {
      final decoded = base64Decode(value);
      return decoded.length <= 2 * 1024 * 1024 ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  Map<String, dynamic> toJson({bool includeThumbnailBytes = false}) => {
    'name': name,
    'mimeType': mimeType,
    'size': size,
    if (thumbnailKey != null) 'thumbnailKey': thumbnailKey,
    if (generatedImageTaskId != null)
      'generatedImageTaskId': generatedImageTaskId,
    if (includeThumbnailBytes && thumbnailBytes != null)
      'thumbnailBase64': base64Encode(thumbnailBytes!),
  };

  ChatAttachment copyWith({
    Uint8List? thumbnailBytes,
    String? thumbnailKey,
    bool replaceThumbnailKey = false,
    String? generatedImageTaskId,
  }) => ChatAttachment(
    name: name,
    mimeType: mimeType,
    size: size,
    bytes: bytes,
    thumbnailBytes: thumbnailBytes ?? this.thumbnailBytes,
    thumbnailKey: replaceThumbnailKey
        ? thumbnailKey
        : thumbnailKey ?? this.thumbnailKey,
    generatedImageTaskId: generatedImageTaskId ?? this.generatedImageTaskId,
  );
}

class ChatMessage {
  const ChatMessage({
    this.id = '',
    required this.text,
    required this.isUser,
    this.attachments = const [],
    this.translatedText,
    this.isFailure = false,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as String? ?? '',
    text: json['text'] as String? ?? '',
    translatedText: json['translatedText'] as String?,
    isUser: json['isUser'] as bool? ?? false,
    isFailure:
        json['isFailure'] == true ||
        (json['isUser'] != true &&
            (json['text'] as String? ?? '').startsWith('连接失败：')),
    attachments: (json['attachments'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ChatAttachment.fromJson)
        .toList(growable: false),
  );

  final String text;
  final String id;
  String get collectionKey => id.isNotEmpty ? id : jsonEncode([isUser, text]);
  final String? translatedText;
  String get displayText => translatedText ?? text;
  final bool isUser;
  final bool isFailure;
  final List<ChatAttachment> attachments;

  Map<String, dynamic> toJson({bool includeAttachmentThumbnails = false}) => {
    if (id.isNotEmpty) 'id': id,
    'text': text,
    if (translatedText != null) 'translatedText': translatedText,
    'isUser': isUser,
    if (isFailure) 'isFailure': true,
    if (attachments.isNotEmpty)
      'attachments': attachments
          .map(
            (attachment) => attachment.toJson(
              includeThumbnailBytes: includeAttachmentThumbnails,
            ),
          )
          .toList(),
  };

  ChatMessage copyWith({
    String? text,
    List<ChatAttachment>? attachments,
    String? translatedText,
  }) => ChatMessage(
    id: id,
    text: text ?? this.text,
    translatedText:
        translatedText ?? (text == null ? this.translatedText : null),
    isUser: isUser,
    isFailure: isFailure,
    attachments: attachments ?? this.attachments,
  );
}

class LocalSaveSlot {
  const LocalSaveSlot({
    this.name = '',
    required this.index,
    required this.savedAt,
    required this.location,
    required this.messageCount,
    required this.preview,
  });

  final int index;
  final String name;
  final DateTime savedAt;
  final String location;
  final int messageCount;
  final String preview;
}
