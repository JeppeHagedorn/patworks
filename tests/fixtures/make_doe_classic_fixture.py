"""Reference designs for DOEFractionalFactorialTest, DOEResponseSurfaceDesignsTest
and DOEDesignTest (fractional factorial, central composite, Box-Behnken).

An independent pure-Python construction (standard library only) of the designs
that patworks.doe.design builds natively. It follows the published definitions,
not the PATworks code:

* two-level fractional factorials from generator words and their defining
  relation: Finney (1945); Box and Hunter (1961), Technometrics 3, 311-351;
* face-centered central composite designs: Box and Wilson (1951);
* Box-Behnken designs: Box and Behnken (1960), Technometrics 2, 455-475,
  Table 4 (designs 1-10), block tables transcribed here from the paper.

The alias structure is found by comparing the columns of the realised design
(two effects are aliased when their columns are equal or opposite), not by the
group algebra the MATLAB code uses.

Row order ("standard order", which fixes the run IDs of a plan):
* two-level factorial: binary counting, first factor slowest, -1 before +1;
* central composite: the 2^p factorial, then -e_k, +e_k for k = 1..p;
* Box-Behnken: blocks in the order of Table 4 for the tabulated sizes (3-7,
  9-12, 16), inside a block the two-level factorial of its factors with the
  first listed factor slowest. Every other size uses all pairs (i, j), i < j,
  in lexicographic order.

JSON layout. Design rows are strings over "-", "0", "+" (one character per
factor).
* FractionalFactorial entries also hold the alias structure: Terms (main
  effects X1.., then two-factor interactions Xi:Xj, i < j), Generator (for
  each term the product of base letters whose base-design column equals the
  term's column, with a leading "-" when it is the opposite column and "1"
  for the constant column; found by trying every subset of base letters),
  Chains (the alias chain of each term, one string per term, signs relative
  to the first member), DefiningRelation (words sorted by length, then factor
  indices) and Resolution (0 = full factorial, no defining word).
* BoxBehnken entries all have the same keys, so that MATLAB's jsondecode
  returns one struct array. For the tabulated sizes they hold the variances
  of the estimates from Table 5c of the paper (see paper_values); for the
  other sizes those keys are null.
* BoxBehnkenExample holds the worked example of Table 6 of the paper.

Run from the repository root:
    python3 tests/fixtures/make_doe_classic_fixture.py
"""
import json
from fractions import Fraction
from itertools import combinations
from pathlib import Path

ALPHABET = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"

GENERATORS = [
    "a b ab",                       # 2^(3-1) III
    "a b c",                        # full 2^3
    "a b c abc",                    # 2^(4-1) IV
    "a b c ab ac",                  # 2^(5-2) III
    "a b c d abcd",                 # 2^(5-1) V
    "a b c d abc bcd",              # 2^(6-2) IV
    "a b c d bcd acd",              # 2^(6-2) IV, another pair of generators
    "a b c ab ac bc abc",           # 2^(7-4) III, saturated
    "a b c d bcd acd abc abd",      # 2^(8-4) IV
    "a b c -abc",                   # the other half fraction
    "a b -ab c abc",                # signed word in the middle
    "b a ab",                       # single letters out of order
    "ab ac bc",                     # no single-letter word: 8 runs, 4 distinct
    "a b ab ab",                    # two identical columns: resolution II
    "c a b abc",                    # single letters out of order, four factors
    "ab b a",                       # generated word first
    "a b c d e f abcdef",           # 2^(7-1) VII, 64 runs
]

