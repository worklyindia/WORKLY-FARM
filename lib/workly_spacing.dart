/// Shared spacing scale for Workly Mart layouts (logical pixels).
/// Use the nearest token for related content and section rhythm; keep
/// component-specific optical offsets and fixed control dimensions explicit.
abstract final class WorklySpace {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x8 = 32;

  static const double related = x2;
  static const double compact = x3;
  static const double component = x4;
  static const double section = x6;
  static const double sectionLarge = x8;
}
