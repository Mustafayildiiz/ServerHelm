import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fails when a text is cut: a line that did not fit, a box that is lower than
/// the text in it, or a line break inside a word. Flutter reports none of them
/// as an overflow error.
///
/// Texts below one of the [except] widgets may end with an ellipsis.
void expectNoCutText(WidgetTester tester, {List<Type> except = const []}) {
  bool isExempt(Element element) {
    var exempt = false;
    element.visitAncestorElements((ancestor) {
      exempt = except.contains(ancestor.widget.runtimeType);
      return !exempt;
    });
    return exempt;
  }

  var checked = 0;
  for (final element in find.byType(RichText).evaluate()) {
    if (isExempt(element)) continue;
    final paragraph = element.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    final needed = paragraph.getMaxIntrinsicHeight(paragraph.size.width);
    expect(paragraph.didExceedMaxLines, isFalse, reason: 'cut: "$text"');
    expect(
      paragraph.size.height,
      greaterThanOrEqualTo(needed - 0.5),
      reason: 'too low: "$text"',
    );
    for (final word in _plainWord.allMatches(text)) {
      final lines = {
        for (final box in paragraph.getBoxesForSelection(
          TextSelection(baseOffset: word.start, extentOffset: word.end),
        ))
          box.top.round(),
      };
      expect(lines, hasLength(1), reason: '"${word[0]}" is split: "$text"');
    }
    // Word by word: the space at the end of a wrapped line hangs outside.
    final widest = RegExp(r'\S+')
        .allMatches(text)
        .expand(
          (word) => paragraph.getBoxesForSelection(
            TextSelection(baseOffset: word.start, extentOffset: word.end),
          ),
        )
        .fold(0.0, (width, box) => box.right > width ? box.right : width);
    expect(
      widest,
      lessThanOrEqualTo(paragraph.size.width + 0.5),
      reason: 'too narrow: "$text"',
    );
    checked++;
  }
  expect(checked, isPositive);
}

/// Words that must stay on one line. Addresses and image names may break.
final _plainWord = RegExp(r'(?<=^|\s)\p{L}+(?=\s|$)', unicode: true);

/// Checks size (48 dp) and label of every tap target on the screen.
Future<void> expectAccessibleTargets(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(_tapTargets));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

final _tapTargets = _TapTargetGuideline(
  size: (androidTapTargetGuideline as MinimumTapTargetGuideline).size,
  link: (androidTapTargetGuideline as MinimumTapTargetGuideline).link,
);

/// Leaves out what is half scrolled away. Flutter means to do that too, but misses it
/// when the scrolling part does not start at the corner of its parent, as in a sheet.
class _TapTargetGuideline extends MinimumTapTargetGuideline {
  const _TapTargetGuideline({required super.size, required super.link});

  @override
  bool shouldSkipNode(SemanticsNode node) {
    if (super.shouldSkipNode(node)) return true;
    // In the coordinates of each ancestor in turn.
    var rect = node.rect;
    for (SemanticsNode? it = node; it != null; it = it.parent) {
      if (it != node &&
          it.flagsCollection.hasImplicitScrolling &&
          (rect.top <= it.rect.top || rect.bottom >= it.rect.bottom)) {
        return true;
      }
      if (it.transform case final transform?) {
        rect = MatrixUtils.transformRect(transform, rect);
      }
    }
    return false;
  }
}