TABLE4 = {
    3: [(1, 2), (1, 3), (2, 3)],
    4: [(1, 2), (3, 4), (1, 4), (2, 3), (1, 3), (2, 4)],
    5: [(1, 2), (3, 4), (2, 5), (1, 3), (4, 5), (2, 3), (1, 4), (3, 5), (1, 5), (2, 4)],
    6: [(1, 2, 4), (2, 3, 5), (3, 4, 6), (1, 4, 5), (2, 5, 6), (1, 3, 6)],
    7: [(4, 5, 6), (1, 6, 7), (2, 5, 7), (1, 2, 4), (3, 4, 7), (1, 3, 5), (2, 3, 6)],
    9: [(1, 4, 7), (2, 5, 8), (3, 6, 9), (1, 2, 3), (4, 5, 6), (7, 8, 9),
        (1, 5, 9), (3, 4, 8), (2, 6, 7), (1, 6, 8), (2, 4, 9), (3, 5, 7),
        (1, 4, 7), (2, 5, 8), (3, 6, 9)],
    10: [(2, 6, 7, 10), (1, 2, 5, 10), (2, 3, 7, 8), (2, 4, 6, 9), (1, 8, 9, 10),
         (3, 4, 5, 10), (1, 4, 7, 8), (3, 5, 7, 9), (1, 3, 6, 9), (4, 5, 6, 8)],
    11: [(3, 7, 8, 9, 11), (1, 4, 8, 9, 10), (2, 5, 9, 10, 11), (1, 3, 6, 10, 11),
         (1, 2, 4, 7, 11), (1, 2, 3, 5, 8), (2, 3, 4, 6, 9), (3, 4, 5, 7, 10),
         (4, 5, 6, 8, 11), (1, 5, 6, 7, 9), (2, 6, 7, 8, 10)],
    12: [(1, 2, 5, 7), (2, 3, 6, 8), (3, 4, 7, 9), (4, 5, 8, 10), (5, 6, 9, 11), (6, 7, 10, 12),
         (1, 7, 8, 11), (2, 8, 9, 12), (1, 3, 9, 10), (2, 4, 10, 11), (3, 5, 11, 12), (1, 4, 6, 12)],
    16: [(1, 2, 6, 9), (3, 4, 8, 11), (5, 10, 13, 14), (7, 12, 15, 16),
         (2, 3, 7, 10), (1, 4, 5, 12), (6, 11, 14, 15), (8, 9, 13, 16),
         (2, 5, 6, 13), (4, 7, 8, 15), (1, 9, 10, 14), (3, 11, 12, 16),
         (3, 6, 7, 14), (1, 5, 8, 16), (2, 10, 11, 15), (4, 9, 12, 13),
         (1, 3, 13, 15), (2, 4, 14, 16), (5, 7, 9, 11), (6, 8, 10, 12),
         (4, 6, 10, 16), (3, 5, 9, 15), (1, 7, 11, 13), (2, 8, 12, 14)],
}
HALF_FRACTION = {11}
BOX_BEHNKEN_SIZES = [3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 16]

# Box and Behnken (1960), Table 4 (design number, block size s, center points
# n0) and Table 5c (constants A, B, C1, C2, D1, D2 of the variances and
# covariances of the estimates, in units of sigma^2). "balanced": the incomplete
# block design is balanced (one associate class), so C2 and D2 are not used.
PAPER = {
    3:  dict(number=1,  s=2, n0=3,  balanced=True,  t5c=("1/8",  "1/4",     "-1/16",   "0",       "1/4",  "0")),
    4:  dict(number=2,  s=2, n0=3,  balanced=True,  t5c=("1/12", "1/8",     "-1/48",   "0",       "1/4",  "0")),
    5:  dict(number=3,  s=2, n0=6,  balanced=True,  t5c=("1/16", "1/12",    "-1/96",   "0",       "1/4",  "0")),
    6:  dict(number=4,  s=3, n0=6,  balanced=False, t5c=("1/24", "17/216",  "-10/216", "-1/216",  "1/16", "1/8")),
    7:  dict(number=5,  s=3, n0=6,  balanced=True,  t5c=("1/24", "1/16",    "-1/144",  "0",       "1/8",  "0")),
    9:  dict(number=6,  s=3, n0=10, balanced=False, t5c=("1/40", "1/30",    "-1/120",  "-1/720",  "1/16", "1/8")),
    10: dict(number=7,  s=4, n0=10, balanced=False, t5c=("1/64", "17/512",  "1/512",   "-7/512",  "1/16", "1/32")),
    11: dict(number=8,  s=5, n0=12, balanced=True,  t5c=("1/80", "1/48",    "-1/600",  "0",       "1/32", "0")),
    12: dict(number=9,  s=4, n0=12, balanced=False, t5c=("1/64", "23/1024", "-9/1024", "-1/1024", "1/32", "1/16")),
    16: dict(number=10, s=4, n0=12, balanced=False, t5c=("1/96", "41/3072", "-7/3072", "-1/3072", "1/32", "1/16")),
}

# Box and Behnken (1960), Table 6: the worked example on design No. 2 (four
# factors, three blocks of eight runs and one center point), rows in the order
# printed, and the coefficients the paper reports for the full quadratic model
# in the order b0; b1..b4; b12 b13 b14 b23 b24 b34; b11 b22 b33 b44.
EXAMPLE_ROWS = [
    "--00", "+-00", "-+00", "++00", "00--", "00+-", "00-+", "00++", "0000",
    "-00-", "+00-", "-00+", "+00+", "0--0", "0+-0", "0-+0", "0++0", "0000",
    "0-0-", "0+0-", "0-0+", "0+0+", "-0-0", "+0-0", "-0+0", "+0+0", "0000"]
EXAMPLE_Y = [84.7, 93.3, 84.2, 86.1, 85.7, 96.4, 88.1, 81.8, 93.8,
             89.4, 88.7, 77.8, 80.9, 80.9, 79.8, 86.8, 79.0, 87.3,
             86.1, 87.9, 85.1, 76.4, 79.7, 92.5, 89.4, 86.9, 90.7]
