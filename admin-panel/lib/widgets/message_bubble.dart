import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../models/message.dart';
import '../services/conversation_service.dart';
import '../theme/app_tokens.dart';

class MessageBubble extends StatefulWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.conversationId,
  });

  final ChatMessageModel message;
  final String conversationId;

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  Uint8List? _mediaBytes;

  @override
  void initState() {
    super.initState();
    _loadMedia();
  }

  @override
  void didUpdateWidget(covariant MessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.id != widget.message.id || oldWidget.message.mediaUrl != widget.message.mediaUrl) {
      _mediaBytes = null;
      _loadMedia();
    }
  }

  Future<void> _loadMedia() async {
    final msg = widget.message;
    if (!msg.hasMedia) return;
    final type = msg.messageType.toLowerCase();
    if (!{'image', 'audio', 'video', 'document', 'sticker'}.contains(type)) return;
    try {
      final bytes = await conversationService.fetchMessageMedia(widget.conversationId, msg.id);
      if (!mounted) return;
      setState(() => _mediaBytes = Uint8List.fromList(bytes));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final isUser = message.isUser;
    final timestamp = DateFormat('HH:mm').format(message.createdAt.toLocal());
  final type = message.messageType.toLowerCase();

    Widget body;
    if (message.hasMedia && type == 'image' && _mediaBytes != null) {
      body = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(_mediaBytes!, width: 260, fit: BoxFit.cover, gaplessPlayback: true),
      );
    } else if (message.hasMedia && type == 'audio' && _mediaBytes != null) {
      body = Text('[Áudio — reprodução no WhatsApp]', style: _textStyle());
    } else if (message.hasMedia && type == 'video') {
      body = Text(message.content.isNotEmpty ? message.content : '[Vídeo]', style: _textStyle());
    } else if (message.hasMedia && type == 'document') {
      body = Text(message.filename != null ? 'Documento: ${message.filename}' : message.content, style: _textStyle());
    } else {
      body = Text(message.content, style: _textStyle());
    }

    if (message.deliveryFailed && message.isAgent) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          body,
          const SizedBox(height: 6),
          Text(
            message.deliveryErrorHint ?? 'Não entregue no WhatsApp do cliente.',
            style: GoogleFonts.inter(
              color: AppColors.danger,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: isUser ? Alignment.centerLeft : Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: isUser ? CrossAxisAlignment.start : CrossAxisAlignment.end,
            children: [
              Container(
                constraints: const BoxConstraints(maxWidth: 420),
                padding: type == 'image' && _mediaBytes != null
                    ? EdgeInsets.zero
                    : const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(
                  color: isUser
                      ? const Color(0xFF202D30)
                      : const Color(0xFF193D33),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(isUser ? 3 : 14),
                    topRight: Radius.circular(isUser ? 14 : 3),
                    bottomLeft: const Radius.circular(14),
                    bottomRight: const Radius.circular(14),
                  ),
                  border: Border.all(
                    color: isUser
                        ? const Color(0xFF354441)
                        : const Color(0xFF305D4C),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 7,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    body,
                    const SizedBox(height: 6),
                    Text(
                      timestamp,
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  TextStyle _textStyle() {
    return GoogleFonts.inter(color: AppColors.text, fontSize: 13, height: 1.45);
  }
}