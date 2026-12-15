# ILibDurationFmt Implementation Plan

## Overview

This document describes the pure-Dart implementation of ILib duration formatting.
It documents data inputs, architecture, the plural-choice engine, the clock-style
integration with `ILibDateFmt`, native digits, and RTL handling. The file mirrors
the structure used in the datefmt/numfmt conversion plans and is intended as a
developer reference for maintenance and future conversions.

### Data used
- `ilib.data.sysres` — localized duration template strings (year/month/week/day/
  hour/minute/second/millisecond) and separators
- `ilib.data.plurals` — CLDR plural rule tree for the locale (used to select the
  correct plural form of each template)
- `ilib.data.localeinfo` — locale defaults (script, clock, digits style, native digits)
- `ilib.data.dateformats` — gregorian time templates, used only for `style: 'clock'`
- `ilib.data.scripts` — script direction (read via `ILibScriptInfo`) for RTL marker

### Scope
- Text style: format a duration as text (e.g. `1 year, 2 months`)
- Clock style: format hours/minutes/seconds as a clock (e.g. `1y 1m 1w 1d 1:01:01`)
- Length variants: `short`, `medium`, `long`, `full`
- Plural selection driven by the locale's CLDR plural rules
- Native digits substitution and RTL marker insertion

> History: This replaced the JS interop calls in `lib/ilib_durationfmt.dart`
> (`ILibJS.instance.evaluate('new DurationFmt(...).format(...)')`) with a pure-Dart
> implementation. All classes are now pure Dart.

---

## Architecture

### Data flow

```
ILibDurationFmt constructor
  ├── ILibLocaleInfo → script, clock, digitsStyle, native digits
  ├── medium→short downgrade unless script ∈ {Latn, Grek, Cyrl}
  ├── ILibLoader.getLocaleData(locale)
  │     ├── ['ilib.data.sysres']    → template strings + separators
  │     ├── ['ilib.data.plurals']   → CLDR plural rule tree
  │     └── ['ilib.data.dateformats'] → gregorian time templates (clock style)
  ├── _buildComponents(sysres, length) → per-length template set
  ├── ILibScriptInfo(script) → scriptDirection (ltr/rtl)
  └── style == 'clock'? build 3 ILibDateFmt instances (HM, HMS, MS)

format(components)   // components is an ILibDateOptions
  ├── iterate component list (reverse: smallest → largest)
  ├── skip null / 0 values
  ├── _formatChoice(template, n, mappedNum) → plural pick + {num} substitution
  ├── join with separator (finalSeparator before last item at 'full' length)
  ├── clock style: append ILibDateFmt output (HMS / HM / MS)
  └── prepend U+200F if scriptDirection == 'rtl'
```

### File structure

```
lib/
├── ilib_durationfmt.dart      ← formatter + options
├── internal/plural_utils.dart  ← CLDR plural-rule evaluation (matchesPluralCategory)
├── ilib_datefmt.dart          ← reused for clock-style time rendering
├── ilib_scriptinfo.dart       ← script direction lookup
├── ilib_localeinfo.dart       ← script/clock/digits defaults
└── flutter_ilib.dart          ← export
```

---

## Implementation (by layer)

### Step 1: Template selection (`_buildComponents`)

Purpose: pick the correct duration template string for each time unit at the
chosen length.

`getSysres(defaultKey, [namedKey])` mirrors the JS `sysres.getString(str, key)`:
- if `namedKey` given and present in sysres → use it
- else if `defaultKey` present in sysres → use it
- else → return `defaultKey` literally (JS fallback to the source string)

The four length tables (`short`/`medium`/`long`/`full`) and their named-key
overrides (e.g. `durationShortMonths`, `durationMediumYears`, `durationLongDays`)
are copied verbatim from `DurationFmt.js`. `finalSeparator` is only non-empty at
`full` length.

**medium downgrade**: JS forces `medium → short` when the locale script is not
Latin, Greek, or Cyrillic. Same check applied in the constructor.

### Step 2: Plural-choice engine (`_formatChoice` + `internal/plural_utils.dart`)

Plural-rule evaluation lives in `lib/internal/plural_utils.dart` (stateless:
`matchesPluralCategory`/`getPluralCategory`/`loadPlurals` plus the const `fncs`
rule primitives). The formatter loads its rules with `loadPlurals(locale)`; the
template-choice logic (`_formatChoice` + `_testChoice`) stays in
`ilib_durationfmt.dart` and calls `matchesPluralCategory(rules, limit, n)` per
plural-class limit.

Duration templates are choice strings: `"limit1#string1|limit2#string2|..."`.
- `|` splits choices; the first `#` splits `limit` from `string`.
- `limit` is one of: an exact number (`1`), a range (`2-4`), a CLDR plural class
  name (`one`/`two`/`few`/`many`/`other`), or empty (catch-all default).
