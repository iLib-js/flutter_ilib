// 1:1 port of iLib js/test/root/testpluralutils.js (development, post-v15.0.0).
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_ilib/flutter_ilib.dart';
import 'package:flutter_ilib/internal/plural_utils.dart';
import 'package:flutter_test/flutter_test.dart';

dynamic _j(String json) => jsonDecode(json);

// the Russian ruleset exercises every rule primitive (mod, ranges, and/or, eq/neq)
final Map<String, dynamic> pluralsRu = _j('''
{
  "few": {"and": [{"eq": ["v", 0]}, {"eq": [{"mod": ["i", 10]}, [2, 4]]},
    {"neq": [{"mod": ["i", 100]}, [12, 14]]}]},
  "many": {"or": [
    {"and": [{"eq": ["v", 0]}, {"eq": [{"mod": ["i", 10]}, 0]}]},
    {"and": [{"eq": ["v", 0]}, {"eq": [{"mod": ["i", 10]}, [5, 9]]}]},
    {"and": [{"eq": ["v", 0]}, {"eq": [{"mod": ["i", 100]}, [11, 14]]}]}]},
  "one": {"and": [{"eq": ["v", 0]}, {"eq": [{"mod": ["i", 10]}, 1]},
    {"neq": [{"mod": ["i", 100]}, 11]}]}
}''') as Map<String, dynamic>;

// Breton exercises the trickier range forms: a 3-value set [11,71,91],
// a mixed list [[3,4],9], and nested ranges [[10,19],[70,79],[90,99]].
final Map<String, dynamic> pluralsBr = _j('''
{
  "few": {"and": [{"eq": [{"mod": ["n", 10]}, [[3, 4], 9]]},
    {"neq": [{"mod": ["n", 100]}, [[10, 19], [70, 79], [90, 99]]]}]},
  "many": {"and": [{"neq": ["n", 0]}, {"eq": [{"mod": ["n", 1000000]}, 0]}]},
  "one": {"and": [{"eq": [{"mod": ["n", 10]}, 1]},
    {"neq": [{"mod": ["n", 100]}, [11, 71, 91]]}]},
  "two": {"and": [{"eq": [{"mod": ["n", 10]}, 2]},
    {"neq": [{"mod": ["n", 100]}, [12, 72, 92]]}]}
}''') as Map<String, dynamic>;

// CLDR "many" for fr/es/it/pt/ca uses the compact exponent operand e
const String _pluralsManyCompact = '''
{"or": [
  {"and": [{"eq": ["e", 0]}, {"neq": ["i", 0]},
    {"eq": [{"mod": ["i", 1000000]}, 0]}, {"eq": ["v", 0]}]},
  {"neq": ["e", [0, 5]]}]}''';

// French: one is "i = 0,1", a range tested against the i operand
final Map<String, dynamic> pluralsFr = _j('''
{
  "many": $_pluralsManyCompact,
  "one": {"eq": ["i", [0, 1]]}
}''') as Map<String, dynamic>;

final Map<String, dynamic> pluralsEs = _j('''
{
  "many": $_pluralsManyCompact,
  "one": {"eq": ["n", 1]}
}''') as Map<String, dynamic>;

// Akan: one is "n = 0..1", an integer-only range
final Map<String, dynamic> pluralsAk = _j('''
{
  "one": {"eq": ["n", [0, 1]]}
}''') as Map<String, dynamic>;

// Arabic: ranges applied to n % 100
final Map<String, dynamic> pluralsAr = _j('''
{
  "few": {"eq": [{"mod": ["n", 100]}, [3, 10]]},
  "many": {"eq": [{"mod": ["n", 100]}, [11, 99]]},
  "one": {"eq": ["n", 1]},
  "two": {"eq": ["n", 2]},
  "zero": {"eq": ["n", 0]}
}''') as Map<String, dynamic>;

// Lithuanian: ranges in both eq and neq
final Map<String, dynamic> pluralsLt = _j('''
{
  "few": {"and": [{"eq": [{"mod": ["n", 10]}, [2, 9]]},
    {"neq": [{"mod": ["n", 100]}, [11, 19]]}]},
  "many": {"neq": ["f", 0]},
  "one": {"and": [{"eq": [{"mod": ["n", 10]}, 1]},
    {"neq": [{"mod": ["n", 100]}, [11, 19]]}]}
}''') as Map<String, dynamic>;

