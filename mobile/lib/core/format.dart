/// Value formats of docs/18. Unknown values are shown as `-`.
library;

const noValue = '-';

/// Whole percentage with a leading sign: `%34`.
String formatPercent(num? value) =>
    value == null ? noValue : '%${value.round()}';