- `{num}` in the selected string is replaced with the (digit-mapped) number.

Selection in `_formatChoice` mirrors the non-Intl path of JS
`IStringFmt.formatChoice`: the limits are tested **in template order** by
`_testChoice` (port of JS `IStringFmt._testChoice`) and the **first applicable
limit wins**; an empty limit is the default when none applies. `_testChoice`
handles `<=`/`>=`/`<`/`>` bounds, a CLDR class (`zero`…`many` →
`matchesPluralCategory`, i.e. `getValue(ruleset[limit], operands)`), `other`
(always true), a range `2-4`, or an exact integer. The numeric limits (bounds,
range, exact integer) compare the **signed** number, so `-1` matches `<0` but not
`1`; only the CLDR class limits use the plural operands, which are absolute
values (from the iLib branch `fix/formatchoice-negative-numbers`, not yet in
`development`).

Plural classes are never collapsed to a single category first: the template's
own limit order decides, as in JS. The bundled data keys classes
alphabetically (`many` before `one`), so `getPluralCategory(rules, n)` (a
convenience, not used by the formatter) tests the classes in CLDR order `zero,
one, two, few, many` rather than JSON key order; if two rules ever overlap, the
earlier CLDR class wins, matching a `one#…|many#…|#…` template.

The rules come from `ilib.data.plurals` for the locale
(loaded via `loadPlurals(locale)`, which falls back to the built-in English
`pluralsDefault`). `loadPlurals` reads the **most specific locale file** that has
plural rules (`ILibLoader.getMostSpecificLocaleValue`), not the deep-merged
locale data, as JS `_testChoice` reads `plurals_{lang}_{region} ||
plurals_{lang}`: deep-merging rule trees would give pt-PT's `one` both pt's
`eq: i = 0..1` and its own `and: i = 1, v = 0`, and the first key would win.
pt-PT is currently the only bundled region file with its own rules. `lib/internal/plural_utils.dart` is a 1:1 port of upstream
`js/lib/PluralUtils.js` (iLib `development`, post-v15.0.0 — the module extracted
from IString.js together with its rule-evaluation fixes, the fallback-path CLDR
fixes, the two-value set encoding and `neq` = `!eq`); `PluralFncs` (the `fncs`
instance) mirrors
`PluralUtils._fncs` (JS `is` → `isOp`):
- `calculateNumberDigits` computes the CLDR operands `n, i, v, f, w, t, c, e` on
  the absolute value. `c`/`e` are the CLDR **compact** decimal exponent (`1.2c6`
  for "1.2M"), so they are always 0 for a plain number. A decimal printed in
  exponential notation (`1.5e-9`) is first expanded by `expandExponential`
  (→ `0.0000000015`, so `i = 0`, `v = 10`). `w`/`t` equal `v`/`f` (a number
  carries no trailing zeros).
- a class rule is evaluated via `getValue` and tested for JS truthiness; a class
  with no rule never matches.
