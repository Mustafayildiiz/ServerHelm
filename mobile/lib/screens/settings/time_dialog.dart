import 'package:flutter/cupertino.dart'
    show
        CupertinoDatePicker,
        CupertinoDatePickerMode,
        CupertinoTextThemeData,
        CupertinoTheme,
        CupertinoThemeData;
import 'package:flutter/widgets.dart';

import '../../core/strings.dart';
import '../../core/theme/theme.dart';
import '../../widgets/widgets.dart';

/// Asks for a time of day with two wheels. [time] and the result are `HH:mm`; `null`
/// after "Vazgeç".
Future<String?> showTimeDialog(
  BuildContext context, {
  required String title,
  required String time,
}) async {
  final start = DateTime(2000).add(
    Duration(
      hours: int.parse(time.substring(0, 2)),
      minutes: int.parse(time.substring(3, 5)),
    ),
  );
  var chosen = start;
  final confirmed = await showGlassDialog(
    context,
    title: title,
    confirmLabel: Strings.apply,
    danger: false,
    content: _TimeWheels(start: start, onChanged: (time) => chosen = time),
  );
  if (!confirmed) return null;
  String two(int number) => '$number'.padLeft(2, '0');
  return '${two(chosen.hour)}:${two(chosen.minute)}';
}

class _TimeWheels extends StatelessWidget {
  const _TimeWheels({required this.start, required this.onChanged});

  final DateTime start;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AppSizes.timeWheel,
    child: CupertinoTheme(
      data: CupertinoThemeData(
        textTheme: CupertinoTextThemeData(
          dateTimePickerTextStyle: AppText.title.tabular.copyWith(
            color: context.colors.textPrimary,
          ),
        ),
      ),
      // The rows of the wheel have a fixed height.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: CupertinoDatePicker(
          mode: CupertinoDatePickerMode.time,
          use24hFormat: true,
          initialDateTime: start,
          onDateTimeChanged: onChanged,
        ),
      ),
    ),
  );
}
