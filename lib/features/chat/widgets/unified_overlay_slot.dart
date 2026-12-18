import 'package:flutter/material.dart';

import '../../../core/theme/atelier_semantic_colors.dart';
import '../models/chat_models.dart';

/// Unified non-modal overlay slot that grows upward directly above the bottom
/// control hub without a dark full-screen barrier.
///
/// Supports stepless vertical resizing via a top drag handle so users can
/// freely park the panel between compact preview and deep browsing.
class UnifiedOverlaySlot extends StatefulWidget {
  const UnifiedOverlaySlot({
    super.key,
    required this.title,
    required this.child,
    required this.onClose,
    this.initialHeightFraction = 0.44,
    this.minHeightFraction = 0.22,
    this.maxHeightFraction = 0.78,
    this.bottomAccessory,
  });

  final String title;
  final Widget child;
  final VoidCallback onClose;
  final double initialHeightFraction;
  final double minHeightFraction;
  final double maxHeightFraction;
  final Widget? bottomAccessory;

  @override
  State<UnifiedOverlaySlot> createState() => _UnifiedOverlaySlotState();
}

class _UnifiedOverlaySlotState extends State<UnifiedOverlaySlot> {
  late double _heightFraction;

  @override
  void initState() {
    super.initState();
    _heightFraction = widget.initialHeightFraction.clamp(
      widget.minHeightFraction,
      widget.maxHeightFraction,
    );
  }

  void _handleDragUpdate(DragUpdateDetails details, double viewportHeight) {
    if (viewportHeight <= 0) return;
    setState(() {
      _heightFraction = (_heightFraction - details.delta.dy / viewportHeight)
          .clamp(widget.minHeightFraction, widget.maxHeightFraction);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final panelHeight = (viewportHeight * _heightFraction).clamp(160.0, 680.0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Material(
        key: const Key('unified_overlay_slot'),
        color: semantics.tonalElevated.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: panelHeight,
          width: double.infinity,
          child: Column(
            children: [
              // Stepless resize drag handle
              GestureDetector(
                key: const Key('overlay_stepless_handle'),
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: (details) =>
                    _handleDragUpdate(details, viewportHeight),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 6),
                  child: Column(
                    children: [
                      Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.35,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: widget.onClose,
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(child: widget.child),
              if (widget.bottomAccessory != null) ...[
                Divider(height: 1, color: semantics.subtleDivider),
                widget.bottomAccessory!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Inverted-ergonomics dialogue history panel:
/// - Newest messages sit at the bottom closest to the thumb (`reverse: true`).
/// - Owns its own decoupled search input controller so filtering never leaks
///   into or disrupts the main chat composer's IME composition state.
class InvertedDialogueHistoryPanel extends StatefulWidget {
  const InvertedDialogueHistoryPanel({
    super.key,
    required this.messages,
    required this.characterName,
    required this.userLabel,
    this.searchHint = '篩選對話紀錄…',
    this.emptyLabel = '尚無對話紀錄',
  });

  final List<ChatMessage> messages;
  final String characterName;
  final String userLabel;
  final String searchHint;
  final String emptyLabel;

  @override
  State<InvertedDialogueHistoryPanel> createState() =>
      _InvertedDialogueHistoryPanelState();
}

class _InvertedDialogueHistoryPanelState
    extends State<InvertedDialogueHistoryPanel> {
  // Strictly decoupled from the main stage composer.
  final TextEditingController _filterController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final normalized = _query.trim().toLowerCase();
    final filtered = normalized.isEmpty
        ? widget.messages
        : widget.messages
              .where((m) => m.text.toLowerCase().contains(normalized))
              .toList(growable: false);

    return Column(
      children: [
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    widget.emptyLabel,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  key: const Key('inverted_history_list'),
                  reverse: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, reverseIndex) {
                    final message = filtered[filtered.length - 1 - reverseIndex];
                    final isUser = message.isUser;
                    return Align(
                      alignment: isUser
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        constraints: const BoxConstraints(maxWidth: 320),
                        decoration: BoxDecoration(
                          color: isUser
                              ? theme.colorScheme.primaryContainer
                              : semantics.tonalCard,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isUser ? widget.userLabel : widget.characterName,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isUser
                                    ? theme.colorScheme.onPrimaryContainer
                                          .withValues(alpha: 0.78)
                                    : theme.colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              message.text,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: isUser
                                    ? theme.colorScheme.onPrimaryContainer
                                    : theme.colorScheme.onSurface,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        // Bottom-anchored decoupled filter input closest to the thumb/keyboard.
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Container(
            decoration: BoxDecoration(
              color: semantics.tonalCard,
              borderRadius: BorderRadius.circular(999),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: TextField(
              key: const Key('history_decoupled_filter_input'),
              controller: _filterController,
              onChanged: (value) => setState(() => _query = value),
              style: theme.textTheme.bodySmall,
              decoration: InputDecoration(
                icon: Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                hintText: widget.searchHint,
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        iconSize: 16,
                        onPressed: () {
                          _filterController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
