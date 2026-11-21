import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../tokens/peerlink_tokens.dart';

/// Importance tier for buttons and interactive controls.
enum PeerLinkButtonImportance {
  primary,
  secondary,
  tertiary,
  destructive,
}

/// Sizing scale for interactive controls.
enum PeerLinkControlSize {
  compact,   // 32dp height (Dense toolbars, desktop tables)
  regular,   // 40dp height (Standard forms and dialogs)
  prominent, // 48dp height (Touch-first primary action bars)
}

/// Reusable PeerLink Button Control.
/// Enforces action-oriented labelling, multi-state visual feedback (Normal, Hover,
/// Pressed, Loading, Disabled, Focus), accessible touch targets, and duplicate submission prevention.
class PeerLinkButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final IconData? trailingIcon;
  final VoidCallback? onPressed;
  final PeerLinkButtonImportance importance;
  final PeerLinkControlSize size;
  final bool isLoading;
  final String? tooltip;
  final bool fullWidth;
  final FocusNode? focusNode;

  const PeerLinkButton({
    super.key,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.onPressed,
    this.importance = PeerLinkButtonImportance.primary,
    this.size = PeerLinkControlSize.regular,
    this.isLoading = false,
    this.tooltip,
    this.fullWidth = false,
    this.focusNode,
  });

  @override
  State<PeerLinkButton> createState() => _PeerLinkButtonState();
}

class _PeerLinkButtonState extends State<PeerLinkButton> {
  bool _isHovered = false;
  bool _isFocused = false;

  bool get _isEnabled => widget.onPressed != null && !widget.isLoading;

  double get _height {
    switch (widget.size) {
      case PeerLinkControlSize.compact:
        return PeerLinkTokens.controlHeightCompact;
      case PeerLinkControlSize.prominent:
        return PeerLinkTokens.controlHeightProminent;
      case PeerLinkControlSize.regular:
      default:
        return PeerLinkTokens.controlHeightRegular;
    }
  }

  double get _fontSize {
    switch (widget.size) {
      case PeerLinkControlSize.compact:
        return 12.0;
      case PeerLinkControlSize.prominent:
        return 15.0;
      case PeerLinkControlSize.regular:
      default:
        return 13.5;
    }
  }

  double get _iconSize {
    switch (widget.size) {
      case PeerLinkControlSize.compact:
        return 15.0;
      case PeerLinkControlSize.prominent:
        return 20.0;
      case PeerLinkControlSize.regular:
      default:
        return 17.0;
    }
  }

  EdgeInsets get _padding {
    switch (widget.size) {
      case PeerLinkControlSize.compact:
        return const EdgeInsets.symmetric(horizontal: 10.0);
      case PeerLinkControlSize.prominent:
        return const EdgeInsets.symmetric(horizontal: 20.0);
      case PeerLinkControlSize.regular:
      default:
        return const EdgeInsets.symmetric(horizontal: 14.0);
    }
  }

  Color _getBackgroundColor() {
    if (!_isEnabled) {
      return widget.importance == PeerLinkButtonImportance.tertiary
          ? Colors.transparent
          : const Color(0xFFF1F5F9);
    }

    switch (widget.importance) {
      case PeerLinkButtonImportance.primary:
        return _isHovered ? const Color(0xFF1D4ED8) : const Color(0xFF2563EB);
      case PeerLinkButtonImportance.secondary:
        return _isHovered ? const Color(0xFFE2E8F0) : const Color(0xFFF1F5F9);
      case PeerLinkButtonImportance.tertiary:
        return _isHovered ? const Color(0xFFF1F5F9) : Colors.transparent;
      case PeerLinkButtonImportance.destructive:
        return _isHovered ? const Color(0xFFB91C1C) : const Color(0xFFDC2626);
    }
  }

  Color _getForegroundColor() {
    if (!_isEnabled) return const Color(0xFF94A3B8);

    switch (widget.importance) {
      case PeerLinkButtonImportance.primary:
      case PeerLinkButtonImportance.destructive:
        return Colors.white;
      case PeerLinkButtonImportance.secondary:
      case PeerLinkButtonImportance.tertiary:
        return const Color(0xFF0F172A);
    }
  }

