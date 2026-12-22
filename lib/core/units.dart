import '../data/models.dart';

/// Conversions between metric and US customary amounts, plus oven
/// temperature handling for recipe step text.
///
/// Every conversion returns null when no reviewed density or equivalent
/// exists. The app never guesses one.
class UnitConverter {
  const UnitConverter._();

  static const double gramsPerOunce = 28.349523125;
  static const double gramsPerPound = 453.59237;
  static const double mlPerUsCup = 236.5882365;
  static const double mlPerUsTablespoon = 14.7867648;
  static const double mlPerUsTeaspoon = 4.92892159;

  /// Grams for [ri], using the ingredient density or a reviewed count
  /// equivalent. Null when the unit cannot be converted to mass.
  static double? gramsFor(RecipeIngredient ri, Ingredient ingredient) {
    return convertQuantity(
      ri.quantity,
      ri.unit,
      QuantityUnit.gram,
      ingredient: ingredient,
    );
  }

  /// The amount in its dimension base: grams for mass, millilitres for
  /// volume. Count units return null because they have no base amount.
  static double? baseQuantity(
    double value,
    QuantityUnit unit,
    Ingredient ingredient,
  ) {
    if (unit.dimension == UnitDimension.count) {
      final converted = convertQuantity(
        value,
        unit,
        ingredient.canonicalUnit,
        ingredient: ingredient,
      );
      if (converted == null) return null;
      return switch (ingredient.canonicalUnit.dimension) {
        UnitDimension.mass => converted * ingredient.canonicalUnit.toBase,
        UnitDimension.volume => converted * ingredient.canonicalUnit.toBase,
        UnitDimension.count => null,
      };
    }
    return value * unit.toBase;
  }

  /// A US customary display amount: ounces or pounds for mass, cups,
  /// tablespoons or teaspoons for volume. Count units are unchanged.
  static ({double value, String label})? toUs(
    double value,
    QuantityUnit unit,
    Ingredient? ingredient,
  ) {
    if (unit.dimension == UnitDimension.count) {
      return (value: value, label: unit.symbol);
    }
    final base = _baseFor(value, unit, ingredient);
    if (base == null) return null;
    if (unit.dimension == UnitDimension.mass) {
      if (base >= gramsPerPound * 1.1) {
        return (value: base / gramsPerPound, label: 'lb');
      }
      return (value: base / gramsPerOunce, label: 'oz');
    }
    if (base >= mlPerUsCup * 0.95) {
      return (value: base / mlPerUsCup, label: 'cups');
    }
    if (base >= mlPerUsTablespoon * 0.95) {
      return (value: base / mlPerUsTablespoon, label: 'tbsp');
    }
    return (value: base / mlPerUsTeaspoon, label: 'tsp');
  }

  /// A metric display amount: grams or kilograms for mass, millilitres or
  /// litres for volume.
  static ({double value, String label}) toMetric(
    double value,
    QuantityUnit unit,
    Ingredient? ingredient,
  ) {
    if (unit.dimension == UnitDimension.count) {
      return (value: value, label: unit.symbol);
    }
    final base = _baseFor(value, unit, ingredient) ?? value * unit.toBase;
    if (unit.dimension == UnitDimension.mass) {
      return base >= 1000
          ? (value: base / 1000, label: 'kg')
          : (value: base, label: 'g');
    }
    return base >= 1000
        ? (value: base / 1000, label: 'L')
        : (value: base, label: 'ml');
  }

  /// A readable quantity in the chosen system.
  static String formatForSystem(
    double value,
    QuantityUnit unit,
    Ingredient? ingredient,
    UnitSystem system,
  ) {
    final converted = system == UnitSystem.us
        ? toUs(value, unit, ingredient)
        : toMetric(value, unit, ingredient);
    if (converted == null) return formatQuantity(value, unit);
    return '${formatNumber(converted.value)} ${converted.label}';
  }

  /// Convert Celsius and Fahrenheit mentions in [text] to [system].
  /// Other text, including plain numbers, is unchanged.
  static String convertTemperatures(String text, UnitSystem system) {
    final pattern = RegExp(r'(\d{2,3})(\s*)°\s*([CF])\b|(\d{2,3})\s*([CF])\b');
    return text.replaceAllMapped(pattern, (match) {
      final raw = match.group(1) ?? match.group(4);
      final unit = (match.group(3) ?? match.group(5))?.toUpperCase();
      final value = double.tryParse(raw ?? '');
      if (value == null || unit == null) return match.group(0)!;
      if (unit == 'C' && system == UnitSystem.us) {
        return '${_roundTemp(value * 9 / 5 + 32)} °F';
      }
      if (unit == 'F' && system == UnitSystem.metric) {
        return '${_roundTemp((value - 32) * 5 / 9)} °C';
      }
      return match.group(0)!;
    });
  }

  /// The oven temperature for display, rounded to the nearest 5 degrees.
  static int ovenTemperature(int celsius, UnitSystem system) {
    if (system == UnitSystem.metric) return celsius;
    return _roundTemp(celsius * 9 / 5 + 32);
  }

  static double? _baseFor(
    double value,
    QuantityUnit unit,
    Ingredient? ingredient,
  ) {
    if (unit.dimension == UnitDimension.count) {
      if (ingredient == null) return null;
      final converted = convertQuantity(
        value,
        unit,
        ingredient.canonicalUnit,
        ingredient: ingredient,
      );
      if (converted == null) return null;
      if (ingredient.canonicalUnit.dimension == UnitDimension.count) {
        return null;
      }
      return converted * ingredient.canonicalUnit.toBase;
    }
    return value * unit.toBase;
  }

  static int _roundTemp(double value) => (value / 5).round() * 5;
}
