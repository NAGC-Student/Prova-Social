import 'package:flutter/material.dart';

class ProfileAvatar extends StatefulWidget {
  const ProfileAvatar({
    required this.radius,
    this.image,
    this.backgroundColor,
    super.key,
  });

  final double radius;
  final ImageProvider<Object>? image;
  final Color? backgroundColor;

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  var _imageFailed = false;

  @override
  void didUpdateWidget(covariant ProfileAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) _imageFailed = false;
  }

  void _handleImageError(Object error, StackTrace? stackTrace) {
    if (!mounted || _imageFailed) return;
    setState(() => _imageFailed = true);
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.image;
    final showFallback = image == null || _imageFailed;
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor:
          widget.backgroundColor ??
          Theme.of(context).colorScheme.primaryContainer,
      backgroundImage: showFallback ? null : image,
      onBackgroundImageError: showFallback ? null : _handleImageError,
      child: showFallback
          ? ExcludeSemantics(
              child: Icon(
                Icons.person_outline_rounded,
                size: widget.radius,
                color: Theme.of(context).colorScheme.primary,
              ),
            )
          : null,
    );
  }
}