  Border? _getBorder() {
    if (!_isEnabled) {
      return widget.importance == PeerLinkButtonImportance.secondary
          ? Border.all(color: const Color(0xFFE2E8F0), width: 1.0)
          : null;
    }

    if (widget.importance == PeerLinkButtonImportance.secondary) {
      return Border.all(
        color: _isHovered ? const Color(0xFFCBD5E1) : const Color(0xFFE2E8F0),
        width: 1.0,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _getBackgroundColor();
    final fgColor = _getForegroundColor();
    final border = _getBorder();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    Widget content = AnimatedContainer(
      duration: disableAnimations ? Duration.zero : PeerLinkTokens.durationFast,
      curve: PeerLinkTokens.curveStandard,
      height: _height,
      padding: _padding,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: PeerLinkTokens.borderSm,
        border: border,
        boxShadow: _isFocused
            ? [
                BoxShadow(
                  color: PeerLinkTokens.focusRingColor.withValues(alpha: 0.35),
                  spreadRadius: PeerLinkTokens.focusRingWidth,
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.isLoading) ...[
            SizedBox(
              width: _iconSize,
              height: _iconSize,
              child: CircularProgressIndicator(
                strokeWidth: 2.0,
                valueColor: AlwaysStoppedAnimation<Color>(fgColor),
              ),
            ),
            const SizedBox(width: 8),
          ] else if (widget.icon != null) ...[
            Icon(widget.icon, size: _iconSize, color: fgColor),
            const SizedBox(width: 7),
          ],
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: _fontSize,
                fontWeight: widget.importance == PeerLinkButtonImportance.primary ||
                        widget.importance == PeerLinkButtonImportance.destructive
                    ? FontWeight.w700
                    : FontWeight.w600,
                color: fgColor,
                letterSpacing: -0.1,
              ),
            ),
          ),
          if (widget.trailingIcon != null && !widget.isLoading) ...[
            const SizedBox(width: 7),
            Icon(widget.trailingIcon, size: _iconSize, color: fgColor),
          ],
        ],
      ),
    );

    // InkWell and Focus handling
    content = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _isEnabled
            ? () {
                HapticFeedback.lightImpact();
                widget.onPressed?.call();
              }
            : null,
        onHover: (hovered) => setState(() => _isHovered = hovered),
        onFocusChange: (focused) => setState(() => _isFocused = focused),
        focusNode: widget.focusNode,
        borderRadius: PeerLinkTokens.borderSm,
        child: content,
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      content = Tooltip(
        message: widget.tooltip!,
        child: content,
      );
    }

    return Semantics(
      button: true,
      enabled: _isEnabled,
      label: widget.label,
      hint: widget.tooltip,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: PeerLinkTokens.controlHeightCompact,
        ),
        child: widget.fullWidth ? SizedBox(width: double.infinity, child: content) : content,
      ),
    );
  }
}

/// Reusable PeerLink Icon Button Control.
/// Requires an accessible tooltip, supports 4 importance tiers, hover/focus rings, and loading states.
class PeerLinkIconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final PeerLinkButtonImportance importance;
  final PeerLinkControlSize size;
  final bool isLoading;
  final FocusNode? focusNode;

  const PeerLinkIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.importance = PeerLinkButtonImportance.secondary,
    this.size = PeerLinkControlSize.regular,
    this.isLoading = false,
    this.focusNode,
  });

  @override
  State<PeerLinkIconButton> createState() => _PeerLinkIconButtonState();
}

class _PeerLinkIconButtonState extends State<PeerLinkIconButton> {
  bool _isHovered = false;
  bool _isFocused = false;

  bool get _isEnabled => widget.onPressed != null && !widget.isLoading;

  double get _dimension {
    switch (widget.size) {
      case PeerLinkControlSize.compact:
        return PeerLinkTokens.controlHeightCompact;
      case PeerLinkControlSize.prominent:
        return PeerLinkTokens.controlHeightProminent;
      case PeerLinkControlSize.regular:
      default:
        return PeerLinkTokens.controlHeightRegular;
    }
  }

  double get _iconSize {
    switch (widget.size) {
      case PeerLinkControlSize.compact:
        return 16.0;
      case PeerLinkControlSize.prominent:
        return 22.0;
      case PeerLinkControlSize.regular:
      default:
        return 19.0;
    }
  }

