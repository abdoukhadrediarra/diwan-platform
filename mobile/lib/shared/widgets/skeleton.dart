import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Animated shimmer placeholder block without external packages.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 8,
  });

  final double? width;
  final double height;
  final double borderRadius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = DiwanPalette.of(context);
    return FadeTransition(
      opacity: Tween<double>(begin: 0.4, end: 0.9).animate(_controller),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: palette.stone,
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
      ),
    );
  }
}

/// Skeleton list shown while a diwan is loading.
class DiwanListSkeleton extends StatelessWidget {
  const DiwanListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        const SkeletonBox(width: 180, height: 34),
        const SizedBox(height: 12),
        const SkeletonBox(height: 18),
        const SizedBox(height: 20),
        const SkeletonBox(height: 48),
        const SizedBox(height: 16),
        for (var i = 0; i < 6; i++)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: SkeletonBox(height: 76),
          ),
      ],
    );
  }
}

/// Skeleton sheet shown while a poem is loading.
class PoemSkeleton extends StatelessWidget {
  const PoemSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = DiwanPalette.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
      children: [
        const Center(child: SkeletonBox(width: 180, height: 24)),
        const SizedBox(height: 12),
        const Center(child: SkeletonBox(width: 240, height: 38)),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: palette.sheet,
            border: Border.all(color: palette.rule),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Column(
            children: [
              SkeletonBox(height: 28),
              SizedBox(height: 18),
              SkeletonBox(height: 28),
              SizedBox(height: 18),
              SkeletonBox(height: 28),
              SizedBox(height: 18),
              SkeletonBox(width: 220, height: 28),
            ],
          ),
        ),
      ],
    );
  }
}
