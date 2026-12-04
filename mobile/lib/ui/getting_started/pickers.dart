import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../motion.dart';

/// A measuring tape the finger drags under a fixed needle, for height and body weight. It snaps
/// to [step], clicks under the finger, and reads as an adjustable control to VoiceOver.
///
/// Horizontal rulers follow the reading direction, so in Arabic the numbers grow to the left.
/// Vertical rulers grow upwards, like a person's height.
class MeasureRuler extends StatefulWidget {
  const MeasureRuler({
    super.key,
    required this.min,
    required this.max,
    required this.step,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    required this.format,
    this.axis = Axis.horizontal,
    this.spacing = 9,
    this.majorEvery = 10,
    this.labelEvery = 50,
    this.marker,
    this.markerLabel,
  });

  final double min;
  final double max;
  final double step;
  final double value;
  final ValueChanged<double> onChanged;
  final String semanticLabel;

  /// How a value reads, with its unit; for VoiceOver and the tick labels' neighbours.
  final String Function(double value) format;
  final Axis axis;

  /// Pixels between two ticks.
  final double spacing;

  /// Every how many ticks a long tick falls; the click under the finger comes on these when
  /// ticks sit close together.
  final int majorEvery;

  /// Every how many ticks a number is written.
  final int labelEvery;

  /// A value to mark on the tape, such as the current weight on the target ruler.
  final double? marker;
  final String? markerLabel;

  @override
  State<MeasureRuler> createState() => _MeasureRulerState();
}

class _MeasureRulerState extends State<MeasureRuler> {
  late int _index = _indexOf(widget.value);
  late final ScrollController _scroll = ScrollController(initialScrollOffset: _index * widget.spacing);
  bool _touching = false;