  Color _getBackgroundColor() {
    if (!_isEnabled) {
      return widget.importance == PeerLinkButtonImportance.tertiary
          ? Colors.transparent
          : const Color(0xFFF1F5F9);
    }

    switch (widget.importance) {
      case PeerLinkButtonImportance.primary:
        return _isHovered ? const Color(0xFF1D4ED8) : const Color(0xFF2563EB);
      case PeerLinkButtonImportance.secondary:
        return _isHovered ? const Color(0xFFE2E8F0) : const Color(0xFFF8FAFC);
      case PeerLinkButtonImportance.tertiary:
        return _isHovered ? const Color(0xFFF1F5F9) : Colors.transparent;
      case PeerLinkButtonImportance.destructive:
        return _isHovered ? const Color(0xFFB91C1C) : const Color(0xFFDC2626);
    }
  }

  Color _getForegroundColor() {
    if (!_isEnabled) return const Color(0xFF94A3B8);

    switch (widget.importance) {
      case PeerLinkButtonImportance.primary:
      case PeerLinkButtonImportance.destructive:
        return Colors.white;
      case PeerLinkButtonImportance.secondary:
        return const Color(0xFF334155);
      case PeerLinkButtonImportance.tertiary:
        return const Color(0xFF475569);
    }
  }

  Border? _getBorder() {
    if (!_isEnabled) return null;
    if (widget.importance == PeerLinkButtonImportance.secondary) {
      return Border.all(
        color: _isHovered ? const Color(0xFFCBD5E1) : const Color(0xFFE2E8F0),
        width: 1.0,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final dim = _dimension;
    final bgColor = _getBackgroundColor();
    final fgColor = _getForegroundColor();
    final border = _getBorder();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    Widget content = AnimatedContainer(
      duration: disableAnimations ? Duration.zero : PeerLinkTokens.durationFast,
      curve: PeerLinkTokens.curveStandard,
      width: dim,
      height: dim,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: PeerLinkTokens.borderSm,
        border: border,
        boxShadow: _isFocused
            ? [
                BoxShadow(
                  color: PeerLinkTokens.focusRingColor.withValues(alpha: 0.35),
                  spreadRadius: PeerLinkTokens.focusRingWidth,
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: Center(
        child: widget.isLoading
            ? SizedBox(
                width: _iconSize,
                height: _iconSize,
                child: CircularProgressIndicator(
                  strokeWidth: 2.0,
                  valueColor: AlwaysStoppedAnimation<Color>(fgColor),
                ),
              )
            : Icon(widget.icon, size: _iconSize, color: fgColor),
      ),
    );

    content = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _isEnabled
            ? () {
                HapticFeedback.lightImpact();
                widget.onPressed?.call();
              }
            : null,
        onHover: (hovered) => setState(() => _isHovered = hovered),
        onFocusChange: (focused) => setState(() => _isFocused = focused),
        focusNode: widget.focusNode,
        borderRadius: PeerLinkTokens.borderSm,
        child: content,
      ),
    );

    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        enabled: _isEnabled,
        label: widget.tooltip,
        child: content,
      ),
    );
  }
}

/// Reusable Segmented Control adhering to Fluent 2 / Material 3 conventions.
class PeerLinkSegmentedControl<T> extends StatelessWidget {
  final List<T> values;
  final List<String> labels;
  final List<IconData>? icons;
  final T selectedValue;
  final ValueChanged<T> onValueChanged;
  final PeerLinkControlSize size;

  const PeerLinkSegmentedControl({
    super.key,
    required this.values,
    required this.labels,
    this.icons,
    required this.selectedValue,
    required this.onValueChanged,
    this.size = PeerLinkControlSize.regular,
  }) : assert(values.length == labels.length);

