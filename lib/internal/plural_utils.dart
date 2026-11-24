// CLDR plural-rule evaluation (`ilib.data.plurals`).
//
// Port of iLib `js/lib/PluralUtils.js` (development, post-v15.0.0: the module
// extracted from IString.js plus its plural-rule evaluation fixes, and the
// fallback-path CLDR fixes of iLib PR #516). The rule
// tree is the parsed CLDR form used by iLib: each category maps to a boolean
// expression over the CLDR plural operands, built from nested
// `and`/`or`/`eq`/`neq`/`is`/`isnot`/`inrange`/`within`/`notin`/`mod` nodes.
//
// [PluralFncs] mirrors `PluralUtils._fncs` one-to-one (JS `is` is a Dart
// keyword, so it is [PluralFncs.isOp]; JS `fn` is [fncs]), including the JS quirks of the
// fallback evaluator, so results match iLib's non-Intl plural path.

/// @nodoc
library;

import '../ilib_init.dart';
import 'locale_state.dart';

/// The built-in English rule (`one` when `i == 1 and v == 0`), used when a
/// locale has no plural data.
const Map<String, dynamic> pluralsDefault = <String, dynamic>{
  'one': <String, dynamic>{
    'and': <dynamic>[
      <String, dynamic>{
        'eq': <dynamic>['i', 1],
      },
      <String, dynamic>{
        'eq': <dynamic>['v', 0],
      },
    ],
  },
};

/// The plural rules (`ilib.data.plurals`) of [locale] (default: the current
/// library locale), or [pluralsDefault] when the locale is not loaded or has
/// no plural data.
///
/// The rules come from the most specific locale file that has them, not from
/// the deep-merged locale data: merging rule trees would mix a language's
/// rule into a region's (pt-PT `one` would gain pt's `i = 0..1`). This matches
/// JS `IStringFmt._testChoice`, which reads
/// `ilib.data["plurals_{lang}_{region}"] || ilib.data["plurals_{lang}"]`.
Map<String, dynamic> loadPlurals([String? locale]) {
  final dynamic rules = ILibLoader.instance
      .getMostSpecificLocaleValue(locale ?? currentLocale, 'ilib.data.plurals');
  return (rules as Map<String, dynamic>?) ?? pluralsDefault;
}

/// The CLDR plural classes that have a rule, in CLDR order.
const List<String> pluralCategories = <String>[
  'zero',
  'one',
  'two',
  'few',
  'many',
];

/// Whether [n] is in the plural [category] under [rules]: the plural-class
/// branch of JS `IStringFmt._testChoice`
/// (`PluralUtils._fncs.getValue(ruleset[limit], operands)`). A category with
/// no rule never matches.
///
/// Falls back to [pluralsDefault] when [rules] is empty.
bool matchesPluralCategory(
  Map<String, dynamic> rules,
  String category,
  num n,
) {
  final Map<String, dynamic> ruleset = rules.isEmpty ? pluralsDefault : rules;
  return _truthy(
    fncs.getValue(ruleset[category], fncs.calculateNumberDigits(n)),
  );
}

/// Returns the CLDR plural class for [n] using [rules]: the first of
/// [pluralCategories] that [matchesPluralCategory], else `other`.
///
/// The classes are tested in CLDR order, not the JSON key order of [rules]
/// (the bundled data sorts keys alphabetically, e.g. `many` before `one`).
/// This matches JS `_testChoice` on a template whose limits are in CLDR order;
/// when two rules overlap the earlier class wins.
String getPluralCategory(Map<String, dynamic> rules, num n) {
  for (final String category in pluralCategories) {
    if (matchesPluralCategory(rules, category, n)) {
      return category;
    }
  }
  return 'other';
}

/// The shared [PluralFncs] instance (JS `PluralUtils._fncs`).
const PluralFncs fncs = PluralFncs._();

/// JS truthiness of a rule-evaluation result.
bool _truthy(dynamic v) {
  if (v == null || v == false) {
    return false;
  }
  if (v is num) {
    return v != 0 && !v.isNaN;
  }
  if (v is String) {
    return v.isNotEmpty;
  }
  return true;
}

/// JS `typeof(x) === 'object'` for decoded JSON (excluding null).
bool _isObject(dynamic v) => v is Map || v is List;

/// JS `obj[index]` on a list: undefined (null) when out of range.
dynamic _at(dynamic obj, int index) {
  if (obj is List && index < obj.length) {
    return obj[index];
  }
  return null;
}

/// JS `parseInt(str, 10)`: the leading integer of [str], or null.
num? _parseIntPrefix(String str) {
  final Match? m = RegExp(r'^[+-]?\d+').firstMatch(str.trim());
  return m == null ? null : num.parse(m.group(0)!);
}

/// The rule primitives of iLib `PluralUtils._fncs`; use the [fncs] instance.
class PluralFncs {
  const PluralFncs._();