  int get _count => ((widget.max - widget.min) / widget.step).round();
  int _indexOf(double value) => ((value - widget.min) / widget.step).round().clamp(0, _count);
  double _valueOf(int index) => double.parse((widget.min + index * widget.step).toStringAsFixed(4));

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(MeasureRuler old) {
    super.didUpdateWidget(old);
    final wanted = _indexOf(widget.value);
    if (wanted != _index && !_touching) {
      _index = wanted;
      if (_scroll.hasClients) {
        _scroll.animateTo(wanted * widget.spacing, duration: MiqdarMotion.page, curve: MiqdarMotion.settle);
      }
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final next = (_scroll.offset / widget.spacing).round().clamp(0, _count);
    if (next == _index) return;
    final crossed = widget.spacing >= 10 || next ~/ widget.majorEvery != _index ~/ widget.majorEvery;
    _index = next;
    if (crossed) HapticFeedback.selectionClick();
    widget.onChanged(_valueOf(next));
  }

  void _nudge(int ticks) {
    final next = (_index + ticks).clamp(0, _count);
    _scroll.animateTo(next * widget.spacing, duration: MiqdarMotion.quick, curve: MiqdarMotion.settle);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mq;
    final horizontal = widget.axis == Axis.horizontal;
    final semanticStep = widget.spacing >= 10 ? 1 : widget.majorEvery;
    final markerIndex = widget.marker == null ? null : _indexOf(widget.marker!);

    return Semantics(
      slider: true,
      label: widget.semanticLabel,
      value: widget.format(_valueOf(_index)),
      increasedValue: widget.format(_valueOf((_index + semanticStep).clamp(0, _count))),
      decreasedValue: widget.format(_valueOf((_index - semanticStep).clamp(0, _count))),
      onIncrease: () => _nudge(semanticStep),
      onDecrease: () => _nudge(-semanticStep),
      child: ExcludeSemantics(
        child: LayoutBuilder(builder: (context, box) {
          final length = horizontal ? box.maxWidth : box.maxHeight;
          final edge = math.max(0.0, length / 2 - widget.spacing / 2);
          final tape = NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is ScrollStartNotification && n.dragDetails != null) _touching = true;
              if (n is ScrollEndNotification) _touching = false;
              return false;
            },
            child: ListView.builder(
              controller: _scroll,
              scrollDirection: widget.axis,
              reverse: !horizontal,
              physics: _SnapPhysics(extent: widget.spacing),
              padding: horizontal ? EdgeInsets.symmetric(horizontal: edge) : EdgeInsets.symmetric(vertical: edge),
              itemExtent: widget.spacing,
              itemCount: _count + 1,
              itemBuilder: (context, i) {
                // Ticks follow the value, not the position, so a ruler starting at 76.1 still
                // writes 77, 78 and so on.
                final at = (widget.min / widget.step).round() + i;
                final kind = at % widget.labelEvery == 0
                    ? _Tick.labelled
                    : at % widget.majorEvery == 0
                        ? _Tick.major
                        : (widget.majorEvery % 2 == 0 && at % (widget.majorEvery ~/ 2) == 0)
                            ? _Tick.middle
                            : _Tick.minor;
                return CustomPaint(
                  painter: _TickPainter(
                    horizontal: horizontal,
                    kind: kind,
                    label: kind == _Tick.labelled ? _short(_valueOf(i)) : null,
                    marker: i == markerIndex ? widget.markerLabel : null,
                    tick: c.inkMuted,
                    faint: c.border,
                    text: c.inkMuted,
                    markerColor: c.ink,
                  ),
                );
              },
            ),
          );

          // The tape fades out at both ends, so it reads as running on past the screen.
          final faded = ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
              end: horizontal ? Alignment.centerRight : Alignment.bottomCenter,
              colors: const [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
              stops: const [0, 0.22, 0.78, 1],
            ).createShader(rect),
            child: tape,
          );

          return Stack(
            alignment: Alignment.center,
            children: [
              faded,
              // The needle: fixed in the middle, the tape moves under it.
              IgnorePointer(
                child: horizontal
                    ? Align(
                        alignment: Alignment.topCenter,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                              width: 7, height: 7, decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle)),
                          const SizedBox(height: 3),
                          Container(
                              width: 3,
                              height: 44,
                              decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(2))),
                        ]),
                      )
                    : Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                              width: 7, height: 7, decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle)),
                          const SizedBox(width: 4),
                          Container(
                              width: 64,
                              height: 3,
                              decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(2))),
                        ]),
                      ),
              ),
            ],
          );
        }),
      ),
    );
  }

  String _short(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}

enum _Tick { minor, middle, major, labelled }

class _TickPainter extends CustomPainter {
  const _TickPainter({
    required this.horizontal,
    required this.kind,
    required this.label,
    required this.marker,
    required this.tick,
    required this.faint,
    required this.text,
    required this.markerColor,
  });