  @override
  Widget build(BuildContext context) {
    final height = size == PeerLinkControlSize.compact ? 32.0 : 38.0;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return Container(
      height: height,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: PeerLinkTokens.borderSm,
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(values.length, (index) {
          final val = values[index];
          final isSelected = val == selectedValue;
          final icon = icons != null && index < icons!.length ? icons![index] : null;

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1.5),
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                onValueChanged(val);
              },
              borderRadius: BorderRadius.circular(6),
              child: AnimatedContainer(
                duration: disableAnimations ? Duration.zero : PeerLinkTokens.durationFast,
                curve: PeerLinkTokens.curveStandard,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(
                        icon,
                        size: 14,
                        color: isSelected ? const Color(0xFF2563EB) : const Color(0xFF64748B),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      labels[index],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Accessible Reusable Confirmation Dialog for Destructive and High-Impact Operations.
class PeerLinkConfirmationDialog extends StatelessWidget {
  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool isDestructive;
  final IconData? icon;

  const PeerLinkConfirmationDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.cancelLabel = 'Cancel',
    this.isDestructive = true,
    this.icon,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    String cancelLabel = 'Cancel',
    bool isDestructive = true,
    IconData? icon,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PeerLinkConfirmationDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        isDestructive: isDestructive,
        icon: icon,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: PeerLinkTokens.borderMd,
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      title: Row(
        children: [
          if (icon != null || isDestructive) ...[
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isDestructive
                    ? PeerLinkTokens.errorRedBg
                    : PeerLinkTokens.infoBlueBg,
                borderRadius: PeerLinkTokens.borderSm,
                border: Border.all(
                  color: isDestructive
                      ? PeerLinkTokens.errorRedBorder
                      : PeerLinkTokens.infoBlueBorder,
                ),
              ),
              child: Icon(
                icon ?? (isDestructive ? Icons.warning_amber_rounded : Icons.info_outline_rounded),
                size: 20,
                color: isDestructive ? PeerLinkTokens.errorRed : PeerLinkTokens.infoBlue,
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: const TextStyle(
          fontSize: 13.5,
          color: Color(0xFF475569),
          height: 1.45,
        ),
      ),
      actions: [
        PeerLinkButton(
          label: cancelLabel,
          importance: PeerLinkButtonImportance.secondary,
          size: PeerLinkControlSize.regular,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        PeerLinkButton(
          label: confirmLabel,
          importance: isDestructive
              ? PeerLinkButtonImportance.destructive
              : PeerLinkButtonImportance.primary,
          size: PeerLinkControlSize.regular,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}

/// Unified Feedback Notification (Accessible Toast/Snackbar).
class PeerLinkActionFeedback {
  static void showSuccess(
    BuildContext context, {
    required String message,
    String? locationText,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _show(
      context,
      message: message,
      locationText: locationText,
      icon: Icons.check_circle_rounded,
      iconColor: PeerLinkTokens.successGreen,
      bgColor: Colors.white,
      borderColor: PeerLinkTokens.successGreenBorder,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void showError(
    BuildContext context, {
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _show(
      context,
      message: message,
      icon: Icons.error_rounded,
      iconColor: PeerLinkTokens.errorRed,
      bgColor: Colors.white,
      borderColor: PeerLinkTokens.errorRedBorder,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void _show(
    BuildContext context, {
    required String message,
    String? locationText,
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required Color borderColor,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        padding: EdgeInsets.zero,
        content: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: PeerLinkTokens.borderMd,
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    if (locationText != null && locationText.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        locationText,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(width: 8),
                PeerLinkButton(
                  label: actionLabel,
                  importance: PeerLinkButtonImportance.tertiary,
                  size: PeerLinkControlSize.compact,
                  onPressed: () {
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    onAction();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Standard empty state container for any screen or list.
class PeerLinkEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? iconColor;

  const PeerLinkEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: (iconColor ?? const Color(0xFF64748B)).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 42, color: iconColor ?? const Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF64748B),
                height: 1.4,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              PeerLinkButton(
                label: actionLabel!,
                importance: PeerLinkButtonImportance.primary,
                size: PeerLinkControlSize.regular,
                onPressed: onAction,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Standard error state container with retry recovery.
class PeerLinkErrorState extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  const PeerLinkErrorState({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
    this.retryLabel = 'Try Again',
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: PeerLinkTokens.errorRed.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.error_outline_rounded, size: 42, color: PeerLinkTokens.errorRed),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF64748B),
                height: 1.4,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              PeerLinkButton(
                label: retryLabel,
                icon: Icons.refresh_rounded,
                importance: PeerLinkButtonImportance.secondary,
                size: PeerLinkControlSize.regular,
                onPressed: onRetry,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
