import 'package:flutter/material.dart';

// Grey shapes in the layout of what's coming, with a soft light passing
// over them, shown while the first page of listings loads. When the phone
// asks for less motion, the light stays still.

class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});

  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF1F1F1F) : const Color(0xFFECE7E0);
    final light = dark ? const Color(0xFF2C2C2C) : const Color(0xFFF7F4F0);
    return Semantics(
      label: 'Loading listings',
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _controller,
          child: widget.child,
          builder: (context, child) {
            final t = _controller.value;
            return ShaderMask(
              blendMode: BlendMode.srcATop,
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment(-3 + 4 * t, -0.2),
                end: Alignment(-1 + 4 * t, 0.2),
                colors: [base, light, base],
                stops: const [0.25, 0.5, 0.75],
              ).createShader(bounds),
              child: child,
            );
          },
        ),
      ),
    );
  }
}

/// A plain block in the placeholder colour.
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({super.key, this.width, this.height, this.radius = 8});

  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1F1F1F) : const Color(0xFFECE7E0),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// The shape of a post card: the photo edge to edge (the seller and price
/// sit on it), then the title, the two contact buttons and a line.
class PostCardSkeleton extends StatelessWidget {
  const PostCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const AspectRatio(aspectRatio: 4 / 5, child: SkeletonBlock(radius: 0)),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBlock(height: 16),
              SizedBox(height: 6),
              SkeletonBlock(width: 200, height: 16),
              SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: SkeletonBlock(height: 46, radius: 12)),
                  SizedBox(width: 10),
                  Expanded(child: SkeletonBlock(height: 46, radius: 12)),
                ],
              ),
              SizedBox(height: 16),
              Row(
                children: [
                  SkeletonBlock(width: 44, height: 20),
                  SizedBox(width: 12),
                  SkeletonBlock(width: 44, height: 20),
                  SizedBox(width: 12),
                  SkeletonBlock(width: 24, height: 20),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 14),
          child: Divider(
            height: 1,
            thickness: 1,
            color: dark ? const Color(0x14FFFFFF) : theme.colorScheme.outline,
          ),
        ),
      ],
    );
  }
}

/// The shape of a small Explore grid tile (photo, price, one line).
class GridTileSkeleton extends StatelessWidget {
  const GridTileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(aspectRatio: 4 / 5, child: SkeletonBlock(radius: 12)),
        SizedBox(height: 8),
        SkeletonBlock(width: 72, height: 16),
        SizedBox(height: 6),
        SkeletonBlock(width: 110, height: 11),
      ],
    );
  }
}

/// Two post-card shapes, for a list that's loading its first page.
Widget sliverCardSkeletons({int count = 2}) => SliverToBoxAdapter(
      child: Shimmer(
        child: Column(children: List.generate(count, (_) => const PostCardSkeleton())),
      ),
    );

/// Six tile shapes in two columns, for the Explore grid.
Widget sliverGridSkeletons({int count = 6}) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      sliver: SliverToBoxAdapter(
        child: Shimmer(
          child: GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 16,
            crossAxisSpacing: 12,
            childAspectRatio: exploreTileAspectRatio,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: List.generate(count, (_) => const GridTileSkeleton()),
          ),
        ),
      ),
    );

/// Width ÷ height of an Explore grid tile: a 4:5 photo plus two lines.
const double exploreTileAspectRatio = 0.62;
