# calculator Specification

## Purpose

Evaluates arithmetic and scientific expressions, and deterministic Spanish/English math phrases, into a single formatted result with clean errors and no network or AI dependency.

## Requirements

### Requirement: Canonical expression evaluation
The engine SHALL evaluate a canonical expression grammar with decimal and scientific-notation numbers, `+`, `-`, `*`, `/`, `^`, unary sign, `!` factorial, parentheses, implicit multiplication (`2(3+4)`, `2pi`), constants `pi` and `e`, and a modulo operator. It MUST apply standard operator precedence, left associativity for equal-precedence operators except `^`, which is right-associative (`2^3^2` = `2^(3^2)` = `512`). Evaluation MUST be pure and MUST NOT use `eval`, network access, or AI providers.

#### Scenario: Precedence and parentheses
- **WHEN** the user enters `2+3*4` and `(2+3)*4`
- **THEN** the results are `14` and `20` respectively

#### Scenario: Implicit multiplication and constants
- **WHEN** the user enters `2(3+4)` and `2pi`
- **THEN** the canonical results are `14` and `6.28318530718` (12 significant digits, per the result-formatting requirement)

#### Scenario: Unary sign and power
- **WHEN** the user enters `-2^2` and `(-2)^2`
- **THEN** the results are `-4` and `4` respectively

#### Scenario: Power is right-associative
- **WHEN** the user enters `2^3^2`
- **THEN** the result is `512` (parsed as `2^(3^2)`)

#### Scenario: Factorial and combinations
- **WHEN** the user enters `5!` or `nCr(5,2)` / `nPr(5,2)` using the function syntax defined by the implementation
- **THEN** the results are `120`, `10`, and `20` respectively

### Requirement: Scientific functions and angle conversion
The engine SHALL provide `sqrt`, `cbrt`, `abs`, `round`, `floor`, `ceil`, `min`, `max`, `mod`, `ln`, `log` (base 10), `exp`, trigonometric and inverse trigonometric functions (`sin`, `cos`, `tan`, `asin`, `acos`, `atan`), hyperbolic and inverse hyperbolic functions (`sinh`, `cosh`, `tanh`, `asinh`, `acosh`, `atanh`), and factorial/combinatorics operations. Trigonometric functions MUST evaluate in radians. The engine MUST support the following exact angle syntax:
- A postfix degree marker `°` (and the keyword `grados`/`degrees` in the phrase layer) converts a degrees value to radians before it is used by a trigonometric function (for example `sin(30°)` evaluates `sin(pi/6)`).
- The function `rad(x)` converts degrees to radians (for example `rad(30)` is `pi/6`).
- The function `deg(x)` converts radians to degrees (for example `deg(asin(1))` is `90`).

Functions with invalid domains (for example `sqrt(-1)`, `ln(0)`, `asin(2)`, `1/0`) MUST produce a calculator error rather than a numeric result.

#### Scenario: Roots and logarithms
- **WHEN** the user enters `sqrt(81)`, `cbrt(27)`, `ln(e)`, and `log(1000)`
- **THEN** the results are `9`, `3`, `1`, and `3` respectively

#### Scenario: Trigonometry with degrees
- **WHEN** the user enters `sin(30°)` (or the supported `sin(30 grados)` / `sin(30 degrees)` phrase)
- **THEN** the canonical result is `0.5`

#### Scenario: Explicit angle conversion functions
- **WHEN** the user enters `deg(asin(1))` and `rad(30)`
- **THEN** the canonical results are `90` and `0.523598775598` respectively

#### Scenario: Domain errors
- **WHEN** the user enters `sqrt(-1)`, `ln(0)`, or `1/0`
- **THEN** the engine returns a calculator error with a clean reason and no numeric result

### Requirement: Percentage semantics
The engine SHALL evaluate a trailing `%` as the value divided by 100 when used as a standalone value or with `*` or `/` (for example `50%` is `0.5`, `200*10%` is `20`). For binary `+` and `-` whose right operand is a percentage, the engine MUST apply calculator semantics: add or subtract that percentage of the left operand (for example `100+10%` is `110`, `100-10%` is `90`). Percentage phrases `X% of Y`, `X% de Y`, `X percent of Y`, and `X por ciento de Y` MUST evaluate to `X/100 * Y`.

#### Scenario: Standalone and multiplicative percentage
- **WHEN** the user enters `50%` and `200*10%`
- **THEN** the results are `0.5` and `20` respectively

#### Scenario: Additive percentage
- **WHEN** the user enters `100+10%` and `100-10%`
- **THEN** the results are `110` and `90` respectively

#### Scenario: Percentage-of phrase
- **WHEN** the user enters `20% de 150` or `20 percent of 150`
- **THEN** the result is `30`

