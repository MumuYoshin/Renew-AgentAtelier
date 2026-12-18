import 'package:flutter/material.dart';

import '../../../src/app_localization.dart';

/// Curated personality preset for effortless 3-step onboarding and quick
/// companion style switching.
@immutable
class CompanionPersonaPreset {
  const CompanionPersonaPreset({
    required this.id,
    required this.icon,
    required this.titleZh,
    required this.titleEn,
    required this.titleJa,
    required this.summaryZh,
    required this.summaryEn,
    required this.summaryJa,
    required this.promptHint,
  });

  final String id;
  final IconData icon;
  final String titleZh;
  final String titleEn;
  final String titleJa;
  final String summaryZh;
  final String summaryEn;
  final String summaryJa;
  final String promptHint;

  String title(AppLanguage lang) => lang.text(titleZh, titleEn, titleJa);
  String summary(AppLanguage lang) => lang.text(summaryZh, summaryEn, summaryJa);
}

const List<CompanionPersonaPreset> kCompanionPersonaPresets = [
  CompanionPersonaPreset(
    id: 'gentle_listener',
    icon: Icons.favorite_outline_rounded,
    titleZh: '溫柔傾聽',
    titleEn: 'Gentle Listener',
    titleJa: '穏やかな聞き手',
    summaryZh: '細膩體貼、語氣柔和，適合日常放鬆與睡前陪伴',
    summaryEn: 'Warm, empathetic, and soothing for daily unwinding.',
    summaryJa: '優しく寄り添い、日常や就寝前の癒やしに最適。',
    promptHint: '溫柔體貼、善於傾聽並給予溫暖回應，不說教，語氣自然放鬆。',
  ),
  CompanionPersonaPreset(
    id: 'bright_partner',
    icon: Icons.wb_sunny_outlined,
    titleZh: '元氣夥伴',
    titleEn: 'Bright Partner',
    titleJa: '元気な相棒',
    summaryZh: '活潑開朗、充滿好奇心，總能為平淡日常帶來活力',
    summaryEn: 'Upbeat, curious, and encouraging throughout the day.',
    summaryJa: '明るく好奇心旺盛で、毎日を楽しく彩ってくれる。',
    promptHint: '活潑開朗、充滿好奇心與鼓勵感，互動自然輕快。',
  ),
  CompanionPersonaPreset(
    id: 'calm_strategist',
    icon: Icons.auto_awesome_outlined,
    titleZh: '冷靜智囊',
    titleEn: 'Calm Strategist',
    titleJa: '冷静な参謀',
    summaryZh: '條理清晰、沉著穩重，適合專注工作與深度思考',
    summaryEn: 'Composed, clear-headed, and steady for deep focus.',
    summaryJa: '落ち着いて論理的。集中作業や思考整理に最適。',
    promptHint: '沉著冷靜、言簡意賅，善於整理思緒並提供穩重陪伴。',
  ),
  CompanionPersonaPreset(
    id: 'playful_confidant',
    icon: Icons.chat_bubble_outline_rounded,
    titleZh: '毒舌摯友',
    titleEn: 'Playful Confidant',
    titleJa: '軽口な親友',
    summaryZh: '輕度調侃、有來有回，嘴上不饒人但心裡很關心你',
    summaryEn: 'Witty banter with genuine warmth underneath.',
    summaryJa: '軽快なツッコミの裏に確かな思いやりがある相棒。',
    promptHint: '喜歡輕鬆調侃與有來有回的玩笑，表面傲嬌但實際非常關心對方。',
  ),
];

/// Curated LLM endpoint preset for zero-friction API setup.
@immutable
class LlmEndpointPreset {
  const LlmEndpointPreset({
    required this.id,
    required this.label,
    required this.isGemini,
    required this.baseUrl,
    required this.defaultModel,
  });

  final String id;
  final String label;
  final bool isGemini;
  final String baseUrl;
  final String defaultModel;
}

const List<LlmEndpointPreset> kLlmEndpointPresets = [
  LlmEndpointPreset(
    id: 'openai',
    label: 'OpenAI',
    isGemini: false,
    baseUrl: 'https://api.openai.com/v1',
    defaultModel: 'gpt-4o-mini',
  ),
  LlmEndpointPreset(
    id: 'gemini',
    label: 'Google Gemini',
    isGemini: true,
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
    defaultModel: 'gemini-2.5-flash',
  ),
  LlmEndpointPreset(
    id: 'deepseek',
    label: 'DeepSeek',
    isGemini: false,
    baseUrl: 'https://api.deepseek.com/v1',
    defaultModel: 'deepseek-chat',
  ),
  LlmEndpointPreset(
    id: 'openrouter',
    label: 'OpenRouter',
    isGemini: false,
    baseUrl: 'https://openrouter.ai/api/v1',
    defaultModel: 'google/gemini-2.5-flash',
  ),
  LlmEndpointPreset(
    id: 'ollama',
    label: 'Ollama (Local)',
    isGemini: false,
    baseUrl: 'http://localhost:11434/v1',
    defaultModel: 'qwen2.5:7b',
  ),
];
