import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../motion.dart';

/// A number whose digits roll like a mechanical counter: each digit is a strip of 0 to 9 that
/// turns to its new place, the columns one after another from the right, and a digit that does
/// not change stays still. It keeps every digit the same width, as [LockedNumber] does, so the
/// number never jumps sideways while it moves.
///
/// Used where a number answers the finger (the rulers in Getting Started) and for the goal's
/// one reveal. No bounce, as the rest of the app's motion.
class RollingNumber extends StatelessWidget {
  const RollingNumber(this.text, {super.key, required this.style, this.stagger = const Duration(milliseconds: 35)});

  final String text;
  final TextStyle style;

  /// The wait between one column and the next.
  final Duration stagger;

  static final _digit = RegExp(r'[0-9]');

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize ?? 15;
    final chars = text.characters.toList();
    final reduced = MiqdarMotion.reduced(context);
    // Columns are named from the right, so the units stay the units when the number grows.
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: ui.TextDirection.ltr,
        children: [
          for (var i = 0; i < chars.length; i++)
            SizedBox(
              key: ValueKey(chars.length - i),
              width: (_digit.hasMatch(chars[i]) ? 0.66 : 0.34) * size,
              child: _digit.hasMatch(chars[i])
                  ? _RollingDigit(
                      digit: int.parse(chars[i]),
                      style: style.copyWith(letterSpacing: 0),
                      delay: reduced ? Duration.zero : stagger * (chars.length - 1 - i),
                      animate: !reduced,
                    )
                  : Text(chars[i],
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                      style: style.copyWith(letterSpacing: 0)),
            ),
        ],
      ),
    );
  }
}

class _RollingDigit extends StatefulWidget {
  const _RollingDigit({required this.digit, required this.style, required this.delay, required this.animate});

  final int digit;
  final TextStyle style;
  final Duration delay;
  final bool animate;

  @override
  State<_RollingDigit> createState() => _RollingDigitState();
}

class _RollingDigitState extends State<_RollingDigit> with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  /// Where the strip rests, as a digit; it may pass 9 on its way round to 0.
  double _from = 0;
  double _to = 0;
  late double _position = widget.digit.toDouble();
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _from = _to = _position;
    _turn.addListener(() {
      setState(() => _position = _from + (_to - _from) * MiqdarMotion.settle.transform(_turn.value));
    });
  }

  @override
  void didUpdateWidget(_RollingDigit old) {
    super.didUpdateWidget(old);
    if (old.digit == widget.digit) return;
    final now = _position % 10;
    var target = widget.digit.toDouble();
    // The shorter way round, like a real counter wheel: 9 to 0 rolls on, not back through 8.
    if ((target - now).abs() > 5) target += target < now ? 10 : -10;
    if (!widget.animate) {
      _turn.stop();
      setState(() => _position = widget.digit.toDouble());
      return;
    }
    _from = now;
    _to = target;
    _turn.stop();
    _wait?.cancel();
    if (widget.delay == Duration.zero) {
      _turn.forward(from: 0);
    } else {
      _wait = Timer(widget.delay, () => _turn.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lineHeight = (widget.style.fontSize ?? 15) * (widget.style.height ?? 1.2);
    final base = _position.floor();
    final offset = _position - base;
    Text digit(int n) =>
        Text('${n % 10}', textAlign: TextAlign.center, maxLines: 1, softWrap: false, style: widget.style);

    return SizedBox(
      height: lineHeight,
      child: ClipRect(
        child: ShaderMask(
          // Soft edges at the top and bottom, where the digits come and go.
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
            stops: [0, 0.1, 0.9, 1],
          ).createShader(rect),
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            // Higher digits sit below, as on a counter wheel: counting up, the strip moves up.
            Positioned(left: 0, right: 0, top: -offset * lineHeight, height: lineHeight, child: digit(base)),
            Positioned(left: 0, right: 0, top: (1 - offset) * lineHeight, height: lineHeight, child: digit(base + 1)),
          ]),
        ),
      ),
    );
  }
}