### Requirement: Deterministic natural-language math phrases (Spanish and English)
The engine SHALL normalize supported Spanish and English math phrases into the canonical expression grammar using data-driven phrase tables with longest-match resolution, without AI or network access. Supported phrases MUST cover at least: `cuánto es` / `cuanto es` / `what is` / `calculate` prefixes; word operators (`más`/`plus`, `menos`/`minus`, `por`/`times`, `entre`/`dividido por`/`divided by`); `elevado a` / `to the power of`; postfix squares and cubes (`al cuadrado`, `al cubo`, `squared`, `cubed`); `mitad de`/`half of`, `doble de`/`double`, `triple de`/`triple`; `raíz cuadrada de`/`square root of`, `raíz cúbica de`/`cube root of`; spelled-out numbers in Spanish and English; the percentage phrases above; and `grados`/`degrees` as the degree marker. Accent and case variants MUST normalize to the same result. Longest-match MUST resolve overlapping phrases (for example `por ciento` before `por`).

#### Scenario: Spanish math phrases
- **WHEN** the user enters `cuanto es 2 mas 2`, `cuánto es la mitad de 4`, `2 al cuadrado`, `2 al cubo`, `2 elevado a la 2`, or `20 por ciento de 150`
- **THEN** the results are `4`, `2`, `4`, `8`, `4`, and `30` respectively

#### Scenario: Spelled-out numbers and English phrases
- **WHEN** the user enters `cuánto es dos más dos`, `what is two plus two`, `half of 4`, `2 squared`, and `square root of 81`
- **THEN** the results are `4`, `4`, `2`, `4`, and `9` respectively

#### Scenario: Accent and case normalization
- **WHEN** the user enters `CUÁNTO ES 2 MÁS 2` or mixes accented and unaccented spellings
- **THEN** the phrase resolves to the same expression and result as its lowercase unaccented form

#### Scenario: Ambiguous words use longest match
- **WHEN** the input contains `por ciento` in Spanish
- **THEN** it is parsed as percent rather than as multiplication followed by an unrelated token

#### Scenario: Non-math text is not consumed
- **WHEN** the user enters ordinary app-search text such as `calc`, `ter`, or a phrase the phrase tables do not recognize
- **THEN** no calculator result is produced and app search proceeds unchanged

### Requirement: Canonical normalized-expression serialization
The engine SHALL render the normalized expression used in calculator `subtitle` and `id` deterministically. Canonical serialization MUST preserve evaluation semantics: it MUST insert parentheses whenever replacing implicit multiplication with explicit `*` would otherwise change precedence. Canonical serialization MUST use lowercase ASCII function names and no whitespace, except that infix `mod` MUST have surrounding spaces to keep it distinct from adjacent identifiers (for example, `pi mod pi`); no implicit multiplication (an implicit multiplication is rendered with an explicit `*`); operators `+ - * / ^ % !` as written, unary minus as `-`, parentheses and argument commas with no spaces, number literals with no leading `+`, no redundant leading zeros, no trailing fractional zeros, and lowercase `e` exponent without `+` (for example `2.50` → `2.5`, `1E+3` → `1e3`), constants `pi`/`e` lowercase, postfix degree markers as `°`, and percent as `%` attached to its operand. Phrase lowering MUST emit canonical tokens with these rules: `X% de Y` / `X% of Y` / `X por ciento de Y` → `X%*Y`; `mitad de X` / `half of X` → `X/2`; `doble de X` / `double X` → `X*2`; `triple de X` / `triple X` → `X*3`; `X al cuadrado` / `X squared` → `X^2`; `X al cubo` / `X cubed` → `X^3`; `X elevado a Y` / `X to the power of Y` → `X^Y`; `raíz cuadrada de X` / `square root of X` → `sqrt(X)`; `raíz cúbica de X` / `cube root of X` → `cbrt(X)`; `sin(30 grados)` / `sin(30 degrees)` → `sin(30°)`; spelled-out numbers → decimal literals. For a calculator error item, the error `id` uses the canonical serialization of the lowered token stream (for example `calc:error:2+*3`).

#### Scenario: Spanish phrase canonical output
- **WHEN** the user enters `cuanto es 2 mas 2`
- **THEN** the calculator item `subtitle` is `2+2` and its `id` is `calc:2+2`

#### Scenario: English function phrase canonical output
- **WHEN** the user enters `square root of 81`
- **THEN** the calculator item `subtitle` is `sqrt(81)` and its `id` is `calc:sqrt(81)`

#### Scenario: Implicit multiplication canonical output
- **WHEN** the user enters `2(3+4)`
- **THEN** the calculator item `subtitle` is `2*(3+4)` and its `id` is `calc:2*(3+4)`

#### Scenario: Canonical serialization preserves implicit multiplication precedence
- **WHEN** the user enters `6/2(1+2)`
- **THEN** the calculator item `subtitle` is `6/(2*(1+2))`, its `id` is `calc:6/(2*(1+2))`, and its result is `1`

#### Scenario: Percentage phrase canonical output
- **WHEN** the user enters `20% de 150`
- **THEN** the calculator item `subtitle` is `20%*150` and its `id` is `calc:20%*150`

