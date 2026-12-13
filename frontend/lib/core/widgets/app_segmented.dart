import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'focus_ring.dart';
import 'motion/sliding_indicator.dart';

class AppSegment<T> {
  const AppSegment({required this.value, required this.label, this.key});

  final T value;
  final String label;
  final Key? key;
}

/// The segmented control of `docs/design/00-design-system.md` §6: a `field`
/// well with a 1 px `controlBorder` border, radius 6, padding 2, gap 2; each
/// segment padding 2 10, radius 4, 13 `textSecondary`; the selected one on
/// `hover`, in `text` 500.
///
/// The `hover` ground is one thumb behind the segments, which slides to the
/// new selection over `move` while the labels change state at once (`00`
/// §13).
///
/// For two or three fixed options where one is always selected; a chip would
/// read as a filter the user can clear.
class AppSegmented<T> extends StatelessWidget {
  const AppSegmented({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.expand = false,
    this.height,
  });

  final List<AppSegment<T>> segments;
  final T value;

  /// `null` disables the control.
  final ValueChanged<T>? onChanged;

  /// Shares the width it is given between the segments instead of sizing
  /// each to its label.
  final bool expand;

  /// Pins the whole control to this height, the label centred in each
  /// segment. The title bar passes [AppSizes.button] so the control matches
  /// its other 28 px contextual controls (`00` §5): its 48 px height would
  /// otherwise stretch the segments. `null` sizes the control to its labels.
  final double? height;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    final selected = segments.indexWhere((s) => s.value == value);
    final children = <Widget>[
      for (var i = 0; i < segments.length; i++) ...[
        if (i > 0) const SizedBox(width: AppSpacing.xxs),
        _wrap(
          SlidingIndicatorSlot(
            index: i,
            child: _Segment(
              key: segments[i].key,
              label: segments[i].label,
              selected: i == selected,
              compact: height != null,
              onTap: onChanged == null
                  ? null
                  : () => onChanged(segments[i].value),
            ),
          ),
        ),
      ],
    ];

    final control = Opacity(
      opacity: onChanged == null ? 0.45 : 1,
      child: Container(
        height: height,
        padding: const EdgeInsets.all(AppSpacing.xxs),
        decoration: BoxDecoration(
          color: context.colors.field,
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(color: context.colors.controlBorder),
        ),
        child: SlidingIndicator(
          selected: selected < 0 ? null : selected,
          decoration: BoxDecoration(
            color: context.colors.hover,
            borderRadius: BorderRadius.circular(AppRadii.item),
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            children: children,
          ),
        ),
      ),
    );
    // A stretching parent (a form field's column) would otherwise widen the
    // well past its segments.
    return expand
        ? control
        : Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            heightFactor: 1,
            child: control,
          );
  }

  /// Sized to its label, but shrinking (and ellipsizing) when the control is
  /// given less room than its labels ask for.
  Widget _wrap(Widget segment) =>
      expand ? Expanded(child: segment) : Flexible(child: segment);
}

class _Segment extends StatefulWidget {
  const _Segment({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.compact,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// The control's height is fixed: the segment fills it and drops its
  /// vertical padding, so the label stays centred without overflowing.
  final bool compact;

  @override
  State<_Segment> createState() => _SegmentState();
}

class _SegmentState extends State<_Segment> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = widget.onTap != null;

    return Semantics(
      button: true,
      selected: widget.selected,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          // The ground is the control's sliding thumb; the label changes
          // state at once (`00` §13).
          child: FocusRing(
            focused: _focused,
            radius: AppRadii.item,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: AppSpacing.sm + AppSpacing.xxs,
                vertical: widget.compact ? 0 : AppSpacing.xxs,
              ),
              // widthFactor 1: the segment hugs its label instead of filling
              // the width its Flexible offers (an Expanded still fills).
              child: Center(
                widthFactor: 1,
                // The hidden 500-weight copy reserves the selected width, so
                // the control keeps its size whichever segment is selected.
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // A RichText rather than a Text, so the ghost is not a
                    // second copy of the label to `find.text`.
                    ExcludeSemantics(
                      child: Visibility.maintain(
                        visible: false,
                        child: RichText(
                          maxLines: 1,
                          textScaler: MediaQuery.textScalerOf(context),
                          text: TextSpan(
                            text: widget.label,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                    ),
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: widget.selected
                            ? colors.text
                            : colors.textSecondary,
                        fontWeight: widget.selected
                            ? FontWeight.w500
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