EXAMPLE_COEFFICIENTS = [90.6, 1.93, -1.96, 1.13, -3.68, -1.68, -3.83, 0.95, -1.68, -2.63, -4.25,
                        -1.42, -4.33, -2.24, -2.58]
EXAMPLE_RESIDUAL_SS = 126.71


def two_level(k):
    """Rows of the 2^k factorial as tuples of -1/+1, first factor slowest."""
    return [tuple(1 if (i >> (k - 1 - c)) & 1 else -1 for c in range(k)) for i in range(2 ** k)]


def text(row):
    return "".join("+" if v > 0 else "-" if v < 0 else "0" for v in row)


# ---- fractional factorial -------------------------------------------------
def words(generators):
    out = []
    for token in generators.split():
        sign = -1 if token[0] == "-" else 1
        letters = token.lstrip("+-")
        out.append((sign, [ALPHABET.index(c) for c in letters]))
    return out


def fractional(generators):
    w = words(generators)
    k = 1 + max(max(letters) for _, letters in w)
    rows = []
    for base in two_level(k):
        row = []
        for sign, letters in w:
            value = sign
            for letter in letters:
                value *= base[letter]
            row.append(value)
        rows.append(tuple(row))
    return rows


def product_column(rows, factors):
    column = []
    for row in rows:
        value = 1
        for f in factors:
            value *= row[f]
        column.append(value)
    return tuple(column)


def base_words(generators, rows):
    """For every main effect and two-factor interaction, the base-letter word
    whose column in the 2^k base design equals (or is opposite to) the term's
    column in the realised design. By search over all subsets of base letters."""
    k = 1 + max(max(letters) for _, letters in words(generators))
    base = two_level(k)
    column_of = {}
    for size in range(k + 1):
        for subset in combinations(range(k), size):
            column_of[product_column(base, subset)] = "".join(ALPHABET[c] for c in subset) or "1"
    p = len(rows[0])
    out = []
    for term in [(j,) for j in range(p)] + list(combinations(range(p), 2)):
        column = product_column(rows, term)
        if column in column_of:
            out.append(column_of[column])
        else:
            out.append("-" + column_of[tuple(-v for v in column)])
    return out


def alias_structure(rows):
    """By enumeration on the design itself (no group algebra): two effects are
    aliased when their columns are equal or opposite."""
    p = len(rows[0])
    n = len(rows)
    terms = [(j,) for j in range(p)] + list(combinations(range(p), 2))
    name = lambda t: ":".join("X%d" % (f + 1) for f in t) if t else "Intercept"
    columns = {t: product_column(rows, t) for t in terms}
    ones = tuple([1] * n)
    classes = []                                   # each: list of (sign, term)
    for t in [()] + terms:
        column = ones if t == () else columns[t]
        for members in classes:
            reference = ones if members[0][1] == () else columns[members[0][1]]
            if column == reference:
                members.append((1, t)); break
            if column == tuple(-v for v in reference):
                members.append((-1, t)); break
        else:
            classes.append([(1, t)])
    chain_of = {}
    for members in classes:
        chain = name(members[0][1])
        for sign, t in members[1:]:
            chain += (" + " if sign > 0 else " - ") + name(t)
        for _, t in members:
            chain_of[t] = chain
    defining = []
    for size in range(1, p + 1):
        for subset in combinations(range(p), size):
            column = product_column(rows, subset)
            if column == ones:
                defining.append(name(subset))
            elif column == tuple([-1] * n):
                defining.append("-" + name(subset))
    resolution = min((d.count(":") + 1 for d in defining), default=0)
    return [name(t) for t in terms], [chain_of[t] for t in terms], defining, resolution


# ---- central composite ----------------------------------------------------
def central_composite(p):
    rows = two_level(p)
    for k in range(p):
        for value in (-1, 1):
            rows.append(tuple(value if c == k else 0 for c in range(p)))
    return rows


# ---- Box-Behnken ----------------------------------------------------------
def box_behnken_blocks(k):
    if k in TABLE4:
        return TABLE4[k]
    return list(combinations(range(1, k + 1), 2))


def box_behnken(k):
    rows = []
    for members in box_behnken_blocks(k):
        size = len(members)
        if k in HALF_FRACTION:                      # 2^(5-1), I = +x1x2x3x4x5
            runs = []
            for base in two_level(size - 1):
                last = 1
                for v in base:
                    last *= v
                runs.append(base + (last,))
        else:
            runs = two_level(size)
        for run in runs:
            row = [0] * k
            for position, factor in enumerate(members):
                row[factor - 1] = run[position]
            rows.append(tuple(row))
    return rows