  final bool horizontal;
  final _Tick kind;
  final String? label;
  final String? marker;
  final Color tick;
  final Color faint;
  final Color text;
  final Color markerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final length =
        switch (kind) { _Tick.minor => 14.0, _Tick.middle => 22.0, _Tick.major => 30.0, _Tick.labelled => 40.0 };
    final paint = Paint()
      ..color = kind == _Tick.minor ? faint : tick
      ..strokeWidth = kind == _Tick.minor ? 1.5 : 2
      ..strokeCap = StrokeCap.round;
    final center = horizontal ? size.width / 2 : size.height / 2;
    if (horizontal) {
      canvas.drawLine(Offset(center, 12), Offset(center, 12 + length), paint);
    } else {
      // Starts beside the needle and grows towards the far side.
      final start = 12.0;
      canvas.drawLine(Offset(start, center), Offset(start + length, center), paint);
    }
    final words = label;
    if (words != null) {
      final tp = TextPainter(
        text: TextSpan(text: words, style: MiqdarType.label.copyWith(color: text)),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      final at =
          horizontal ? Offset(center - tp.width / 2, 12 + 40 + 10) : Offset(12 + 40 + 10, center - tp.height / 2);
      tp.paint(canvas, at);
    }
    final note = marker;
    if (note != null) {
      final dot = Paint()..color = markerColor;
      final tp = TextPainter(
        text: TextSpan(text: note, style: MiqdarType.caption.copyWith(color: markerColor)),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      if (horizontal) {
        canvas.drawCircle(Offset(center, 3), 3, dot);
        tp.paint(canvas, Offset(center - tp.width / 2, 12 + 40 + 30));
      } else {
        canvas.drawCircle(Offset(6, center), 3, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_TickPainter old) =>
      old.kind != kind || old.label != label || old.marker != marker || old.tick != tick || old.text != text;
}

/// Lands exactly on a tick after a fling, the way a tape measure clicks into place.
class _SnapPhysics extends ScrollPhysics {
  const _SnapPhysics({required this.extent, super.parent});

  final double extent;

  @override
  _SnapPhysics applyTo(ScrollPhysics? ancestor) => _SnapPhysics(extent: extent, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final tolerance = toleranceFor(position);
    // A fling carries on for about an eighth of a second's worth of its speed: enough to cross a
    // few kilograms quickly, never the whole tape.
    var target = velocity.abs() < tolerance.velocity ? position.pixels : position.pixels + velocity * 0.12;
    target = ((target / extent).round() * extent).clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((target - position.pixels).abs() < tolerance.distance && velocity.abs() < tolerance.velocity) return null;
    return ScrollSpringSimulation(spring, position.pixels, target, velocity, tolerance: tolerance);
  }
}

/// A wheel of whole numbers, like the iPhone's own pickers. Used for age.
class NumberWheel extends StatefulWidget {
  const NumberWheel({
    super.key,
    required this.min,
    required this.max,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    required this.format,
  });

  final int min;
  final int max;
  final int value;
  final ValueChanged<int> onChanged;
  final String semanticLabel;
  final String Function(int value) format;

  @override
  State<NumberWheel> createState() => _NumberWheelState();
}

class _NumberWheelState extends State<NumberWheel> {
  late final FixedExtentScrollController _wheel = FixedExtentScrollController(initialItem: widget.value - widget.min);

  @override
  void didUpdateWidget(NumberWheel old) {
    super.didUpdateWidget(old);
    final wanted = widget.value - widget.min;
    if (_wheel.hasClients && _wheel.selectedItem != wanted) {
      _wheel.animateToItem(wanted, duration: MiqdarMotion.page, curve: MiqdarMotion.settle);
    }
  }

  @override
  void dispose() {
    _wheel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mq;
    void move(int by) {
      final next = (widget.value + by).clamp(widget.min, widget.max);
      _wheel.animateToItem(next - widget.min, duration: MiqdarMotion.quick, curve: MiqdarMotion.settle);
    }

    return Semantics(
      slider: true,
      label: widget.semanticLabel,
      value: widget.format(widget.value),
      increasedValue: widget.format((widget.value + 1).clamp(widget.min, widget.max)),
      decreasedValue: widget.format((widget.value - 1).clamp(widget.min, widget.max)),
      onIncrease: () => move(1),
      onDecrease: () => move(-1),
      child: ExcludeSemantics(
        child: Stack(
          alignment: Alignment.center,
          children: [
            // The band the chosen number rests in.
            Container(
              height: 64,
              margin: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(999)),
            ),
            ListWheelScrollView.useDelegate(
              controller: _wheel,
              itemExtent: 64,
              diameterRatio: 1.5,
              perspective: 0.004,
              overAndUnderCenterOpacity: 0.32,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (i) {
                HapticFeedback.selectionClick();
                widget.onChanged(widget.min + i);
              },
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: widget.max - widget.min + 1,
                builder: (context, i) => Center(
                  child: Text(
                    '${widget.min + i}',
                    textDirection: ui.TextDirection.ltr,
                    style: MiqdarType.numberLg.copyWith(color: c.ink),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The weekly pace. The track shows the recommended stretch, and the thumb clicks on every step.
class PaceSlider extends StatelessWidget {
  const PaceSlider({
    super.key,
    required this.min,
    required this.max,
    required this.step,
    required this.recommendedLow,
    required this.recommendedHigh,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    required this.format,
  });

  final double min;
  final double max;
  final double step;
  final double recommendedLow;
  final double recommendedHigh;
  final double value;
  final ValueChanged<double> onChanged;
  final String semanticLabel;
  final String Function(double) format;

  double _snap(double v) => double.parse((((v.clamp(min, max) - min) / step).round() * step + min).toStringAsFixed(2));

  @override
  Widget build(BuildContext context) {
    final c = context.mq;
    final rtl = Directionality.of(context) == TextDirection.rtl;

    return Semantics(
      slider: true,
      label: semanticLabel,
      value: format(value),
      increasedValue: format(_snap(value + step)),
      decreasedValue: format(_snap(value - step)),
      onIncrease: () => onChanged(_snap(value + step)),
      onDecrease: () => onChanged(_snap(value - step)),
      child: ExcludeSemantics(
        child: LayoutBuilder(builder: (context, box) {
          const thumb = 30.0;
          final width = box.maxWidth - thumb;
          double fraction(double v) => max == min ? 0 : (v - min) / (max - min);
          double valueAt(double dx) {
            var f = ((dx - thumb / 2) / width).clamp(0.0, 1.0);
            if (rtl) f = 1 - f;
            return _snap(min + f * (max - min));
          }

          void set(double dx) {
            final next = valueAt(dx);
            if ((next - value).abs() > step / 2) {
              HapticFeedback.selectionClick();
              onChanged(next);
            }
          }

          double x(double v) => thumb / 2 + (rtl ? 1 - fraction(v) : fraction(v)) * width;
          final lowX = x(recommendedLow), highX = x(recommendedHigh);

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => set(d.localPosition.dx),
            onHorizontalDragUpdate: (d) => set(d.localPosition.dx),
            child: SizedBox(
              height: 56,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // The whole range.
                  Positioned(
                    left: thumb / 2,
                    right: thumb / 2,
                    top: 25,
                    child: Container(
                        height: 6,
                        decoration: BoxDecoration(color: c.surfaceSunken, borderRadius: BorderRadius.circular(3))),
                  ),
                  // The recommended stretch.
                  Positioned(
                    left: math.min(lowX, highX),
                    width: (highX - lowX).abs(),
                    top: 25,
                    child: Container(
                        height: 6, decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(3))),
                  ),
                  AnimatedPositioned(
                    duration: MiqdarMotion.quick,
                    curve: MiqdarMotion.settle,
                    left: x(value) - thumb / 2,
                    top: 13,
                    child: Container(
                      width: thumb,
                      height: thumb,
                      decoration: BoxDecoration(
                        color: c.bg,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.ink, width: 3),
                        boxShadow: c.floatShadow,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// One answer to a question: an icon, a name and a line that explains it. Chosen, it takes an
/// ink outline and a green tick.
class OptionCard extends StatelessWidget {
  const OptionCard({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.icon,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mq;
    return Semantics(
      button: true,
      selected: selected,
      child: AnimatedContainer(
        duration: MiqdarMotion.quick,
        curve: MiqdarMotion.settle,
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? c.ink : c.surface, width: 2),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(children: [
                  if (icon != null) ...[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: selected ? c.ink : c.surfaceSunken, shape: BoxShape.circle),
                      child: Icon(icon, size: 24, color: selected ? c.bg : c.ink),
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: MiqdarType.titleCard.copyWith(color: c.ink)),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(subtitle!, style: MiqdarType.body.copyWith(color: c.inkMuted, fontSize: 14)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedSwitcher(
                    duration: MiqdarMotion.quick,
                    child: selected
                        ? Container(
                            key: const ValueKey('on'),
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
                            child: Icon(MiqdarIcons.check, size: 16, color: c.onPrimary),
                          )
                        : Container(
                            key: const ValueKey('off'),
                            width: 24,
                            height: 24,
                            decoration:
                                BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.border, width: 2)),
                          ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