#### Scenario: Degree phrase canonical output
- **WHEN** the user enters `sin(30 grados)`
- **THEN** the calculator item `subtitle` is `sin(30°)` and its `id` is `calc:sin(30°)`

### Requirement: Calculator input recognition and output
The engine SHALL classify calculator input with this exact rule. After phrase lowering, a query is **calculator-like** only if every token belongs to the calculator token/phrase vocabulary — numbers; operators (`+`, `-`, `*`, `/`, `^`, `mod`), postfix `!`, `%` and the degree marker `°`; recognized function and constant names (`sqrt`, `cbrt`, `abs`, `round`, `floor`, `ceil`, `min`, `max`, `mod`, `ln`, `log`, `exp`, trigonometric/inverse/hyperbolic names, `nCr`, `nPr`, `rad`, `deg`, `pi`, `e`); parentheses `(` and `)`; the argument comma `,`; and recognized math phrases — and it contains at least one calculator signal: digit, number word, operator, function, constant, percent, degree marker, or an unmatched closing parenthesis `)`. Ordinary text such as `calc` or `ter`, and unknown identifiers such as `foo(1)` (an identifier that is not a recognized function or constant), are not calculator-like and produce no calculator item. For calculator-like input:
- A complete, valid expression or phrase produces a calculator result item.
- A parse failure whose only error is expecting an operand/primary or a closing delimiter at end-of-input is **incomplete** and MUST produce no calculator item (examples: `2+`, `2*`, `sin(`, `(2+3`, `2++`).
- Any other parse or evaluation failure (unexpected token not at end-of-input, unmatched closing delimiter such as `)`, wrong function arity/argument count such as `sqrt(1,2)` or `sin()`, division by zero, domain error, overflow/out-of-range) MUST produce a clean calculator error item (examples: `2+*3`, `)`, `sqrt()`, `sqrt(1,2)`, `1/0`, `sqrt(-1)`).
- The calculator SHALL never crash, hang, or block app results from being returned.

#### Scenario: Valid expression produces a calculator result
- **WHEN** the user types `12*(3+4)`
- **THEN** the query result includes a calculator item before app results with the result value

#### Scenario: Incomplete input while typing produces no item
- **WHEN** the user has typed `2+`, `sin(`, `(2+3`, or `2++`
- **THEN** no calculator item is produced, app search remains responsive, and the panel does not show a misleading numeric or error result

#### Scenario: Complete-looking invalid calculation shows a clean error
- **WHEN** the user enters `2+*3`, `)`, `sqrt()`, or `sqrt(1,2)`, or a valid expression that fails evaluation such as `1/0` or `sqrt(-1)`
- **THEN** the panel shows a clean calculator error reason and Enter does not copy a numeric result

#### Scenario: Non-calculator text produces no calculator item
- **WHEN** the user enters `calc`, `ter`, or an unknown identifier call such as `foo(1)`
- **THEN** no calculator item is produced and app search proceeds unchanged

### Requirement: Result formatting and precision
The engine SHALL compute with `f64` and format finite results with this exact algorithm. A result is in range when it is zero (including `-0`, normalized to `0`) or `1e-9 ≤ |value| < 1e15`; non-finite values, values with `|value| < 1e-9` and nonzero, and values with `|value| ≥ 1e15` MUST be reported as a clean out-of-range calculator error rather than a number. For an in-range result, round to **12 significant decimal digits using round-half-away-from-zero**, render as a plain decimal string with a dot decimal separator, no grouping separators, no exponent notation, a leading `0` for values with magnitude below 1, and no trailing fractional zeros or trailing decimal point. This canonical string is `copyValue` and the basis for display. The engine MUST NOT perform locale-aware display formatting; that presentation concern belongs to the shell.

#### Scenario: Floating-point noise is hidden
- **WHEN** the user enters `0.1+0.2`
- **THEN** the canonical result and `copyValue` are `"0.3"`

#### Scenario: Repeating and irrational results
- **WHEN** the user enters `1/3` and `sqrt(2)`
- **THEN** the canonical results are `"0.333333333333"` and `"1.41421356237"` respectively

#### Scenario: Large and small finite results
- **WHEN** the user enters `1e12` and `1e-20`
- **THEN** `1e12` yields `"1000000000000"` and `1e-20` yields a clean out-of-range calculator error

#### Scenario: Range boundary
- **WHEN** the user enters `1e15`
- **THEN** the engine returns a clean out-of-range calculator error

#### Scenario: Canonical engine format
- **WHEN** the engine returns a finite result with a fraction and a large integer part
- **THEN** the canonical result string uses a dot decimal separator, no grouping separators, and no unnecessary trailing zeros

#### Scenario: Non-finite result
- **WHEN** an expression overflows or produces a non-finite value
- **THEN** the engine returns a clean calculator error rather than a `nan`/`inf` string
