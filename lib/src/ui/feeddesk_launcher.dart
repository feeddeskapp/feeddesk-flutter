import 'package:flutter/material.dart';

import '../feeddesk.dart';
import '../feeddesk_client.dart';

class FeedDeskLauncher extends StatelessWidget {
  const FeedDeskLauncher({
    super.key,
    this.size = 56,
    this.icon = Icons.chat_bubble_rounded,
    this.onPressed,
  });

  final double size;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final client = FeedDesk.maybeClient;
    final color = client?.brandColor ?? FeedDeskOptions.navy;
    final label = client?.strings.t('launcher.label') ?? '';
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.circle,
        color: color,
        elevation: 6,
        shadowColor: const Color(0x66000000),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed ?? () => FeedDesk.show(),
          child: SizedBox.square(
            dimension: size,
            child: Icon(icon, color: Colors.white, size: size * 0.46),
          ),
        ),
      ),
    );
  }
}