// Scottish Gaelic: two-value sets (n = 1,11 and n = 2,12) as genplurals
// writes them, each value as a one-value range
final Map<String, dynamic> pluralsGd = _j('''
{
  "few": {"eq": ["n", [[3, 10], [13, 19]]]},
  "one": {"eq": ["n", [[1, 1], [11, 11]]]},
  "two": {"eq": ["n", [[2, 2], [12, 12]]]}
}''') as Map<String, dynamic>;

/// Return the CLDR plural category of a number for the given ruleset.
///
/// JS tests the rule result for truthiness (`ruleset[cat] && fn.getValue(...)`),
/// which [matchesPluralCategory] does.
String categorize(Map<String, dynamic> ruleset, num number) {
  const List<String> categories = <String>['zero', 'one', 'two', 'few', 'many'];
  for (final String cat in categories) {
    if (ruleset[cat] != null && matchesPluralCategory(ruleset, cat, number)) {
      return cat;
    }
  }
  return 'other';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  debugPrint('Testing [plural_utils_test.dart] file.');

  setUpAll(() async {
    await ILibLoader.instance.loadJSON();
    await ILibLoader.instance.loadILibLocaleData('ru-RU');
  });

  group('module shape', () {
    test('testPluralUtilsExists', () {
      expect(fncs, isA<PluralFncs>());
    });
    test('testPluralUtilsHasDefaultRules', () {
      expect(pluralsDefault, isA<Map<String, dynamic>>());
      // the default (English) rule: one when i==1 and v==0
      expect(pluralsDefault['one'], isA<Map<String, dynamic>>());
    });
    test('testPluralUtilsHasFncs', () {
      expect(fncs, isNotNull);
    });
    test('testPluralUtilsHasLoadPlurals', () {
      expect(loadPlurals, isA<Function>());
    });
  });

  group('calculateNumberDigits', () {
    test('testCalculateNumberDigitsInteger', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(1);
      expect(ops['n'], 1);
      expect(ops['i'], 1);
      expect(ops['v'], 0);
      expect(ops['w'], 0);
      expect(ops['f'], 0);
      expect(ops['t'], 0);
      expect(ops['c'], 0);
      expect(ops['e'], 0);
    });
    test('testCalculateNumberDigitsZero', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(0);
      expect(ops['n'], 0);
      expect(ops['i'], 0);
      expect(ops['v'], 0);
      expect(ops['f'], 0);
    });
    test('testCalculateNumberDigitsLargeInteger', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(123);
      expect(ops['n'], 123);
      expect(ops['i'], 123);
      expect(ops['v'], 0);
    });
    test('testCalculateNumberDigitsSimpleDecimal', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(1.5);
      expect(ops['n'], 1.5);
      expect(ops['i'], 1);
      expect(ops['v'], 1);
      expect(ops['w'], 1);
      expect(ops['f'], 5);
      expect(ops['t'], 5);
    });
    test('testCalculateNumberDigitsMultipleDecimals', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(1.23);
      expect(ops['i'], 1);
      expect(ops['v'], 2);
      expect(ops['w'], 2);
      expect(ops['f'], 23);
      expect(ops['t'], 23);
    });
    test('testCalculateNumberDigitsTrailingZeros', () {
      // trailing zeros count in v/f but not w/t
      final Map<String, num> ops = fncs.calculateNumberDigits(1.230);
      // JS normalizes 1.230 to 1.23, so trailing zero is already gone
      expect(ops['i'], 1);
      expect(ops['v'], 2);
      expect(ops['w'], 2);
      expect(ops['f'], 23);
      expect(ops['t'], 23);
    });
    test('testCalculateNumberDigitsNegativeInteger', () {
      // CLDR operands are defined on the absolute value
      final Map<String, num> ops = fncs.calculateNumberDigits(-1);
      expect(ops['n'], 1);
      expect(ops['i'], 1);
      expect(ops['v'], 0);
      expect(ops['f'], 0);
    });
    test('testCalculateNumberDigitsNegativeDecimal', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(-1.5);
      expect(ops['n'], 1.5);
      expect(ops['i'], 1);
      expect(ops['v'], 1);
      expect(ops['f'], 5);
    });
    test('testCalculateNumberDigitsCompactExponentZeroForDecimal', () {
      // c/e are the CLDR compact decimal exponent, not the magnitude exponent,
      // so a plain decimal below 1 still has c = e = 0
      final Map<String, num> ops = fncs.calculateNumberDigits(0.5);
      expect(ops['c'], 0);
      expect(ops['e'], 0);
      final Map<String, num> ops2 = fncs.calculateNumberDigits(1e-7);
      expect(ops2['c'], 0);
      expect(ops2['e'], 0);
    });
    test('testCalculateNumberDigitsCompactExponentZeroForLargeInteger', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(1500000);
      expect(ops['c'], 0);
      expect(ops['e'], 0);
      final Map<String, num> ops2 = fncs.calculateNumberDigits(1e21);
      expect(ops2['c'], 0);
      expect(ops2['e'], 0);
    });
    test('testCalculateNumberDigitsExponentialInteger', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(1e21);
      expect(ops['n'], 1e21);
      expect(ops['i'], 1e21);
      expect(ops['v'], 0);
      expect(ops['f'], 0);
    });
    test('testCalculateNumberDigitsExponentialLargeWithMantissa', () {
      // 1.5e21 prints as "1.5e+21"; the "." must not be read as a decimal point
      final Map<String, num> ops = fncs.calculateNumberDigits(1.5e21);
      expect(ops['n'], 1.5e21);
      expect(ops['i'], 1.5e21);
      expect(ops['v'], 0);
      expect(ops['f'], 0);
    });
    test('testCalculateNumberDigitsExponentialSmall', () {
      // 1e-7 prints as "1e-7"; it is 0.0000001, so i = 0 and v = 7
      final Map<String, num> ops = fncs.calculateNumberDigits(1e-7);
      expect(ops['n'], 1e-7);
      expect(ops['i'], 0);
      expect(ops['v'], 7);
      expect(ops['w'], 7);
      expect(ops['f'], 1);
      expect(ops['t'], 1);
    });
    test('testCalculateNumberDigitsExponentialSmallMultiDigitExponent', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(1e-21);
      expect(ops['i'], 0);
      expect(ops['v'], 21);
      expect(ops['f'], 1);
    });
    test('testCalculateNumberDigitsExponentialSmallWithMantissa', () {
      // 1.5e-9 prints as "1.5e-9"; it is 0.0000000015
      final Map<String, num> ops = fncs.calculateNumberDigits(1.5e-9);
      expect(ops['i'], 0);
      expect(ops['v'], 10);
      expect(ops['f'], 15);
      expect(ops['t'], 15);
    });
  });

  group('firstPropRule', () {
    test('testFirstPropRuleArrayIsInrange', () {
      expect(fncs.firstPropRule(_j('[2, 4]')), 'inrange');
    });
    test('testFirstPropRuleObject', () {
      expect(fncs.firstPropRule(_j('{"mod": ["i", 10]}')), 'mod');
    });
    test('testFirstPropRuleFirstTruthyProp', () {
      expect(fncs.firstPropRule(_j('{"eq": [1, 1]}')), 'eq');
    });
  });

  group('getValue', () {
    test('testGetValueLiteralNumber', () {
      expect(fncs.getValue(5, 10), 5);
    });
    test('testGetValueOperandString', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(1.5);
      // "i" operand should resolve to the integer part
      expect(fncs.getValue('i', ops), 1);
    });
    test('testGetValueOperandStringWithPlainNumber', () {
      // when n is not an object, a string operand returns n itself
      expect(fncs.getValue('n', 7), 7);
    });
  });

  group('is / isnot', () {
    test('testIsTrue', () {
      expect(fncs.isOp(_j('[1, 1]'), 0), isTrue);
    });
    test('testIsFalse', () {
      expect(!fncs.isOp(_j('[1, 2]'), 0), isTrue);
    });
    test('testIsnotTrue', () {
      expect(fncs.isnot(_j('[1, 2]'), 0), isTrue);
    });
    test('testIsnotFalse', () {
      expect(!fncs.isnot(_j('[1, 1]'), 0), isTrue);
    });
  });

  group('inrange / notin / within', () {
    test('testInrangeContinuousInside', () {
      // inrange(range, value): is value within the range?
      expect(fncs.inrange(_j('[2, 4]'), 3), isTrue);
    });
    test('testInrangeContinuousOutside', () {
      expect(!fncs.inrange(_j('[2, 4]'), 5), isTrue);
    });
    test('testInrangeBoundaries', () {
      expect(fncs.inrange(_j('[2, 4]'), 2), isTrue);
      expect(fncs.inrange(_j('[2, 4]'), 4), isTrue);
    });
    test('testNotinTrue', () {
      expect(fncs.notin(_j('[5, [2, 4]]'), 0), isTrue);
    });
    test('testNotinFalse', () {
      expect(!fncs.notin(_j('[3, [2, 4]]'), 0), isTrue);
    });
    test('testWithinTrue', () {
      expect(fncs.within(_j('[3, [2, 4]]'), 0), isTrue);
    });
    test('testWithinFalse', () {
      expect(!fncs.within(_j('[5, [2, 4]]'), 0), isTrue);
    });
  });

  group('mod', () {
    test('testMod', () {
      expect(fncs.mod(_j('[23, 10]'), 0), 3);
    });
    test('testModExact', () {
      expect(fncs.mod(_j('[20, 10]'), 0), 0);
    });
  });

  group('n', () {
    test('testNReturnsNumber', () {
      expect(fncs.n(null, 42), 42);
    });
  });

  group('or / and', () {
    test('testOrTrue', () {
      expect(fncs.or(_j('[{"eq": [1, 2]}, {"eq": [2, 2]}]'), 0), isTrue);
    });
    test('testOrFalse', () {
      expect(!fncs.or(_j('[{"eq": [1, 2]}, {"eq": [3, 2]}]'), 0), isTrue);
    });
    test('testAndTrue', () {
      expect(fncs.and(_j('[{"eq": [1, 1]}, {"eq": [2, 2]}]'), 0), isTrue);
    });
    test('testAndFalse', () {
      expect(!fncs.and(_j('[{"eq": [1, 1]}, {"eq": [2, 3]}]'), 0), isTrue);
    });
  });

  group('eq / neq with operands', () {
    test('testEqOperandNumber', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(1);
      expect(fncs.eq(_j('["v", 0]'), ops), isTrue);
      final Map<String, num> ops2 = fncs.calculateNumberDigits(1.5);
      expect(!fncs.eq(_j('["v", 0]'), ops2), isTrue);
    });
    test('testEqModWithRange', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(22);
      // i mod 10 == 2, which is in [2,4]
      expect(fncs.eq(_j('[{"mod": ["i", 10]}, [2, 4]]'), ops), isTrue);
      final Map<String, num> ops2 = fncs.calculateNumberDigits(25);
      // i mod 10 == 5, not in [2,4]
      expect(!fncs.eq(_j('[{"mod": ["i", 10]}, [2, 4]]'), ops2), isTrue);
    });
    test('testNeqOperandNumber', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(1.5);
      expect(fncs.neq(_j('["v", 0]'), ops), isTrue);
      final Map<String, num> ops2 = fncs.calculateNumberDigits(1);
      expect(!fncs.neq(_j('["v", 0]'), ops2), isTrue);
    });
    test('testNeqModWithRange', () {
      final Map<String, num> ops = fncs.calculateNumberDigits(12);
      // i mod 100 == 12, which is in [12,14] -> neq is false
      expect(!fncs.neq(_j('[{"mod": ["i", 100]}, [12, 14]]'), ops), isTrue);
      final Map<String, num> ops2 = fncs.calculateNumberDigits(22);
      // i mod 100 == 22, not in [12,14] -> neq is true
      expect(fncs.neq(_j('[{"mod": ["i", 100]}, [12, 14]]'), ops2), isTrue);
    });
    test('testEqStringOperandWithRangeUsesOperand', () {
      expect(fncs.eq(_j('["i", [0, 1]]'), fncs.calculateNumberDigits(1.5)),
          isTrue);
      expect(fncs.eq(_j('["i", [0, 1]]'), fncs.calculateNumberDigits(0.5)),
          isTrue);
      expect(!fncs.eq(_j('["i", [0, 1]]'), fncs.calculateNumberDigits(2.5)),
          isTrue);
    });
    test('testEqNeqSymmetryWithStringOperand', () {
      // eq and neq must stay logically opposite. With a string operand and a
      // plain-number n (not an operand object), neq now mirrors eq's
      // typeof(n) === 'object' guard, so the two return opposite results.
      expect(fncs.eq(_j('["i", 1]'), 5), false);
      expect(fncs.neq(_j('["i", 1]'), 5), true);
    });
    test('testNeqStringOperandWithNestedRange', () {
      // e != 0..5 written with a nested range
      expect(!fncs.neq(_j('["n", [[0, 5]]]'), fncs.calculateNumberDigits(3)),
          isTrue);
      expect(fncs.neq(_j('["n", [[0, 5]]]'), fncs.calculateNumberDigits(7)),
          isTrue);
      // a decimal is never in an integer range, so it is always "not in"
      expect(fncs.neq(_j('["n", [[0, 5]]]'), fncs.calculateNumberDigits(2.5)),
          isTrue);
    });
    test('testNeqStringOperandWithMixedList', () {
      expect(!fncs.neq(_j('["n", [[3, 4], 9]]'), fncs.calculateNumberDigits(4)),
          isTrue);
      expect(!fncs.neq(_j('["n", [[3, 4], 9]]'), fncs.calculateNumberDigits(9)),
          isTrue);
      expect(fncs.neq(_j('["n", [[3, 4], 9]]'), fncs.calculateNumberDigits(5)),
          isTrue);
    });
    test('testNeqStringOperandWithSet', () {
      expect(
          !fncs.neq(_j('["n", [11, 71, 91]]'), fncs.calculateNumberDigits(71)),
          isTrue);
      expect(
          fncs.neq(_j('["n", [11, 71, 91]]'), fncs.calculateNumberDigits(12)),
          isTrue);
    });
    test('testNeqStringOperandWithOneValueRanges', () {
      // two-value set written as one-value ranges, e.g. n != 2,12
      expect(
          !fncs.neq(
              _j('["n", [[2, 2], [12, 12]]]'), fncs.calculateNumberDigits(2)),
          isTrue);
      expect(
          !fncs.neq(
              _j('["n", [[2, 2], [12, 12]]]'), fncs.calculateNumberDigits(12)),
          isTrue);
      expect(
          fncs.neq(
              _j('["n", [[2, 2], [12, 12]]]'), fncs.calculateNumberDigits(5)),
          isTrue);
    });
    test('testEqNeqAreOppositeForAllRangeShapes', () {
      final List<dynamic> rules = _j('''
      [
        ["n", 3],
        ["n", [2, 4]],
        ["n", [[2, 4]]],
        ["n", [[3, 4], 9]],
        ["n", [11, 71, 91]],
        ["n", [[2, 2], [12, 12]]],
        [{"mod": ["n", 10]}, [2, 4]],
        [{"mod": ["n", 100]}, [[11, 19]]]
      ]''') as List<dynamic>;
      const List<num> values = <num>[0, 2, 3, 4, 5, 9, 12, 14, 71, 2.5];
      for (final dynamic rule in rules) {
        for (final num value in values) {
          final Map<String, num> ops = fncs.calculateNumberDigits(value);
          expect(fncs.neq(rule, ops), !fncs.eq(rule, ops),
              reason: '${jsonEncode(rule)} with $value');
        }
      }
    });
  });

  group('end-to-end rule evaluation (English default)', () {
    test('testDefaultRulesOne', () {
      expect(categorize(pluralsDefault, 1), 'one');
    });
    test('testDefaultRulesOther', () {
      expect(categorize(pluralsDefault, 0), 'other');
      expect(categorize(pluralsDefault, 2), 'other');
      expect(categorize(pluralsDefault, 1.5), 'other');
    });
    test('testDefaultRulesNegative', () {
      // operands use the absolute value, so -1 categorizes like 1 (matches Intl.PluralRules)
      expect(categorize(pluralsDefault, -1), 'one');
      expect(categorize(pluralsDefault, -2), 'other');
    });
  });

  group('end-to-end rule evaluation (Russian)', () {
    test('testRussianRulesOne', () {
      expect(categorize(pluralsRu, 1), 'one');
      expect(categorize(pluralsRu, 21), 'one');
      expect(categorize(pluralsRu, 101), 'one');
    });
    test('testRussianRulesFew', () {
      expect(categorize(pluralsRu, 2), 'few');
      expect(categorize(pluralsRu, 3), 'few');
      expect(categorize(pluralsRu, 22), 'few');
    });
    test('testRussianRulesMany', () {
      expect(categorize(pluralsRu, 5), 'many');
      expect(categorize(pluralsRu, 11), 'many');
      expect(categorize(pluralsRu, 12), 'many');
      expect(categorize(pluralsRu, 100), 'many');
    });
    test('testRussianRulesOther', () {
      // fractions fall through to "other"
      expect(categorize(pluralsRu, 1.5), 'other');
      expect(categorize(pluralsRu, 2.7), 'other');
    });
  });

  group('range list forms: sets, mixed and nested (Breton)', () {
    test('testMatchRangeContinuousTwoValueRange', () {
      // exactly two numbers => range 2..4
      expect(fncs.matchRangeContinuous(3, _j('[2, 4]')), isTrue);
      expect(fncs.matchRangeContinuous(2, _j('[2, 4]')), isTrue);
      expect(!fncs.matchRangeContinuous(5, _j('[2, 4]')), isTrue);
    });
    test('testMatchRangeContinuousTwoValueSet', () {
      // genplurals writes the two-value set {2,12} as one-value ranges, so
      // values between 2 and 12 must NOT match
      expect(fncs.matchRangeContinuous(2, _j('[[2, 2], [12, 12]]')), isTrue);
      expect(fncs.matchRangeContinuous(12, _j('[[2, 2], [12, 12]]')), isTrue);
      expect(!fncs.matchRangeContinuous(5, _j('[[2, 2], [12, 12]]')), isTrue);
      expect(!fncs.matchRangeContinuous(2.5, _j('[[2, 2], [12, 12]]')), isTrue);
    });
    test('testMatchRangeContinuousThreeValueSet', () {
      // three numbers => set {11,71,91}; values between must NOT match
      expect(fncs.matchRangeContinuous(11, _j('[11, 71, 91]')), isTrue);
      expect(fncs.matchRangeContinuous(71, _j('[11, 71, 91]')), isTrue);
      expect(fncs.matchRangeContinuous(91, _j('[11, 71, 91]')), isTrue);
      expect(!fncs.matchRangeContinuous(40, _j('[11, 71, 91]')), isTrue);
    });
    test('testMatchRangeContinuousNestedRanges', () {
      // nested arrays are ranges; union of 3..10 and 13..19
      expect(fncs.matchRangeContinuous(5, _j('[[3, 10], [13, 19]]')), isTrue);
      expect(fncs.matchRangeContinuous(15, _j('[[3, 10], [13, 19]]')), isTrue);
      expect(!fncs.matchRangeContinuous(11, _j('[[3, 10], [13, 19]]')), isTrue);
      expect(!fncs.matchRangeContinuous(20, _j('[[3, 10], [13, 19]]')), isTrue);
    });
    test('testMatchRangeContinuousMixedList', () {
      // mixed: nested range [3,4] plus single value 9
      expect(fncs.matchRangeContinuous(3, _j('[[3, 4], 9]')), isTrue);
      expect(fncs.matchRangeContinuous(4, _j('[[3, 4], 9]')), isTrue);
      expect(fncs.matchRangeContinuous(9, _j('[[3, 4], 9]')), isTrue);
      expect(!fncs.matchRangeContinuous(5, _j('[[3, 4], 9]')), isTrue);
    });
    test('testInrangeNestedAndMixedList', () {
      // inrange must treat a whole nested/mixed list as the range list
      expect(fncs.inrange(_j('[[3, 10], [13, 19]]'), 15), isTrue);
      expect(fncs.inrange(_j('[[3, 4], 9]'), 9), isTrue);
      expect(!fncs.inrange(_j('[[3, 4], 9]'), 5), isTrue);
    });
    test('testMatchRangeContinuousRejectsDecimal', () {
      // CLDR ranges (a..b) denote sets of integers, so a decimal never matches
      expect(!fncs.matchRangeContinuous(0.5, _j('[0, 1]')), isTrue);
      expect(!fncs.matchRangeContinuous(3.5, _j('[[3, 10]]')), isTrue);
      expect(!fncs.matchRangeContinuous(3.5, _j('[[3, 4], 9]')), isTrue);
      expect(fncs.matchRangeContinuous(3, _j('[[3, 10]]')), isTrue);
    });
    test('testEqRangeRejectsDecimal', () {
      expect(!fncs.eq(_j('["n", [0, 1]]'), fncs.calculateNumberDigits(0.5)),
          isTrue);
      expect(
          !fncs.eq(_j('[{"mod": ["n", 100]}, [3, 10]]'),
              fncs.calculateNumberDigits(3.5)),
          isTrue);
      expect(
          fncs.eq(_j('[{"mod": ["n", 100]}, [3, 10]]'),
              fncs.calculateNumberDigits(103)),
          isTrue);
    });
    test('testNeqRangeRejectsDecimal', () {
      // a decimal is not in the integer range 2..4, so "!=" holds
      expect(fncs.neq(_j('["n", [2, 4]]'), fncs.calculateNumberDigits(2.5)),
          isTrue);
      expect(!fncs.neq(_j('["n", [2, 4]]'), fncs.calculateNumberDigits(3)),
          isTrue);
    });
    test('testWithinIsContinuous', () {
      // "within" is the CLDR continuous range operator, so decimals do match
      expect(fncs.within(_j('["n", [0, 2]]'), fncs.calculateNumberDigits(0.5)),
          isTrue);
      expect(!fncs.within(_j('["n", [0, 2]]'), fncs.calculateNumberDigits(2.5)),
          isTrue);
    });
  });

  group('end-to-end rule evaluation (integer-only ranges)', () {
    test('testAkanRules', () {
      expect(categorize(pluralsAk, 0), 'one');
      expect(categorize(pluralsAk, 1), 'one');
      // CLDR ranges are integer-only, so 0.5 is not in 0..1
      expect(categorize(pluralsAk, 0.5), 'other');
      expect(categorize(pluralsAk, 2), 'other');
    });
    test('testArabicRules', () {
      expect(categorize(pluralsAr, 3), 'few');
      expect(categorize(pluralsAr, 103), 'few');
      expect(categorize(pluralsAr, 11), 'many');
      // CLDR ranges are integer-only, so a decimal n % 100 is never in them
      expect(categorize(pluralsAr, 3.5), 'other');
      expect(categorize(pluralsAr, 11.5), 'other');
      expect(categorize(pluralsAr, 123.45), 'other');
    });
    test('testLithuanianRules', () {
      expect(categorize(pluralsLt, 1), 'one');
      expect(categorize(pluralsLt, 2), 'few');
      expect(categorize(pluralsLt, 12), 'other');
      // 2.5 % 10 is not in the integer range 2..9, and f != 0 makes it "many"
      expect(categorize(pluralsLt, 2.5), 'many');
      expect(categorize(pluralsLt, 3.5), 'many');
    });
    test('testScottishGaelicRules', () {
      expect(categorize(pluralsGd, 1), 'one');
      expect(categorize(pluralsGd, 11), 'one');
      expect(categorize(pluralsGd, 2), 'two');
      expect(categorize(pluralsGd, 12), 'two');
      // 3..10 and 13..19 are ranges, not one/two
      expect(categorize(pluralsGd, 3), 'few');
      // interior values were "one" when "1,11" was misread as the range 1..11
      expect(categorize(pluralsGd, 4), 'few');
      expect(categorize(pluralsGd, 5), 'few');
      expect(categorize(pluralsGd, 10), 'few');
      expect(categorize(pluralsGd, 13), 'few');
      expect(categorize(pluralsGd, 0), 'other');
      expect(categorize(pluralsGd, 20), 'other');
      expect(categorize(pluralsGd, 1.5), 'other');
    });
    test('testExponentialDecimalRules', () {
      // 1e-7 is 0.0000001: i = 0 so French "one" (i = 0,1) applies,
      // and Arabic n = 0 does not
      expect(categorize(pluralsFr, 1e-7), 'one');
      expect(categorize(pluralsAr, 1e-7), 'other');
    });
    test('testBretonRulesOne', () {
      // n%10==1 and n%100 not in {11,71,91}. Regression: 21/31/41 were
      // previously mis-categorized as "other" because [11,71,91] was read
      // as the range 11..91.
      expect(categorize(pluralsBr, 1), 'one');
      expect(categorize(pluralsBr, 21), 'one');
      expect(categorize(pluralsBr, 31), 'one');
      expect(categorize(pluralsBr, 41), 'one');
    });
    test('testBretonRulesFew', () {
      // n%10 in {3,4,9}. Regression: the mixed list [[3,4],9] previously
      // dropped one branch in inrange, so 3/9 fell through to "other".
      expect(categorize(pluralsBr, 3), 'few');
      expect(categorize(pluralsBr, 4), 'few');
      expect(categorize(pluralsBr, 9), 'few');
    });
    test('testBretonRulesTwoAndOther', () {
      expect(categorize(pluralsBr, 2), 'two');
      expect(categorize(pluralsBr, 11), 'other');
      expect(categorize(pluralsBr, 71), 'other');
      expect(categorize(pluralsBr, 1000000), 'many');
    });
  });

  group('end-to-end rule evaluation (French / Spanish)', () {
    test('testFrenchRulesOne', () {
      // one: i = 0,1, tested against i, so 0.5 and 1.5 are "one"
      expect(categorize(pluralsFr, 0), 'one');
      expect(categorize(pluralsFr, 0.5), 'one');
      expect(categorize(pluralsFr, 1), 'one');
      expect(categorize(pluralsFr, 1.5), 'one');
    });
    test('testFrenchRulesManyAndOther', () {
      expect(categorize(pluralsFr, 2), 'other');
      expect(categorize(pluralsFr, 2.5), 'other');
      expect(categorize(pluralsFr, 1000000), 'many');
      // e is 0 for plain numbers and 1500000 is not a multiple of 1000000
      expect(categorize(pluralsFr, 1500000), 'other');
    });
    test('testSpanishRules', () {
      expect(categorize(pluralsEs, 1), 'one');
      // e is 0 for plain numbers, so 0.5 is not "many"
      expect(categorize(pluralsEs, 0.5), 'other');
      expect(categorize(pluralsEs, 2), 'other');
      expect(categorize(pluralsEs, 2000000), 'many');
      expect(categorize(pluralsEs, 1500000), 'other');
    });
  });

  group('loadPlurals', () {
    test('testLoadPluralsSyncReturnsRules', () {
      // JS passes `new Locale("ru-RU")` here; Dart's loadPlurals takes the locale
      // spec as a String, so this and testLoadPluralsAcceptsStringLocale coincide.
      final Map<String, dynamic> plurals = loadPlurals('ru-RU');
      expect(plurals, isA<Map<String, dynamic>>());
      // Russian has a "few" category
      expect(plurals['few'], isNotNull);
    });
    test('testLoadPluralsSyncDefaultLocale', () {
      final Map<String, dynamic> plurals = loadPlurals();
      expect(plurals, isA<Map<String, dynamic>>());
    });
    test('testLoadPluralsAcceptsStringLocale', () {
      final Map<String, dynamic> plurals = loadPlurals('ru-RU');
      expect(plurals['few'], isNotNull);
    });
  });
}
