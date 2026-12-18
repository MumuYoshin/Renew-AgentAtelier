import '../../../src/app_localization.dart';
import '../models/proactive_companion_models.dart';

/// Contextual proactive companion engine driving:
/// 1. Time-of-day lighting atmosphere transitions (morning / afternoon / evening / late night)
/// 2. Long-absence detection ("久違回來") and proactive opening lines
/// 3. Occasional character life moments + "隨手拍" (candid snapshot) prompts grounded in recent memory
class ProactiveCompanionEngine {
  ProactiveCompanionEngine({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  CompanionTimePeriod currentPeriod([DateTime? now]) =>
      CompanionTimePeriod.fromDateTime(now ?? _clock());

  StageAtmospherePreset currentAtmosphere([DateTime? now]) =>
      StageAtmospherePreset.forPeriod(currentPeriod(now));

  AbsenceTier evaluateAbsence(DateTime? lastInteraction, [DateTime? now]) {
    if (lastInteraction == null) return AbsenceTier.none;
    final current = now ?? _clock();
    return AbsenceTier.fromElapsed(current.difference(lastInteraction));
  }

  /// Determines whether the companion should offer a fresh proactive greeting.
  bool shouldOfferGreeting({
    DateTime? lastInteraction,
    DateTime? lastProactiveAt,
    CompanionTimePeriod? lastGreetedPeriod,
    Duration minCooldown = const Duration(hours: 2),
    DateTime? now,
  }) {
    final current = now ?? _clock();
    if (lastProactiveAt != null &&
        current.difference(lastProactiveAt) < minCooldown) {
      return false;
    }

    final absence = evaluateAbsence(lastInteraction, current);
    if (absence == AbsenceTier.returning ||
        absence == AbsenceTier.longAbsence) {
      return true;
    }

    final period = currentPeriod(current);
    if (lastGreetedPeriod == null || lastGreetedPeriod != period) {
      return true;
    }
    return false;
  }

  /// Produces a localized proactive greeting + an LLM prompt for richer
  /// generation when an online model is configured.
  ProactiveGreeting buildProactiveGreeting({
    required String characterName,
    required AppLanguage language,
    DateTime? lastInteraction,
    List<String> recentMemories = const [],
    String? personaNote,
    DateTime? now,
  }) {
    final current = now ?? _clock();
    final period = currentPeriod(current);
    final absence = evaluateAbsence(lastInteraction, current);
    final memoryHook = _pickMemorySnippet(recentMemories);
    final safeName = characterName.trim().isEmpty
        ? language.text('夥伴', 'Companion', 'パートナー')
        : characterName.trim();

    final String headline;
    final String message;
    final String emotion;

    if (absence == AbsenceTier.longAbsence) {
      headline = language.text('好久不見', 'Welcome Back', 'お帰りなさい');
      emotion = 'happy';
      message = memoryHook != null
          ? language.text(
              '你終於回來了！前陣子還想起「$memoryHook」，最近過得還好嗎？',
              'You are finally back! I was just thinking about "$memoryHook". How have you been?',
              'やっと帰ってきたね！この前「$memoryHook」のことを思い出してたんだよ。元気だった？',
            )
          : language.text(
              '好久不見啦，你一回來我就放心了。今天想先聊點什麼？',
              'It has been a while! I am glad you are back. What is on your mind today?',
              '久しぶりだね、戻ってきてくれて安心したよ。今日は何から話そうか？',
            );
    } else if (absence == AbsenceTier.returning) {
      headline = language.text('歡迎回來', 'Glad You Are Back', 'おかえり');
      emotion = 'warm';
      message = memoryHook != null
          ? language.text(
              '歡迎回來～${period.label(language)}好！上次提到的「$memoryHook」後來怎麼樣了？',
              'Welcome back! Good ${period.label(language).toLowerCase()}. How did "$memoryHook" turn out?',
              'おかえり！前回話してた「$memoryHook」、その後どうなった？',
            )
          : language.text(
              '歡迎回來，${period.label(language)}的氣氛剛好很舒服呢，要一起待會兒嗎？',
              'Welcome back. The ${period.label(language).toLowerCase()} feels peaceful—want to hang out for a bit?',
              'おかえりなさい。少し一緒にゆっくりしていかない？',
            );
    } else {
      headline = period.label(language);
      switch (period) {
        case CompanionTimePeriod.morning:
          emotion = 'happy';
          message = language.text(
            '早安！今天的精神還不錯吧？要不要先喝杯熱飲，再慢慢開始今天的安排？',
            'Good morning! Ready to ease into the day together? Grab something warm to drink first.',
            'おはよう！今日も無理せず、ゆっくり始めようね。',
          );
        case CompanionTimePeriod.afternoon:
          emotion = 'calm';
          message = language.text(
            '午後時光容易犯睏呢，稍微伸個懶腰，跟我說說今天過得如何吧。',
            'Afternoons can get sleepy. Take a quick stretch and tell me how your day is going.',
            '午後は眠くなりやすいよね。少し伸びをして、今日の調子を聞かせて？',
          );
        case CompanionTimePeriod.evening:
          emotion = 'warm';
          message = language.text(
            '傍晚了，今天辛苦啦。窗外光線柔和下來了，需要我陪你放鬆一下嗎？',
            'Evening already—you worked hard today. Want to unwind together for a bit?',
            'もう夕方だね、今日もお疲れさま。少し息抜きしようか？',
          );
        case CompanionTimePeriod.lateNight:
          emotion = 'sleepy';
          message = language.text(
            '已經深夜了呢…如果還沒睡意，我可以小聲陪你聊一會兒，或開睡前 ASMR 倒數喔。',
            'It is getting late… if you are still awake, I can keep you company quietly or start a bedtime ASMR timer.',
            'もう深夜だね…眠れないなら静かにお話しするか、おやすみASMRを流そうか？',
          );
      }
    }

    final llmPrompt = _buildGreetingLlmPrompt(
      characterName: safeName,
      period: period,
      absence: absence,
      memoryHook: memoryHook,
      personaNote: personaNote,
    );

    return ProactiveGreeting(
      id: 'greet_${current.millisecondsSinceEpoch}',
      period: period,
      absenceTier: absence,
      headline: headline,
      message: message,
      llmPrompt: llmPrompt,
      createdAt: current,
      suggestedEmotion: emotion,
      memoryHook: memoryHook,
    );
  }

  /// Generates a small character life moment and an optional "隨手拍" (candid
  /// snapshot) prompt that can be handed directly to the image generation
  /// service.
  CompanionLifeMoment buildLifeMoment({
    required String characterName,
    required AppLanguage language,
    List<String> recentMemories = const [],
    String? personaNote,
    bool includeCandidSnapshot = true,
    DateTime? now,
  }) {
    final current = now ?? _clock();
    final period = currentPeriod(current);
    final memoryHook = _pickMemorySnippet(recentMemories);
    final safeName = characterName.trim().isEmpty
        ? language.text('夥伴', 'Companion', 'パートナー')
        : characterName.trim();

    final (title, caption, scenePrompt) = switch (period) {
      CompanionTimePeriod.morning => (
        language.text('晨光小動態', 'Morning Moment', '朝のひとコマ'),
        memoryHook != null
            ? language.text(
                '剛泡好一杯熱茶，順便把上次聊到的「$memoryHook」記在筆記本上了。',
                'Just brewed some morning tea and jotted down a note about "$memoryHook".',
                '温かいお茶を淹れて、この前の「$memoryHook」をメモしてたところだよ。',
              )
            : language.text(
                '窗邊的晨光剛好照進來，我先幫你把今天的心情預熱好啦。',
                'Sunlight just hit the windowsill—warming up the cozy morning vibe for you.',
                '窓から朝日が差し込んできたよ。今日もいい一日になりそう。',
              ),
        'candid slice-of-life photo of $safeName in soft warm morning sunlight near a window with a cup of tea, natural expression, cozy indoor atmosphere, anime illustration style',
      ),
      CompanionTimePeriod.afternoon => (
        language.text('午後隨筆', 'Afternoon Note', '午後のメモ'),
        memoryHook != null
            ? language.text(
                '下午偷閒看書的時候，忽然聯想到你說過的「$memoryHook」。',
                'Taking a quiet afternoon break and suddenly remembered what you shared about "$memoryHook".',
                '午後に本を読んでいたら、あなたが話してくれた「$memoryHook」をふと思い出したよ。',
              )
            : language.text(
                '午後的風很舒服，正在整理桌上的小物，順便等你忙完回來。',
                'Breezy afternoon here—tidying up the desk while waiting for your next break.',
                '午後の風が心地いいね。机を片付けながら待ってるよ。',
              ),
        'candid afternoon snapshot of $safeName relaxing at a sunlit desk with notebooks and gentle breeze, warm natural colors, slice-of-life anime illustration',
      ),
      CompanionTimePeriod.evening => (
        language.text('黃昏隨手拍', 'Golden Hour', '夕暮れのスナップ'),
        memoryHook != null
            ? language.text(
                '夕陽把雲染成暖橘色了，忍不住想和你分享這個瞬間，也想起「$memoryHook」。',
                'The sunset painted the clouds warm amber—wanted to share this view while thinking of "$memoryHook".',
                '夕焼けがとても綺麗だったから、あなたにも見せたくなったよ。「$memoryHook」のことも思い出したな。',
              )
            : language.text(
                '天色漸漸轉成暖橘與暮紫，收工後記得讓眼睛休息一下喔。',
                'The sky is turning warm amber and twilight violet—remember to rest your eyes after wrapping up.',
                '空がオレンジ色に染まってきたね。作業が落ち着いたら目を休めてね。',
              ),
        'candid golden hour photo of $safeName by a balcony looking at a warm sunset sky, soft glowing rim light, peaceful smile, anime illustration',
      ),
      CompanionTimePeriod.lateNight => (
        language.text('深夜暖燈', 'Late-Night Lamp', '深夜のランプ'),
        memoryHook != null
            ? language.text(
                '點著小夜燈回顧今天的紀錄，看到「$memoryHook」還是覺得很溫暖。',
                'Sitting by a warm night lamp reviewing today and smiling at "$memoryHook".',
                '小さなランプの下で今日を振り返って、「$memoryHook」を思い出してほっこりしてたよ。',
              )
            : language.text(
                '留了一盞低亮度的暖黃小燈，夜深了也別一個人硬撐喔。',
                'Left a soft warm night lamp on—don’t push yourself too hard this late.',
                '優しい暖色のランプを灯しておいたよ。夜更かししすぎないでね。',
              ),
        'candid cozy late-night illustration of $safeName beside a dim warm desk lamp, quiet starry window, gentle relaxed expression, soft low-key lighting',
      ),
    };

    final candidPrompt = includeCandidSnapshot
        ? [
            scenePrompt,
            if (personaNote != null && personaNote.trim().isNotEmpty)
              'character vibe: ${personaNote.trim()}',
            if (memoryHook != null) 'subtle memory motif: $memoryHook',
          ].join(', ')
        : null;

    return CompanionLifeMoment(
      id: 'moment_${current.millisecondsSinceEpoch}',
      period: period,
      title: title,
      caption: caption,
      createdAt: current,
      memoryContext: memoryHook,
      candidImagePrompt: candidPrompt,
    );
  }

  String? _pickMemorySnippet(List<String> recentMemories) {
    for (final raw in recentMemories) {
      final cleaned = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (cleaned.isEmpty) continue;
      if (cleaned.length <= 42) return cleaned;
      return '${cleaned.substring(0, 40)}…';
    }
    return null;
  }

  String _buildGreetingLlmPrompt({
    required String characterName,
    required CompanionTimePeriod period,
    required AbsenceTier absence,
    String? memoryHook,
    String? personaNote,
  }) {
    final buffer = StringBuffer()
      ..write('You are $characterName. ')
      ..write('Current period: ${period.name}. ')
      ..write('User absence tier: ${absence.name}. ');
    if (personaNote != null && personaNote.trim().isNotEmpty) {
      buffer.write('Persona: ${personaNote.trim()}. ');
    }
    if (memoryHook != null) {
      buffer.write('Recent memory to weave in naturally: "$memoryHook". ');
    }
    buffer.write(
      'Write a short, warm, natural 1-2 sentence opening greeting without meta commentary.',
    );
    return buffer.toString();
  }
}