  /// The name of the rule at the top of [obj]: `inrange` for a list, the first
  /// key with a truthy value for a map, otherwise null.
  String? firstPropRule(dynamic obj) {
    if (obj is List) {
      return 'inrange';
    } else if (obj is Map) {
      for (final MapEntry<dynamic, dynamic> e in obj.entries) {
        final dynamic p = e.key;
        if (p is String && p.isNotEmpty && _truthy(e.value)) {
          return p;
        }
      }
    }
    return null;
  }

  /// Evaluate [obj] (a rule, an operand name or a literal) against [n] (an
  /// operand map from [calculateNumberDigits], or a plain number).
  dynamic getValue(dynamic obj, dynamic n) {
    if (_isObject(obj)) {
      final String? subrule = firstPropRule(obj);
      return subrule == 'inrange'
          ? inrange(obj, n)
          : _dispatch(subrule, (obj as Map<dynamic, dynamic>)[subrule], n);
    } else if (obj is String) {
      return n is Map ? n[obj] : n;
    }
    return obj;
  }

  dynamic _dispatch(String? name, dynamic rule, dynamic n) {
    switch (name) {
      case 'is':
        return isOp(rule, n);
      case 'isnot':
        return isnot(rule, n);
      case 'inrange':
        return inrange(rule, n);
      case 'notin':
        return notin(rule, n);
      case 'within':
        return within(rule, n);
      case 'mod':
        return mod(rule, n);
      case 'n':
        return this.n(rule, n);
      case 'or':
        return or(rule, n);
      case 'and':
        return and(rule, n);
      case 'eq':
        return eq(rule, n);
      case 'neq':
        return neq(rule, n);
      default:
        return null;
    }
  }

