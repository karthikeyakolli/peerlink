import 'dart:async';
import 'package:flutter/material.dart';
import '../tokens/peerlink_tokens.dart';

/// Shimmer loading wave component inspired by modern streaming & design systems.
/// Replaces raw spinning progress indicators with animated skeleton cards.
class PeerLinkShimmer extends StatefulWidget {
  final Widget child;
  final Duration duration;
  final Color baseColor;
  final Color highlightColor;

  const PeerLinkShimmer({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1400),
    this.baseColor = const Color(0xFFE2E8F0),
    this.highlightColor = const Color(0xFFF8FAFC),
  });

  @override
  State<PeerLinkShimmer> createState() => _PeerLinkShimmerState();
}

class _PeerLinkShimmerState extends State<PeerLinkShimmer> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            final t = _controller.value;
            final double x1 = bounds.width * (t * 2.0 - 0.5);
            final double x2 = x1 + bounds.width * 0.5;
            return LinearGradient(
              begin: const Alignment(-1.0, -0.3),
              end: const Alignment(1.0, 0.3),
              colors: [
                widget.baseColor,
                widget.highlightColor,
                widget.baseColor,
              ],
              stops: const [0.0, 0.5, 1.0],
              transform: _SlidingGradientTransform(slidePercent: t),
            ).createShader(bounds);
          },
          child: widget.child,
        );
      },
    );
  }
}

class _SlidingGradientTransform extends GradientTransform {
  final double slidePercent;
  const _SlidingGradientTransform({required this.slidePercent});

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(bounds.width * (slidePercent * 2 - 1), 0.0, 0.0);
  }
}

/// Static rounded rectangle placeholder box used within shimmer trees.
class PeerLinkShimmerBox extends StatelessWidget {
  final double? width;
  final double? height;
  final double borderRadius;
  final Color color;

  const PeerLinkShimmerBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 8.0,
    this.color = const Color(0xFFE2E8F0),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Shimmer skeleton grid for media items (photos/videos).
class PeerLinkMediaSkeletonGrid extends StatelessWidget {
  final int count;
  final int crossAxisCount;

  const PeerLinkMediaSkeletonGrid({
    super.key,
    this.count = 12,
    this.crossAxisCount = 4,
  });

  @override
  Widget build(BuildContext context) {
    return PeerLinkShimmer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          int cols = (width / 160).floor();
          if (cols < 2) cols = 2;
          return GridView.builder(
            padding: const EdgeInsets.all(16),
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.88,
            ),
            itemCount: count,
            itemBuilder: (context, index) {
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Expanded(
                      child: PeerLinkShimmerBox(borderRadius: 0),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PeerLinkShimmerBox(width: width * 0.3, height: 10, borderRadius: 4),
                          const SizedBox(height: 6),
                          const PeerLinkShimmerBox(width: 45, height: 8, borderRadius: 4),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Shimmer skeleton list for file items.
class PeerLinkFileSkeletonList extends StatelessWidget {
  final int count;

  const PeerLinkFileSkeletonList({super.key, this.count = 8});

  @override
  Widget build(BuildContext context) {
    return PeerLinkShimmer(
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, __) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: const Row(
            children: [
              PeerLinkShimmerBox(width: 40, height: 40, borderRadius: 8),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PeerLinkShimmerBox(width: 160, height: 12, borderRadius: 4),
                    SizedBox(height: 6),
                    PeerLinkShimmerBox(width: 90, height: 9, borderRadius: 4),
                  ],
                ),
              ),
              PeerLinkShimmerBox(width: 24, height: 24, borderRadius: 6),
            ],
          ),
        ),
      ),
    );
  }
}

/// Netflix-style cinematic space switch transition banner overlay.
/// When switching between spaces (Files, Media, Share, Studio), plays a sleek
/// 350ms cinematic luminous sweep with the workspace's personality badge and tagline.
class PeerLinkSpaceTransitionOverlay extends StatefulWidget {
  final int spaceIndex;
  final VoidCallback onDismissed;

  const PeerLinkSpaceTransitionOverlay({
    super.key,
    required this.spaceIndex,
    required this.onDismissed,
  });

  @override
  State<PeerLinkSpaceTransitionOverlay> createState() => _PeerLinkSpaceTransitionOverlayState();
}