- `matchRangeContinuous`: nested `[lo, hi]` entries are ranges; top-level numbers
  are a set, except exactly two numbers (`[2,4]`) form the range `lo..hi`. A CLDR
  range `a..b` is a set of **integers**, so a fractional value never matches it;
  only `within` (CLDR's continuous range) passes `continuous: true`. A two-value
  *set* (e.g. gd `n = 2,12`) is written by iLib's `genplurals.js` as one-value
  ranges `[[2,2],[12,12]]`, so it is not read as the range 2..12; the bundled
  da/fr/si rules (`0,1`) use this encoding. Their `ilib.data.plurals` was taken
  from iLib `development` (`js/data/locale/*/plurals.json`); regenerating
  `assets/locale/` from v15.0.0 reverts it to the old `[0,1]` form.
- `eq` with a string operand and a list rhs tests the **named operand** (e.g.
  `{"eq":["i",[0,1]]}` checks `i` ∈ 0..1, so fr 1.5 is `one`).
- `neq` is the negation of `eq` for every range shape.

Upstream tests are ported 1:1 in `test/internal/plural_utils_test.dart`; the
Dart-only bundled-locale and synthetic-operator trees live in
`test/internal/plural_utils_extra_test.dart`. The bundled `ilib.data.plurals` tree
is authoritative.

### Step 3: Clock style (reuse `ILibDateFmt`)

JS builds three `DateFmt` instances (`time: 'hm' | 'hms' | 'ms'`) with the
locale's default clock, then — **after construction** — rewrites the HM and HMS
instances' templates with `template.replace(/hh?/, 'H')` so hours render as
24-hour, no-padding regardless of the locale's default clock:

```js
this.timeFmtHM.template = this.timeFmtHM.template.replace(/hh?/, 'H');
this.timeFmtHM.templateArr = this.timeFmtHM._tokenize(this.timeFmtHM.template);
```

`_buildClockFmt(time)` reproduces this flow rather than pre-computing templates:
1. construct the `ILibDateFmt` with the locale-default clock (`time: 'hm' |
   'hms' | 'ms'`) — reusing DateFmt's own template lookup, not re-parsing
   `dateformats` in DurationFmt
2. for `hm`/`hms`: take the rendered `getTemplate()`, apply
   `replaceFirst(RegExp('hh?'), 'H')`, and re-construct the DateFmt with that
   fixed `template`
3. for `ms`: return the instance unchanged (no hour token to munge)

> `replaceFirst`, not `replaceAll` — JS `String.replace(/hh?/, 'H')` has no `g`
> flag, so it replaces only the first match. (In practice each time template has
> one hour token, but this keeps parity exact.)
>
> Doing the munge **after** construction (as JS does) rather than selecting the
> `'24'` clock section is also what makes 12h locales correct: some locales
> (e.g. `en`) override the `'24'` section with padded `HH:mm`, which would yield
> `01:01`. Mungeing the default-clock template (`h:mm` → `H:mm`) yields the
> JS-correct `1:01` across both 12h and 24h locales.

`format()` picks HMS when `hour` and `second` are present, HM when only `hour`,
else MS.

### Step 4: Native digits + RTL

- native digits: enabled when `useNative == true`, or `useNative == null` and
  `localeinfo.digitsStyle == 'native'`. `_mapDigits` maps `0x30..0x39` to the
  locale's native digit string.
- RTL: if `ILibScriptInfo(script).getScriptDirection() == 'rtl'`, prepend
  `U+200F` (RIGHT-TO-LEFT MARK) to the result, matching JS.

---

## Intentional API differences from JS

| JS API | Dart API | Reason |
|--------|----------|--------|
| `fmt.format({year:1, ...})` — plain object | `fmt.format(ILibDateOptions(year: 1, ...))` | Dart needs a typed carrier; `ILibDateOptions` already has all the fields (incl. `week`) and matches the existing test call sites |
| `getLocale()` returns a `Locale` | `getLocale()` returns a `String` | Consistent with the other converted classes |

---

## Verification

```bash
# Main JS-mirrored suite
flutter test test/durfmt/durfmt_test.dart
flutter test test/durfmt/durfmt2_test.dart

# Per-locale suites
flutter test test/durfmt/durfmt_am_ET_test.dart
flutter test test/durfmt/durfmt_ar_SA_test.dart
flutter test test/durfmt/durfmt_az_Latn_AZ_test.dart
flutter test test/durfmt/durfmt_ha_Latn_NG_test.dart
flutter test test/durfmt/durfmt_km_KH_test.dart
flutter test test/durfmt/durfmt_or_IN_test.dart
flutter test test/durfmt/durfmt_si_LK_test.dart
flutter test test/durfmt/durfmt_sw_KE_test.dart

# Full project regression
./execute_test.sh
```

Coverage exercised by the ported tests:
- length × style matrix (short/medium/long/full × text/clock)
- singular vs plural forms across many locales (en, de, fr, zh, bg, bs, …)
- clock overflow without wrapping (`36:65:66`)
- clock with missing minutes/seconds (`1:00`)
- native-digit locales (bn, mr, as, ur, …) and RTL (ur)
- medium→short downgrade for non-Latn/Grek/Cyrl scripts

---

## Important notes

1. `ilib.data.plurals` is the source of truth for plural selection — do not
   hardcode English rules; `pluralsDefault` (`one` = `i == 1 and v == 0`) is only
   a last-resort fallback when a locale ships no plural tree.
2. Clock hours are munged **after** DateFmt construction (default-clock template
   with `replaceFirst hh?→H`), **not** by selecting the `'24'` clock section
   (which is padded in some locales). This mirrors JS. See Step 3.
3. `finalSeparator` is only applied at `full` length, before the last unit.
4. Components are iterated smallest→largest and prepended, matching JS build order.
5. Read all data via `ILibLoader.instance.getLocaleData()`; script direction via
   `ILibScriptInfo`; do not add ad-hoc file reads.

---

## References

- JS source: `iLib/js/lib/DurationFmt.js`, `iLib/js/lib/IString.js` (`formatChoice`
  → `_formatChoice`; v15.0.0), `iLib/js/lib/PluralUtils.js` (`_fncs`, `loadPlurals`,
  `plurals_default`; `development`, post-v15.0.0)
- Dart source: `lib/ilib_durationfmt.dart`
- Reused: `lib/ilib_datefmt.dart`, `lib/ilib_scriptinfo.dart`, `lib/ilib_localeinfo.dart`
- Locale data: `assets/locale/*` (`ilib.data.sysres`, `ilib.data.plurals`,
  `ilib.data.dateformats`)
