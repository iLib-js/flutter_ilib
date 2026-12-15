// Dart-only unit tests for getPluralCategory (lib/internal/plural_utils.dart);
// the 1:1 port of js/test/root/testpluralutils.js is plural_utils_test.dart.
//
// Each rule tree below is the exact parsed CLDR form bundled in
// assets/locale/{lang}.json (`ilib.data.plurals`). Locales chosen to cover
// every rule shape the bundled data uses: `and` only (en), `mod` + nested
// `and`/`or` + `neq` (ru, pl), `eq` with a flat [start,end] range (ar), and
// the `e`/`c` exponent operand (es).
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_ilib/flutter_ilib.dart';
import 'package:flutter_ilib/internal/plural_utils.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _rules(String json) =>
    jsonDecode(json) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  debugPrint('Testing [plural_utils_extra_test.dart] file.');

  // loadPlurals reads the most specific locale file that has plural rules,
  // not the deep-merged locale data (JS `_testChoice` reads
  // `plurals_pt_PT || plurals_pt`). pt-PT is the only bundled region file
  // with its own rules: `one` is `i = 1 and v = 0`, while pt's is `i = 0..1`.
  group('loadPlurals uses the most specific file (pt-PT)', () {
    setUpAll(() async {
      await ILibLoader.instance.loadJSON();
      await ILibLoader.instance.loadILibLocaleData('pt-PT');
      await ILibLoader.instance.loadILibLocaleData('pt-BR');
    });

    test('pt-PT one rule is not merged with pt', () {
      final Map<String, dynamic> one =
          loadPlurals('pt-PT')['one'] as Map<String, dynamic>;
      expect(one.keys.toList(), <String>['and']);
    });

    test('pt-PT: 0 and 0.5 are other, 1 is one', () {
      final Map<String, dynamic> rules = loadPlurals('pt-PT');
      expect(getPluralCategory(rules, 0), 'other');
      expect(getPluralCategory(rules, 0.5), 'other');
      expect(getPluralCategory(rules, 1), 'one');
      expect(getPluralCategory(rules, 1.5), 'other');
      expect(getPluralCategory(rules, 2), 'other');
    });

    test('pt-BR keeps the pt rule: 0, 0.5 and 1.5 are one', () {
      final Map<String, dynamic> rules = loadPlurals('pt-BR');
      expect(getPluralCategory(rules, 0), 'one');
      expect(getPluralCategory(rules, 0.5), 'one');
      expect(getPluralCategory(rules, 1.5), 'one');
      expect(getPluralCategory(rules, 2), 'other');
    });

    test('a locale that is not loaded falls back to the default rules', () {
      // de.json exists but de-DE was never loaded, so its rules are unknown
      expect(loadPlurals('de-DE'), same(pluralsDefault));
    });
  });
  // en: `one` = i == 1 and v == 0; everything else `other`.
  final Map<String, dynamic> en = _rules(
    '{"one":{"and":[{"eq":["i",1]},{"eq":["v",0]}]}}',
  );

  // ru: full Slavic tree — mod 10 / mod 100, nested and/or, neq ranges.
  final Map<String, dynamic> ru = _rules(
    '{"few":{"and":[{"eq":["v",0]},{"eq":[{"mod":["i",10]},[2,4]]},'
    '{"neq":[{"mod":["i",100]},[12,14]]}]},'
    '"many":{"or":[{"and":[{"eq":["v",0]},{"eq":[{"mod":["i",10]},0]}]},'
    '{"and":[{"eq":["v",0]},{"eq":[{"mod":["i",10]},[5,9]]}]},'
    '{"and":[{"eq":["v",0]},{"eq":[{"mod":["i",100]},[11,14]]}]}]},'
    '"one":{"and":[{"eq":["v",0]},{"eq":[{"mod":["i",10]},1]},'
    '{"neq":[{"mod":["i",100]},11]}]}}',
  );

  // ar: `eq` with a flat [start,end] range applied to mod n 100.
  final Map<String, dynamic> ar = _rules(
    '{"few":{"eq":[{"mod":["n",100]},[3,10]]},'
    '"many":{"eq":[{"mod":["n",100]},[11,99]]},'
    '"one":{"eq":["n",1]},"two":{"eq":["n",2]},"zero":{"eq":["n",0]}}',
  );

  // pl: nested and/or with mod ranges and a neq(i, 1).
  final Map<String, dynamic> pl = _rules(
    '{"few":{"and":[{"eq":["v",0]},{"eq":[{"mod":["i",10]},[2,4]]},'
    '{"neq":[{"mod":["i",100]},[12,14]]}]},'
    '"many":{"or":[{"and":[{"eq":["v",0]},{"neq":["i",1]},'
    '{"eq":[{"mod":["i",10]},[0,1]]}]},'
    '{"and":[{"eq":["v",0]},{"eq":[{"mod":["i",10]},[5,9]]}]},'
    '{"and":[{"eq":["v",0]},{"eq":[{"mod":["i",100]},[12,14]]}]}]},'
    '"one":{"and":[{"eq":["i",1]},{"eq":["v",0]}]}}',
  );

  // es: uses the `e` exponent operand (many for large compact values).
  final Map<String, dynamic> es = _rules(
    '{"many":{"or":[{"and":[{"eq":["e",0]},{"neq":["i",0]},'
    '{"eq":[{"mod":["i",1000000]},0]},{"eq":["v",0]}]},'
    '{"neq":["e",[0,5]]}]},"one":{"eq":["n",1]}}',
  );

  // fr (same tree as pt): `many` is keyed before `one`.
  final Map<String, dynamic> fr = _rules(
    '{"many":{"or":[{"and":[{"eq":["e",0]},{"neq":["i",0]},'
    '{"eq":[{"mod":["i",1000000]},0]},{"eq":["v",0]}]},'
    '{"neq":["e",[0,5]]}]},"one":{"eq":["i",[0,1]]}}',
  );

  // Expected plural categories per CLDR rules for each locale.
  // The en/ru trees equal plural_utils_test.dart's `pluralsDefault`/
  // `pluralsRu`; values already covered there are omitted here.
  final Map<String, Map<num, String>> expected = <String, Map<num, String>>{
    'en': <num, String>{
      5: 'other',
      11: 'other',
    },
    'ru': <num, String>{
      0: 'many',
      10: 'many',
      25: 'many',
      1000000: 'many',
      0.5: 'other',
      2.0: 'few',
    },
    'ar': <num, String>{
      0: 'zero',
      1: 'one',
      2: 'two',
      3: 'few',
      6: 'few',
      10: 'few',
      11: 'many',
      15: 'many',
      99: 'many',
      100: 'other',
      101: 'other',
    },
    'pl': <num, String>{
      0: 'many',
      1: 'one',
      2: 'few',
      3: 'few',
      5: 'many',
      12: 'many',
      22: 'few',
      100: 'many',
      101: 'many',
    },
    'es': <num, String>{
      0: 'other',
      1: 'one',
      2: 'other',
      1000000: 'many',
      1500000: 'other',
      2000000: 'many',
    },
  };

  final Map<String, Map<String, dynamic>> trees =
      <String, Map<String, dynamic>>{
    'en': en,
    'ru': ru,
    'ar': ar,
    'pl': pl,
    'es': es,
  };

  group('getPluralCategory', () {
    for (final MapEntry<String, Map<num, String>> loc in expected.entries) {
      final Map<String, dynamic> tree = trees[loc.key]!;
      for (final MapEntry<num, String> c in loc.value.entries) {
        test('${loc.key}: ${c.key} => ${c.value}', () {
          expect(getPluralCategory(tree, c.key), c.value);
        });
      }
    }

    test('empty rules falls back to English (one/other)', () {
      expect(getPluralCategory(<String, dynamic>{}, 1), 'one');
      expect(getPluralCategory(<String, dynamic>{}, 0), 'other');
      expect(getPluralCategory(<String, dynamic>{}, 2), 'other');
    });

    test('c/e exponent operand is 0 for plain numbers', () {
      // es `many` needs e == 0 and i a multiple of 1e6 (or a compact e > 5,
      // which a plain number never has).
      expect(getPluralCategory(es, 3000000), 'many');
      expect(getPluralCategory(es, 1500000), 'other');
      expect(getPluralCategory(es, 0.5), 'other');
    });

    // fr/pt: the data lists `many` before `one`; CLDR order must still test
    // `one` first, as JS `_testChoice` does on a `one#...|#...` template.
    test('classes are tested in CLDR order, not JSON key order', () {
      expect(fr.keys.toList(), <String>['many', 'one']);
      expect(getPluralCategory(fr, 0.5), 'one');
      expect(getPluralCategory(fr, 0.01), 'one');
      expect(getPluralCategory(fr, 0), 'one');
      expect(getPluralCategory(fr, 1), 'one');
      expect(getPluralCategory(fr, 2), 'other');
    });
  });

  group('matchesPluralCategory', () {
    test('evaluates the named class rule only', () {
      expect(matchesPluralCategory(fr, 'one', 0.5), true);
      expect(matchesPluralCategory(fr, 'many', 0.5), false);
      expect(matchesPluralCategory(fr, 'many', 1000000), true);
      expect(matchesPluralCategory(fr, 'many', 1), false);
      expect(matchesPluralCategory(fr, 'one', 2), false);
    });

    test('a class with no rule never matches', () {
      expect(matchesPluralCategory(fr, 'few', 3), false);
      expect(matchesPluralCategory(fr, 'other', 3), false);
    });

    test('empty rules falls back to English', () {
      expect(matchesPluralCategory(<String, dynamic>{}, 'one', 1), true);
      expect(matchesPluralCategory(<String, dynamic>{}, 'one', 0), false);
    });
  });

  // `inrange`/`notin` do not appear in any bundled locale (the bundled data
  // emits `eq` with flat ranges instead), so no per-locale test reaches these
  // branches. The engine still supports them with a nested range list
  // (`[[start,end]]`); these synthetic trees exercise that shape directly.
  group('getPluralCategory inrange/notin (synthetic trees)', () {
    // mod n 100 falling inside a nested [[start,end]] range.
    final Map<String, dynamic> inrange = _rules(
      '{"few":{"inrange":[{"mod":["n",100]},[[3,10]]]},'
      '"many":{"inrange":[{"mod":["n",100]},[[11,99]]]}}',
    );

    // notin against a range list mixing a [start,end] pair and a bare number.
    final Map<String, dynamic> notin = _rules(
      '{"many":{"notin":[{"mod":["n",10]},[[0,1],5]]}}',
    );

    final Map<num, String> inrangeExpected = <num, String>{
      0: 'other',
      2: 'other',
      3: 'few',
      10: 'few',
      11: 'many',
      99: 'many',
      100: 'other', // mod 100 == 0
      103: 'few', // mod 100 == 3
      111: 'many', // mod 100 == 11
    };
    for (final MapEntry<num, String> c in inrangeExpected.entries) {
      test('inrange: ${c.key} => ${c.value}', () {
        expect(getPluralCategory(inrange, c.key), c.value);
      });
    }

    final Map<num, String> notinExpected = <num, String>{
      0: 'other', // mod 10 == 0, in [0,1] -> notin false
      1: 'other', // in [0,1]
      2: 'many', // mod 10 == 2, not in {[0,1],5}
      5: 'other', // equals bare 5
      10: 'other', // mod 10 == 0
      23: 'many', // mod 10 == 3
    };
    for (final MapEntry<num, String> c in notinExpected.entries) {
      test('notin: ${c.key} => ${c.value}', () {
        expect(getPluralCategory(notin, c.key), c.value);
      });
    }
  });

  // `is`/`isnot`/`within` are the legacy CLDR operators (`n is 1`,
  // `n within 2..4`). No bundled locale emits them — the data uses `eq`/`neq`
  // instead — but the engine ports them from PluralUtils.js so future/legacy
  // data evaluates. These synthetic trees exercise the branches directly.
  group('getPluralCategory is/isnot/within (synthetic trees)', () {
    // `is` = scalar equality (never a range), unlike `eq`.
    final Map<String, dynamic> isTree = _rules(
      '{"one":{"is":["n",1]},"two":{"is":[{"mod":["n",10]},2]}}',
    );
    final Map<num, String> isExpected = <num, String>{
      1: 'one',
      2: 'two',
      12: 'two', // mod 10 == 2
      0: 'other',
      3: 'other',
    };
    for (final MapEntry<num, String> c in isExpected.entries) {
      test('is: ${c.key} => ${c.value}', () {
        expect(getPluralCategory(isTree, c.key), c.value);
      });
    }

    // `isnot` = scalar inequality.
    final Map<String, dynamic> isnotTree = _rules(
      '{"many":{"isnot":["i",0]}}',
    );
    final Map<num, String> isnotExpected = <num, String>{
      0: 'other', // i == 0 -> isnot false
      1: 'many',
      5: 'many',
      0.5: 'other', // i == 0
    };
    for (final MapEntry<num, String> c in isnotExpected.entries) {
      test('isnot: ${c.key} => ${c.value}', () {
        expect(getPluralCategory(isnotTree, c.key), c.value);
      });
    }

    // `within` tests an [operand, rangeList] pair like `inrange`'s pair form,
    // but as a continuous range (fractional values may match; `inrange` is
    // integer-only). Nested [[start,end]] range list.
    final Map<String, dynamic> withinTree = _rules(
      '{"few":{"within":[{"mod":["n",100]},[[3,10]]]}}',
    );
    final Map<num, String> withinExpected = <num, String>{
      2: 'other',
      3: 'few',
      10: 'few',
      11: 'other',
      103: 'few', // mod 100 == 3
    };
    for (final MapEntry<num, String> c in withinExpected.entries) {
      test('within: ${c.key} => ${c.value}', () {
        expect(getPluralCategory(withinTree, c.key), c.value);
      });
    }
  });

  // `eq`/`neq` with a list rhs that is NOT a flat [start, end] pair: a scalar
  // set (3+ elements) or a nested [[start, end], ...] range list. No bundled
  // locale emits these shapes. Expected values are those of upstream
  // PluralUtils.js (run in node): `eq` treats a 3+ list as a set, and `neq`
  // is its negation.
  group('getPluralCategory eq/neq list rhs (synthetic trees)', () {
    // Scalar set of 3 values — length != 2, so not a flat range.
    final Map<String, dynamic> setTree = _rules(
      '{"few":{"eq":["n",[2,4,6]]}}',
    );
    final Map<num, String> setExpected = <num, String>{
      1: 'other',
      2: 'few',
      4: 'few',
      6: 'few',
      3: 'other',
      8: 'other',
    };
    for (final MapEntry<num, String> c in setExpected.entries) {
      test('eq set: ${c.key} => ${c.value}', () {
        expect(getPluralCategory(setTree, c.key), c.value);
      });
    }

    // Nested [[start, end]] range list.
    final Map<String, dynamic> nestedTree = _rules(
      '{"few":{"eq":["n",[[2,4]]]}}',
    );
    final Map<num, String> nestedExpected = <num, String>{
      1: 'other',
      2: 'few',
      3: 'few',
      4: 'few',
      5: 'other',
    };
    for (final MapEntry<num, String> c in nestedExpected.entries) {
      test('eq nested range: ${c.key} => ${c.value}', () {
        expect(getPluralCategory(nestedTree, c.key), c.value);
      });
    }

    // `neq` is the negation of `eq`, so the same set {2,4,6} is excluded and
    // values between its members (3) are not.
    final Map<String, dynamic> neqTree = _rules(
      '{"many":{"neq":["n",[2,4,6]]}}',
    );
    final Map<num, String> neqExpected = <num, String>{
      2: 'other',
      4: 'other',
      1: 'many',
      3: 'many',
      6: 'other',
    };
    for (final MapEntry<num, String> c in neqExpected.entries) {
      test('neq set: ${c.key} => ${c.value}', () {
        expect(getPluralCategory(neqTree, c.key), c.value);
      });
    }
  });

  // JS quirks kept for parity. Expected values are those of upstream
  // PluralUtils.js (run in node).
  group('PluralFncs JS parity', () {
    test('fraction digits beyond 2^53 round as a JS number', () {
      // JS parseInt yields a double, so the 17-digit fraction rounds to ...68
      final Map<String, num> ops =
          fncs.calculateNumberDigits(0.12345678901234569);
      expect(ops['v'], 17);
      expect(ops['f'], 12345678901234568);
      expect(ops['t'], 12345678901234568);
      expect(fncs.mod(<dynamic>['f', 10], ops), 8);
    });
    test('mod by zero is 0 even for a missing operand', () {
      expect(fncs.mod(<dynamic>['x', 0], <String, num>{'n': 1}), 0);
    });
    test('mod of a missing operand is NaN', () {
      expect(
          fncs.mod(<dynamic>['x', 10], <String, num>{'n': 1})!.isNaN, isTrue);
    });
  });
}