class _PeerLinkSpaceTransitionOverlayState extends State<PeerLinkSpaceTransitionOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );

    _scaleAnimation = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.6, curve: Curves.easeOutBack)),
    );

    _opacityAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 35),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 35),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 30),
    ]).animate(_controller);

    _controller.forward().then((_) {
      if (mounted) widget.onDismissed();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final personality = PeerLinkTokens.getWorkspacePersonality(widget.spaceIndex);

    IconData icon;
    String title;
    String subtitle;

    switch (widget.spaceIndex) {
      case 1:
        icon = Icons.smart_display_rounded;
        title = 'MEDIA HUB';
        subtitle = 'Universal Media Player, Video Theater & Gallery';
        break;
      case 2:
        icon = Icons.bolt_rounded;
        title = 'PEERBEAM SHARE';
        subtitle = 'Ultra-Fast Zero-Cloud Direct P2P Transfer Engine';
        break;
      case 3:
        icon = Icons.build_rounded;
        title = 'TOOLS & UTILITIES';
        subtitle = 'Diagnostics & Network Utilities';
        break;
      case 0:
      default:
        icon = Icons.folder_rounded;
        title = 'FILE MANAGER';
        subtitle = 'System Storage & Cryptographic Secure Vault';
        break;
    }

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final opacity = _opacityAnimation.value.clamp(0.0, 1.0);
          final scale = _scaleAnimation.value;
          return Opacity(
            opacity: opacity,
            child: Container(
              color: const Color(0xCC090A12),
              alignment: Alignment.center,
              child: Transform.scale(
                scale: scale,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF131522),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: personality.primaryColor.withValues(alpha: 0.4), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: personality.primaryColor.withValues(alpha: 0.35),
                        blurRadius: 36,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: personality.primaryColor.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                          border: Border.all(color: personality.primaryColor.withValues(alpha: 0.5)),
                        ),
                        child: Icon(icon, size: 36, color: personality.primaryColor),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        title,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2.5,
                          shadows: [
                            Shadow(color: personality.primaryColor, blurRadius: 16),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Netflix-style cinematic full app launch intro overlay.
/// Features a deep obsidian backdrop, glowing expanding logo animation,
/// radiant cinematic ribbon glow, and stylized tagline.
class PeerLinkCinematicIntro extends StatefulWidget {
  final VoidCallback onFinish;

  const PeerLinkCinematicIntro({super.key, required this.onFinish});

  @override
  State<PeerLinkCinematicIntro> createState() => _PeerLinkCinematicIntroState();
}

class _PeerLinkCinematicIntroState extends State<PeerLinkCinematicIntro> with TickerProviderStateMixin {
  late AnimationController _scaleController;
  late AnimationController _fadeController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _letterSpacingAnimation;
  late Animation<double> _glowAnimation;
  Timer? _dismissTimer;

  @override
  void initState() {
    super.initState();
    _scaleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    _scaleAnimation = Tween<double>(begin: 0.75, end: 1.05).animate(
      CurvedAnimation(parent: _scaleController, curve: Curves.easeOutCubic),
    );

    _letterSpacingAnimation = Tween<double>(begin: 1.0, end: 6.0).animate(
      CurvedAnimation(parent: _scaleController, curve: Curves.easeOutQuart),
    );

    _glowAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.2, end: 1.0), weight: 60),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.6), weight: 40),
    ]).animate(_scaleController);

    _scaleController.forward();

    // Auto-dismiss after 1.25s
    _dismissTimer = Timer(const Duration(milliseconds: 1250), () {
      if (mounted) {
        _fadeController.forward().then((_) {
          if (mounted) widget.onFinish();
        });
      }
    });
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _scaleController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  void _skip() {
    _dismissTimer?.cancel();
    widget.onFinish();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _skip,
      behavior: HitTestBehavior.opaque,
      child: AnimatedBuilder(
        animation: Listenable.merge([_scaleController, _fadeController]),
        builder: (context, _) {
          final fadeOut = (1.0 - _fadeController.value).clamp(0.0, 1.0);
          final scale = _scaleAnimation.value;
          final spacing = _letterSpacingAnimation.value;
          final glow = _glowAnimation.value;

          return Opacity(
            opacity: fadeOut,
            child: Container(
              color: const Color(0xFF080910),
              alignment: Alignment.center,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Radiant backdrop prism gradient (Netflix style luminous beams)
                  Positioned.fill(
                    child: Center(
                      child: Container(
                        width: 320,
                        height: 320,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              const Color(0xFF3B82F6).withValues(alpha: 0.22 * glow),
                              const Color(0xFF8B5CF6).withValues(alpha: 0.18 * glow),
                              const Color(0xFF10B981).withValues(alpha: 0.12 * glow),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.35, 0.65, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Center Monogram & Typography
                  Transform.scale(
                    scale: scale,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Stylized Logo Monogram
                        Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFF38BDF8),
                                Color(0xFF6366F1),
                                Color(0xFF8B5CF6),
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF6366F1).withValues(alpha: 0.55 * glow),
                                blurRadius: 28,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                          child: const Icon(Icons.hub_rounded, size: 40, color: Colors.white),
                        ),
                        const SizedBox(height: 20),

                        // Title with dynamic letter spacing expansion
                        Text(
                          'PEERLINK',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            letterSpacing: spacing,
                            shadows: [
                              Shadow(
                                color: const Color(0xFF38BDF8).withValues(alpha: 0.8),
                                blurRadius: 20,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Tagline
                        const Text(
                          'FAST • PRIVATE • LOCAL-FIRST',
                          style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2.2,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Tap to skip hint in bottom
                  Positioned(
                    bottom: 24,
                    child: Opacity(
                      opacity: 0.5,
                      child: Text(
                        'Tap anywhere to skip',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
