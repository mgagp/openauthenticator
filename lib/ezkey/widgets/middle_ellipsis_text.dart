import 'package:material_ui/material_ui.dart';

/// Shows [text] on one line and, when it does not fit, cuts its middle rather than its end: the end of a
/// server host (`…ngrok-free.dev`) is what identifies it (#170).
///
/// [prefix] is kept whole in front of [text], so only [text] gets cut.
class EzkeyMiddleEllipsisText extends StatelessWidget {
  /// The ellipsis put in place of the cut middle.
  static const String ellipsis = '…';

  /// The text to cut in the middle if needed.
  final String text;

  /// A text kept whole in front of [text].
  final String prefix;

  /// The text style, merged with the ambient [DefaultTextStyle].
  final TextStyle? style;

  /// Creates a new middle ellipsis text instance.
  const EzkeyMiddleEllipsisText(
    this.text, {
    super.key,
    this.prefix = '',
    this.style,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final TextStyle effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
      final TextScaler textScaler = MediaQuery.textScalerOf(context);
      final TextDirection textDirection = Directionality.of(context);
      final String shown = fit(
        text,
        prefix: prefix,
        maxWidth: constraints.maxWidth,
        measure: (value) {
          final TextPainter painter = TextPainter(
            text: TextSpan(text: value, style: effectiveStyle),
            textDirection: textDirection,
            textScaler: textScaler,
            maxLines: 1,
          )..layout();
          final double width = painter.width;
          painter.dispose();
          return width;
        },
      );
      return Text(
        shown,
        style: style,
        maxLines: 1,
        softWrap: false,
        overflow: .clip,
        semanticsLabel: '$prefix$text',
      );
    },
  );

  /// Returns [prefix] followed by [text], or by [text] with its middle replaced by [ellipsis], keeping as
  /// many characters as fit in [maxWidth] according to [measure]; the end gets two thirds of them.
  @visibleForTesting
  static String fit(
    String text, {
    String prefix = '',
    required double maxWidth,
    required double Function(String value) measure,
  }) {
    final String whole = '$prefix$text';
    if (!maxWidth.isFinite || measure(whole) <= maxWidth) {
      return whole;
    }
    String cut(int kept) {
      final int head = kept ~/ 3;
      return '$prefix${text.substring(0, head)}$ellipsis${text.substring(text.length - (kept - head))}';
    }

    // The most characters of text that still fit, at least none.
    int low = 0;
    int high = text.length - 1;
    while (low < high) {
      final int middle = (low + high + 1) ~/ 2;
      if (measure(cut(middle)) <= maxWidth) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return cut(low);
  }
}
