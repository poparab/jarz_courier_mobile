import 'package:flutter/material.dart';

import 'courier_theme.dart';

/// A full-width, thumb-sized primary action.
///
/// Exists so no screen has to remember the sizing rules, and so the busy state is
/// consistent: while [busy] is true the button is disabled but keeps its full
/// height, which stops the layout jumping under a thumb that is still coming
/// down.
///
/// The icon sits in a lighter disc at the leading edge so the action is
/// recognisable by shape before the label is read; a soft shadow in the
/// button's own colour lifts it off the page without a heavy elevation.
class BigActionButton extends StatelessWidget {
  const BigActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final effectiveOnPressed = busy ? null : onPressed;
    final fill = color ?? CourierTheme.brand;
    final enabled = effectiveOnPressed != null;

    return Container(
      height: CourierTheme.primaryActionHeight,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(CourierTheme.radius),
        boxShadow: enabled
            ? <BoxShadow>[
                BoxShadow(
                  color: fill.withValues(alpha: 0.30),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: ElevatedButton(
        onPressed: effectiveOnPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: fill,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        child: busy
            ? const SizedBox(
                height: 30,
                width: 30,
                child: CircularProgressIndicator(
                  strokeWidth: 3.5,
                  color: Colors.white,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (icon != null) ...<Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: enabled
                            ? Colors.white.withValues(alpha: 0.20)
                            : CourierTheme.border.withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 28),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(height: 1.15),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// A square icon+label action for the row of one-tap contact actions
/// (call / WhatsApp / navigate). Big enough to hit while wearing gloves.
class SquareAction extends StatelessWidget {
  const SquareAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = CourierTheme.brand,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = enabled ? color : CourierTheme.inkSoft;
    final radius = BorderRadius.circular(CourierTheme.radius);

    return Expanded(
      child: Semantics(
        button: true,
        enabled: enabled,
        label: label,
        child: Material(
          color: enabled ? CourierTheme.surface : CourierTheme.surfaceMuted,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: effectiveColor.withValues(alpha: enabled ? 0.55 : 0.3),
              width: 1.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            child: Container(
              constraints: const BoxConstraints(minHeight: 96),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: enabled
                          ? effectiveColor
                          : effectiveColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      size: 26,
                      color: enabled ? Colors.white : effectiveColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: enabled ? CourierTheme.ink : effectiveColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
