import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverhelm/widgets/sliding_mark.dart';

/// Where the mark of the choice at [choice] is.
MarkEdges markIn(WidgetTester tester, Finder choice) => tester
    .widgetList<CustomPaint>(
      find.descendant(of: choice, matching: find.byType(CustomPaint)),
    )
    .map((paint) => paint.painter)
    .whereType<MarkPainter>()
    .single
    .mark;
