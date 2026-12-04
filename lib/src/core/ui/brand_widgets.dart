import 'package:flutter/material.dart';

import 'courier_theme.dart';

/// Shared building blocks of the Jarz courier look.
///
/// Screens compose these instead of hand-rolling bordered containers, so a
/// banner, a pill or a card looks and behaves the same everywhere. All of them
/// are flat fills with at most one soft shadow — nothing blurred, nothing
/// animated per frame — because the fleet runs on entry-level Android phones.

/// The branded app bar: the plum-to-berry gradient under white text.
///
/// A function rather than a subclass so every screen still gets a plain
/// [AppBar] (tests and Material both look for that type).
AppBar brandAppBar({
  required Widget title,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  Widget? leading,
  bool automaticallyImplyLeading = true,
  double? toolbarHeight,
}) {
  return AppBar(
    title: title,
    actions: actions,
    bottom: bottom,
    leading: leading,
    automaticallyImplyLeading: automaticallyImplyLeading,
    toolbarHeight: toolbarHeight,
    // SizedBox.expand: the app bar lays this out with loose constraints, and a
    // childless DecoratedBox would collapse to nothing.
    flexibleSpace: const SizedBox.expand(
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: CourierBrand.headerGradient),
      ),
    ),
  );
}

/// The Jarz logo on a white rounded tile.
///
/// The logo is plum and berry on transparent, so it always sits on white — on
/// the plum header it would vanish. Decoded at display size (`cacheWidth`) so a
/// cheap phone does not hold a full-resolution bitmap for an 96 dp badge.
class JarzLogo extends StatelessWidget {
  const JarzLogo({super.key, this.size = 96, this.elevated = true});

  final double size;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
    return Semantics(
      label: 'Jarz',
      image: true,
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(size * 0.28),
          boxShadow: elevated
              ? <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Image.asset(
          'assets/images/logo.png',
          fit: BoxFit.contain,
          cacheWidth: (size * dpr).round(),
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => Icon(
            Icons.delivery_dining,
            size: size * 0.6,
            color: CourierTheme.brand,
          ),
        ),
      ),
    );
  }
}

/// A gradient hero panel — the top of the login, shift and money screens.
class GradientPanel extends StatelessWidget {
  const GradientPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = CourierTheme.radius + 4,
    this.gradient = CourierBrand.headerGradient,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Gradient gradient;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: CourierTheme.softShadow(1.6),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: IconTheme.merge(
          data: const IconThemeData(color: Colors.white),
          child: child,
        ),
      ),
    );
  }
}

/// White rounded card with a hairline edge and a soft shadow.
///
/// [accent] draws a coloured edge (2 px) instead of the hairline — used to
/// single out the next stop. [onTap] makes the whole card the tap target.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.onTap,
    this.accent,
    this.color = CourierTheme.surface,
    this.title,
    this.icon,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final Color? accent;
  final Color color;

  /// Optional header line: an icon badge and a title above [child].
  final String? title;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(CourierTheme.radius);
    Widget content = child;
    if (title != null) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (icon != null) ...<Widget>[
                IconBadge(icon: icon!, colour: CourierTheme.brand, size: 36),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  title!,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      );
    }

    return Padding(
      padding: margin,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: accent ?? CourierBrand.line,
            width: accent == null ? 1 : 2.5,
          ),
        ),
        shadowColor: CourierBrand.plum.withValues(alpha: 0.25),
        elevation: 1.5,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: content),
        ),
      ),
    );
  }
}

/// An icon in a tinted circle — the app's small "illustration" unit.
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    required this.colour,
    this.size = 44,
    this.filled = false,
  });

  final IconData icon;
  final Color colour;
  final double size;

  /// Solid [colour] with a white glyph, instead of a tint with a coloured one.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? colour : colour.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: size * 0.56,
        color: filled ? Colors.white : colour,
      ),
    );
  }
}

/// A status pill: a dot or icon, and a short bold label on a tint.
///
/// Colour is never the only signal — the label always says it in words — but it
/// is what makes a list scannable at speed.
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.text,
    required this.colour,
    this.icon,
    this.filled = false,
  });

  final String text;
  final Color colour;
  final IconData? icon;

  /// Solid [colour] with white text, for the one status that must shout.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : colour;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: filled ? colour : colour.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(40),
        border: filled
            ? null
            : Border.all(color: colour.withValues(alpha: 0.45), width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null)
            Icon(icon, size: 18, color: fg)
          else
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: fg,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tinted message block: warnings, errors, explanations.
///
/// Replaces the half-dozen hand-rolled bordered containers the screens used to
/// carry. Text is drawn in [tone] at weight 700, which keeps every semantic
/// colour above 4.5:1 on its own 10 % tint.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.tone,
    required this.text,
    this.icon,
    this.title,
    this.action,
    this.textColour,
  });

  final Color tone;
  final String text;
  final IconData? icon;
  final String? title;

  /// A button or link under the text.
  final Widget? action;

  /// Body text colour, when [tone] would be too loud for a long paragraph.
  final Color? textColour;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(CourierTheme.radius - 2),
        border: Border.all(color: tone.withValues(alpha: 0.55), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              IconBadge(
                icon: icon ?? Icons.info_outline,
                colour: tone,
                size: 38,
                filled: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (title != null) ...<Widget>[
                        Text(
                          title!,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: tone,
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      Text(
                        text,
                        style: TextStyle(
                          fontSize: title == null ? 17 : 16,
                          fontWeight:
                              title == null ? FontWeight.w700 : FontWeight.w400,
                          color: textColour ??
                              (title == null ? tone : CourierTheme.ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (action != null) ...<Widget>[
            const SizedBox(height: 12),
            action!,
          ],
        ],
      ),
    );
  }
}

/// A label above a big figure, for the money and summary cards.
class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.colour = CourierTheme.ink,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        if (icon != null) ...<Widget>[
          IconBadge(icon: icon!, colour: colour == CourierTheme.ink
              ? CourierTheme.brand
              : colour, size: 42),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 2),
              Text(
                value,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: colour,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A grey placeholder block for skeleton loaders.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 8,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: CourierBrand.line,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Placeholder cards shaped like the run sheet, gently pulsing.
///
/// One shared opacity animation for the whole list (not one per box) — that is
/// a single cheap layer on an entry-level GPU. Respects the platform's
/// reduce-motion setting by standing still.
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.count = 4});

  final int count;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: 0.45,
    upperBound: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _controller.value = 1;
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _controller,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        itemCount: widget.count,
        itemBuilder: (_, _) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: SectionCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SkeletonBox(width: 44, height: 44, radius: 22),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SkeletonBox(width: 180, height: 20),
                      SizedBox(height: 10),
                      SkeletonBox(width: 90, height: 14),
                      SizedBox(height: 12),
                      SkeletonBox(height: 14),
                      SizedBox(height: 14),
                      SkeletonBox(width: 120, height: 26, radius: 13),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