def paper_values(k):
    """Variances and covariances (in units of sigma^2) of the least-squares
    estimates of the full quadratic model with the paper's n0 center points,
    from the constants of Table 5c (Table 5a gives the formulas):
      V(b0) = 1/n0; V(b_i) = A; V(b_ij) = D1 or D2;
      Cov(b_ii, b_jj) = C1 or C2, plus 1/(s^2 n0);
      V(b_ii) = B + 1/(s^2 n0) for the partially balanced designs, and
      B + C1 + 1/(s^2 n0) for the balanced ones. The second form follows from
      the paper's worked example for design 2 (p. 468):
          b11 = (1/8)(1033.6) - (1/48)(4095.2) - 90.6/2 = -1.416,
      where 1033.6 = {11y} and 4095.2 is the sum of {jjy} over all four
      factors, the first included (1033.6 + 1010.3 + 1027.0 + 1024.3). So for
      a balanced design b_ii = B{iiy} + C1 sum over all j {jjy} - y0/s, the
      coefficient of {iiy} is B + C1, and V(b_ii) = B + C1 + 1/(s^2 n0).
    Table 5a prints Cov(b0, b_ii) = -1/(s^2 n0); from b0 = y0 and the term
    -y0/s of b_ii it is -V(y0)/s = -1/(s n0). That value is not stored here
    (the MATLAB test uses the closed form -1/(s n0)).
    Which factor pairs take the second value is not stored: the test compares
    the sorted distinct values. The numbers are exact rationals written as
    doubles; Table5c keeps the printed fractions."""
    info = PAPER[k]
    a, b, c1, c2, d1, d2 = (Fraction(v) for v in info["t5c"])
    center = Fraction(1, info["s"] ** 2 * info["n0"])
    interaction = sorted({d1} if info["balanced"] else {d1, d2})
    covariance = sorted({c1 + center} if info["balanced"] else {c1 + center, c2 + center})
    quadratic = b + center + (c1 if info["balanced"] else 0)
    return {"Design": info["number"], "BlockSize": info["s"], "CenterPoints": info["n0"],
            "Balanced": info["balanced"],
            "Table5c": dict(zip(("A", "B", "C1", "C2", "D1", "D2"), info["t5c"])),
            "VarianceIntercept": float(Fraction(1, info["n0"])), "VarianceLinear": float(a),
            "VarianceInteraction": [float(v) for v in interaction],
            "VarianceQuadratic": float(quadratic),
            "CovarianceQuadratic": [float(v) for v in covariance]}


PAPER_KEYS = ["Design", "BlockSize", "CenterPoints", "Balanced", "Table5c", "VarianceIntercept",
              "VarianceLinear", "VarianceInteraction", "VarianceQuadratic", "CovarianceQuadratic"]


def main():
    fixture = {"_comment": "Generated by tests/fixtures/make_doe_classic_fixture.py; see its docstring.",
               "FractionalFactorial": [], "CentralComposite": [], "BoxBehnken": []}
    for generators in GENERATORS:
        rows = fractional(generators)
        terms, chains, defining, resolution = alias_structure(rows)
        fixture["FractionalFactorial"].append({
            "Generators": generators, "Rows": [text(r) for r in rows], "Terms": terms,
            "Generator": base_words(generators, rows),
            "Chains": chains, "DefiningRelation": defining, "Resolution": resolution})
    for p in range(2, 7):
        fixture["CentralComposite"].append({"NumFactors": p, "Rows": [text(r) for r in central_composite(p)]})
    for k in BOX_BEHNKEN_SIZES:
        rows = box_behnken(k)
        entry = {"NumFactors": k, "NumRuns": len(rows), "Tabulated": k in PAPER,
                 "Blocks": [list(b) for b in box_behnken_blocks(k)],
                 "Rows": [text(r) for r in rows]}
        entry.update(dict.fromkeys(PAPER_KEYS))      # null for a size without a table
        if k in PAPER:
            entry.update(paper_values(k))
        assert list(entry) == ["NumFactors", "NumRuns", "Tabulated", "Blocks", "Rows"] + PAPER_KEYS
        fixture["BoxBehnken"].append(entry)
    fixture["BoxBehnkenExample"] = {
        "Rows": EXAMPLE_ROWS, "Y": EXAMPLE_Y, "Coefficients": EXAMPLE_COEFFICIENTS,
        "CoefficientTolerance": 0.006, "ResidualSumOfSquares": EXAMPLE_RESIDUAL_SS}
    target = Path(__file__).with_name("doe_classic_reference.json")
    target.write_text(json.dumps(fixture, indent=1) + "\n", encoding="utf-8")
    print(f"wrote {target} ({target.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