  /// Test whether [n] falls within a CLDR range list. Nested `[lo, hi]`
  /// entries are ranges; top-level numbers are single values, except that a
  /// list of exactly two numbers is the range `lo..hi` (so `[2,4]` is 2..4
  /// while `[11,71,91]` is the set {11,71,91}).
  ///
  /// A CLDR range `a..b` is the set of integers from a to b, so a value with
  /// a fraction never falls within it unless [continuous] is true (only the
  /// `within` operator passes it).
  bool matchRangeContinuous(dynamic n, dynamic range,
      [bool continuous = false]) {
    if (range is! List) {
      return false;
    }
    int topNums = 0;
    bool hasNested = false;
    for (final dynamic r in range) {
      if (r is num) {
        topNums++;
      } else if (r is List) {
        hasNested = true;
      }
    }
    final bool pairIsRange = topNums == 2 && !hasNested;
    if (n is! num) {
      return false;
    }
    final bool rangeOk = continuous || n % 1 == 0;
    for (final dynamic obj in range) {
      if (obj is num) {
        if (n == obj) {
          return true;
        }
        if (pairIsRange &&
            rangeOk &&
            n >= (range[0] as num) &&
            n <= (range[1] as num)) {
          return true;
        }
      } else if (obj is List) {
        if (rangeOk && n >= (obj[0] as num) && n <= (obj[1] as num)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Compute the CLDR plural operands (n, i, v, w, f, t, c, e) for [number].
  ///
  /// Mirrors the JS number-to-string behavior: an integral value has no
  /// fraction operands and w/t equal v/f (no trailing zeros survive). c/e are
  /// the CLDR compact decimal exponent (e.g. 1.2c6 for "1.2M"), not the
  /// magnitude exponent; a plain number is never compact, so they are 0.
  Map<String, num> calculateNumberDigits(num number) {
    final num abs = number.abs();

    final bool integral =
        abs is int || (abs.isFinite && abs == abs.truncateToDouble());
    String str = abs.toString();

    if (integral || (!str.contains('.') && !str.contains('e'))) {
      // integral values in exponential notation (e.g. 1e21, 1.5e21) are used
      // directly, not parsed from their string form
      return <String, num>{
        'c': 0,
        'e': 0,
        'n': abs,
        'i': abs,
        'v': 0,
        'w': 0,
        'f': 0,
        't': 0,
      };
    }

    if (str.contains('e')) {
      // very small decimals print in exponential notation (1.5e-9); expand
      // them so the digits after the decimal point are explicit
      str = expandExponential(str);
    }

    final int dotIdx = str.indexOf('.');
    final String decStr = str.substring(dotIdx + 1);
    final num frac = _parseIntPrefix(decStr) ?? double.nan;
    return <String, num>{
      'c': 0,
      'e': 0,
      'n': abs,
      'i': _parseIntPrefix(str.substring(0, dotIdx)) ?? double.nan,
      'v': decStr.length,
      'w': decStr.length,
      'f': frac,
      't': frac,
    };
  }

  /// Expand a non-integer number string in exponential notation (e.g.
  /// `1.5e-9`) into plain decimal notation (`0.0000000015`). Only fractional
  /// values reach this: a number of 1e21 or more is always an integer.
  String expandExponential(String str) {
    final int expIdx = str.indexOf('e');
    final String mantissa = str.substring(0, expIdx);
    final int exp = int.parse(str.substring(expIdx + 1));
    final int dotIdx = mantissa.indexOf('.');
    final String digits = mantissa.replaceFirst('.', '');
    // position of the decimal point within digits after shifting by exp
    final int pointPos = (dotIdx == -1 ? mantissa.length : dotIdx) + exp;

    if (pointPos <= 0) {
      return '0.${'0' * -pointPos}$digits';
    }
    final int cut = pointPos < digits.length ? pointPos : digits.length;
    return '${digits.substring(0, cut)}.${digits.substring(cut)}';
  }

  /// JS `is`: both sides evaluate to the same value.
  bool isOp(dynamic rule, dynamic n) {
    return getValue(_at(rule, 0), n) == getValue(_at(rule, 1), n);
  }

  bool isnot(dynamic rule, dynamic n) {
    return getValue(_at(rule, 0), n) != getValue(_at(rule, 1), n);
  }

  bool inrange(dynamic rule, dynamic n) {
    final dynamic first = _at(rule, 0);
    if (first is num || first is List) {
      // the whole rule is a range list (e.g. [2,4] or [[3,4],9])
      return matchRangeContinuous(n is Map ? n['n'] : n, rule);
    } else if (rule is Map) {
      final String? subrule = firstPropRule(rule);
      return _dispatch(subrule, rule[subrule], n) == true;
    }
    // [operand, range] pair (e.g. [{mod:[n,100]}, [3,10]])
    return matchRangeContinuous(getValue(first, n), _at(rule, 1));
  }

  bool notin(dynamic rule, dynamic n) {
    return !matchRangeContinuous(getValue(_at(rule, 0), n), _at(rule, 1));
  }

  bool within(dynamic rule, dynamic n) {
    // `within` is CLDR's continuous range, so fractional values may match
    return matchRangeContinuous(getValue(_at(rule, 0), n), _at(rule, 1), true);
  }

  /// iLib `MathUtils.mod`: 0 for a zero modulus, otherwise the remainder
  /// shifted to be non-negative.
  num? mod(dynamic rule, dynamic n) {
    final dynamic dividend = getValue(_at(rule, 0), n);
    final dynamic modulus = getValue(_at(rule, 1), n);
    if (dividend is! num || modulus is! num) {
      return double.nan;
    }
    if (modulus == 0) {
      return 0;
    }
    final num x = dividend.remainder(modulus);
    return x < 0 ? x + modulus : x;
  }

  dynamic n(dynamic rule, dynamic n) {
    return n;
  }

  bool or(dynamic rule, dynamic n) {
    if (rule is List) {
      for (final dynamic r in rule) {
        if (_truthy(getValue(r, n))) {
          return true;
        }
      }
    }
    return false;
  }

  bool and(dynamic rule, dynamic n) {
    if (rule is List) {
      for (final dynamic r in rule) {
        if (!_truthy(getValue(r, n))) {
          return false;
        }
      }
    }
    return true;
  }

  bool eq(dynamic rule, dynamic n) {
    final dynamic left = _at(rule, 0);
    final dynamic right = _at(rule, 1);
    final dynamic valueLeft = getValue(left, n);
    dynamic valueRight;

    if (left is String) {
      if (n is Map) {
        valueRight = n[left];
        if (right is num ||
            (_isObject(right) && firstPropRule(right) == 'inrange')) {
          // test a range against the named operand (e.g. i in 0..1), not n
          valueRight = getValue(right, valueLeft);
        }
      }
    } else {
      valueRight = firstPropRule(right) == 'inrange'
          ? getValue(right, valueLeft)
          : getValue(right, n);
    }
    return valueRight is bool ? valueRight : valueLeft == valueRight;
  }

  bool neq(dynamic rule, dynamic n) {
    final dynamic left = _at(rule, 0);
    final dynamic right = _at(rule, 1);
    final dynamic valueLeft = getValue(left, n);
    dynamic valueRight;

    if (left is String) {
      if (n is Map) {
        valueRight = n[left];
        if (right is num) {
          valueRight = getValue(right, n);
        } else if (_isObject(right)) {
          final dynamic leftRange = _at(right, 0);
          final dynamic rightRange = _at(right, 1);
          if (leftRange is num && rightRange is num) {
            // integer-only range, as in matchRangeContinuous
            return !(valueLeft is num &&
                valueLeft % 1 == 0 &&
                valueLeft >= leftRange &&
                valueLeft <= rightRange);
          }
        }
      }
    } else {
      valueRight = firstPropRule(right) == 'inrange'
          ? getValue(right, valueLeft)
          : getValue(right, n);
    }
    return valueRight is bool ? !valueRight : valueLeft != valueRight;
  }
}
