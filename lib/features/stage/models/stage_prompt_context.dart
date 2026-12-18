/// A prompt snapshot supplied by the real animation/stage resolver.
///
/// Populate this from currently loaded resources, not user-text keywords.
/// Existing callers may omit it; omission means UNKNOWN, not "all playable".
/// This object does not play, replace, or schedule any animation.
class CharacterPerformancePromptContext {
  CharacterPerformancePromptContext({
    required this.appearanceId,
    required this.posture,
    required this.revision,
    required this.resourcesReady,
    required Map<String, String> playableActionDescriptions,
    Map<String, String> playableMotionGroupDescriptions = const {},
    this.expressionIntensities = const {},
    this.availablePostures = const {},
    this.postureManuallySelected = false,
  }) : playableActionDescriptions = Map<String, String>.unmodifiable(
         playableActionDescriptions,
       ),
       playableMotionGroupDescriptions = Map<String, String>.unmodifiable(
         playableMotionGroupDescriptions,
       ) {
    if (appearanceId.trim().isEmpty || posture.trim().isEmpty || revision < 0) {
      throw ArgumentError(
        'Performance context requires a valid appearance, '
        'posture and non-negative revision.',
      );
    }
    for (final entry in this.playableActionDescriptions.entries) {
      if (!actionDescriptions.containsKey(entry.key) ||
          entry.value.trim().isEmpty) {
        throw ArgumentError('Invalid action capability: ${entry.key}');
      }
    }
    for (final entry in this.playableMotionGroupDescriptions.entries) {
      if (!RegExp(r'^grp_[a-z0-9_]+$').hasMatch(entry.key) ||
          entry.value.trim().isEmpty) {
        throw ArgumentError('Invalid motion group capability: ${entry.key}');
      }
    }
  }

  static const noActionDescription = '本段不发起新的主要动作；不是取消正在播放的动作。';

  // These are semantic definitions, NOT a list of verified animation assets.
  static const actionDescriptions = <String, String>{
    'none': noActionDescription,
    'acknowledge': '确认、赞同、认真回应；具体姿态以运行时说明为准。',
    'disagree': '否定、制止、反对或质疑；不保证资源包含抱臂或叉腰。',
    'think': '思考、犹豫、疑惑；不保证资源包含挠头或挠脸。',
    'explain': '解释、介绍或展示。',
    'excited': '表达兴奋或庆祝。',
    'wave': '挥手问候或告别。',
    'shy': '害羞或不好意思；是否遮脸由实际资源决定。',
    'surprised': '惊讶或意外反应。',
    'comfort': '安慰、鼓励或温柔陪伴。',
    'playful': '轻松调侃、俏皮互动。',
    'invite': '邀请参与、靠近或拥抱；具体能呈现的动作以运行时说明为准。',
  };

  /// Face labels are a small, stable protocol. The model chooses the
  /// semantic state; the client resolves it to the currently loaded face
  /// resources. Keep this separate from Fish Audio delivery cues.
  static const faceDescriptions = <String, String>{
    'neutral': '平静、专注或自然聆听。',
    'happy': '温暖开心、认可或轻松回应。',
    'laughing': '明显被逗乐或兴奋大笑；不要用于普通微笑。',
    'angry': '明确不满、坚决拒绝或被冒犯；不是轻微吐槽。',
    'sad': '低落、失望或难过。',
    'crying': '情绪已经溢出、哭泣或强烈悲伤。',
    'shy': '害羞、被夸后不好意思或亲近感上升。',
    'tease': '带笑的调侃、揶揄或故意逗弄。',
    'cuddle': '温柔亲昵、想靠近或安静陪伴。',
  };

  /// Compact semantic pairings guide the model without matching user text in
  /// the client. They are suggestions, not forced one-to-one mappings.
  static const performancePairings = <String, String>{
    'greeting_or_welcome': 'wave/acknowledge + happy/neutral',
    'listening_or_agreement': 'acknowledge + neutral/happy',
    'question_or_uncertainty': 'think + neutral/shy',
    'explanation_or_demonstration': 'explain + confident/happy/neutral',
    'discovery_or_success': 'excited + happy/laughing',
    'surprising_change': 'surprised + surprised',
    'comfort_or_encouragement': 'comfort + cuddle/happy/sad',
    'playful_teasing': 'playful + tease/laughing',
    'invitation_or_closeness': 'invite + happy/cuddle/shy',
    'boundary_or_refusal': 'disagree + neutral/angry',
    'embarrassment_or_praise': 'shy + shy/happy',
    'grief_or_apology': 'comfort + sad/crying',
  };

  final String appearanceId;
  final String posture;

  /// The caller must change this when appearance, posture or resources change.
  /// Playback must recheck this revision; prompt construction cannot do so.
  final int revision;
  final bool resourcesReady;
  final Map<String, String> playableActionDescriptions;
  final Map<String, String> playableMotionGroupDescriptions;
  final Map<String, List<String>> expressionIntensities;
  final Map<String, String> availablePostures;
  final bool postureManuallySelected;

  Map<String, Object?> toPromptData() => {
    'status': resourcesReady ? 'ready' : 'not_ready',
    'appearanceId': appearanceId,
    'posture': posture,
    'postureManuallySelected': postureManuallySelected,
    'availablePostures': resourcesReady ? availablePostures : const {},
    'revision': revision,
    'actions': <String, String>{
      if (resourcesReady) ...playableActionDescriptions,
      'none': noActionDescription,
    },
    'motionGroups': <String, String>{
      if (resourcesReady) ...playableMotionGroupDescriptions,
    },
  };
}
