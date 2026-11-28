import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/conversation.dart';
import '../theme/app_motion.dart';
import '../theme/app_tokens.dart';

class ConversationList extends StatelessWidget {
  const ConversationList({
    super.key,
    required this.conversations,
    required this.onSelectConversation,
    this.selectedId,
  });

  final List<Conversation> conversations;
  final ValueChanged<Conversation> onSelectConversation;
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: conversations.length,
      itemBuilder: (context, index) {
        final conversation = conversations[index];
        return _ConversationTile(
          conversation: conversation,
          selected: selectedId != null && conversation.id == selectedId,
          onTap: () => onSelectConversation(conversation),
        );
      },
    );
  }
}

class _ConversationTile extends StatefulWidget {
  const _ConversationTile({
    required this.conversation,
    required this.onTap,
    this.selected = false,
  });

  final Conversation conversation;
  final VoidCallback onTap;
  final bool selected;

  @override
  State<_ConversationTile> createState() => _ConversationTileState();
}

class _ConversationTileState extends State<_ConversationTile> {
  bool _hovered = false;

  static const List<Color> _palette = <Color>[
    AppColors.primary,
    AppColors.accent,
    AppColors.info,
    AppColors.warning,
    AppColors.success,
  ];

  Color _avatarColor(String phone) =>
      _palette[phone.hashCode.abs() % _palette.length];

  String _initials(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 2) return digits.substring(digits.length - 2);
    return phone.length >= 2 ? phone.substring(phone.length - 2) : phone;
  }

  String _formatPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('55') && digits.length == 13) {
      return '+${digits.substring(0, 2)} ${digits.substring(2, 4)} ${digits.substring(4, 9)}-${digits.substring(9)}';
    }
    if (digits.startsWith('55') && digits.length == 12) {
      return '+${digits.substring(0, 2)} ${digits.substring(2, 4)} ${digits.substring(4, 8)}-${digits.substring(8)}';
    }
    return phone;
  }

  @override
  Widget build(BuildContext context) {
    final conversation = widget.conversation;
    final hasUnread = conversation.unreadCount > 0;
    final needsHuman = conversation.humanHandoffPending;
    final accent = _avatarColor(conversation.phoneNumber);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppMotion.hoverOf(context),
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          decoration: BoxDecoration(
            color: widget.selected
                ? const Color(0xFF20382F)
                : (_hovered ? AppColors.navHover : Colors.transparent),
            border: Border(
              bottom: BorderSide(
                color: AppColors.border.withValues(alpha: 0.4),
              ),
              left: BorderSide(
                width: 3,
                color: widget.selected ? AppColors.primary : Colors.transparent,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: AppRadius.sm,
                  border: Border.all(color: accent.withValues(alpha: 0.28)),
                ),
                child: Text(
                  _initials(conversation.phoneNumber),
                  style: GoogleFonts.inter(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _formatPhone(conversation.phoneNumber),
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              color: AppColors.text,
                              fontSize: 13,
                              fontWeight:
                                  hasUnread ? FontWeight.w700 : FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          conversation.formattedUpdatedAt,
                          style: GoogleFonts.inter(
                            color: AppColors.textMuted,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conversation.lastMessage.trim().isEmpty
                                ? 'Nenhuma mensagem ainda'
                                : conversation.lastMessage,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        if (hasUnread) ...[
                          const SizedBox(width: 8),
                          Container(
                            constraints: const BoxConstraints(minWidth: 18),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: AppRadius.pill,
                            ),
                            child: Text(
                              conversation.unreadCount.toString(),
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(
                                color: AppColors.onPrimary,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (needsHuman ||
                        conversation.aiEnabled ||
                        conversation.assigneeLabel.isNotEmpty ||
                        (conversation.groupName?.trim().isNotEmpty ?? false)) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (needsHuman)
                            const _MiniChip(
                              label: 'Aguardando humano',
                              color: AppColors.warning,
                            )
                          else
                            _MiniChip(
                              label: conversation.isAssignedToAi
                                  ? 'IA'
                                  : conversation.assigneeLabel,
                              color: conversation.isAssignedToAi
                                  ? AppColors.primary
                                  : AppColors.info,
                            ),
                          if (conversation.groupName != null &&
                              conversation.groupName!.trim().isNotEmpty)
                            _MiniChip(
                              label: conversation.groupName!.trim(),
                              color: AppColors.textMuted,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
