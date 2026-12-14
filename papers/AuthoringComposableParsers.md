# What a Grammar Author Has to Write

Working paper · [Authoring evaluation, round two][issue] · [Companion program][files]

## Abstract

Can a CoD author move a commitment point or change the shape of a recursive list as locally as a Megaparsec author can? We compare the edits, the reusable machinery they require and the diagnostics they produce. One CoD prototype builds rules with three infix operators. A second lets each call choose its own argument policy in the typed expression loop. The two compose in one reader. Their accepted trees and selected failure observations agree with Megaparsec 9.8.3 on the fixtures below. The compact choice rule survives the comparison. The costs of defining a new terminal, passing a value into a later rule and reporting a type mismatch still differ substantially.

## Read the grammar first

Here is an input to both readers. The second line has an illegal parameter. Both readers must resume at the third.

```text
cost nested() = f(strict((x <+> y) * k), g(x <+> y * z,),)
cost committed(x) = a
let other = h(a <+> (b <+> c), (x <+> y) <+> z)
```

The author needs to convey three rules at once.

* A declaration starts with `cost name()`, `cost name` or `let name`, then `=`. In the `cost` forms an opening parenthesis after the declared name commits to an empty parameter list.
* Calls in the expression can nest. Names beginning with `s` use strict lists. Other names permit a final comma after an argument. The first byte is a deliberately simple stand-in for a value-dependent policy.
* The input vocabulary supplies the rank and associativity of `<+>`. A change of vocabulary must reach expressions inside arguments as well as top-level expressions.

### Megaparsec

The full head production in the [edited Haskell reader][infix] captures the start for the enclosing declaration. `keyword` and `lexeme` consume following trivia. The identifier supplies the result.

```haskell
costHead :: Monad m => Bool -> Parser m (Int, ByteString)
costHead underscores = do
    first <- getOffset
    let cost = keyword underscores (Bytes.pack "cost")
        bind = keyword underscores (Bytes.pack "let")
        opener = lexeme (byte '(')
        closer = lexeme (byte ')')
        equals = lexeme (byte '=')
        name = lexeme (label "declaration name" (identifier underscores))
        named = cost *> name
        nullary = try (named <* opener) <* closer
    value <- (nullary <|> named <|> bind *> name) <* equals
    pure (first, value)
```

### CoD

This is the full [proposed rule builder][heads]. The [caller][infix] records the start and reads the resulting name span on success. The builder returns a rule in the grammar owner `G`. No input cursor, diagnostic or output destination enters this definition.

```cod
export func heading(ref identifiers:const IdentifierRule in G) -> ref const NameRule in G where {owner G} {
    const ref name = declaration_name(identifiers);
    val cost <- CostWord:Marker;
    val bind <- LetWord:Marker;
    val opener <- Open:Marker;
    val closer <- Close:Marker;
    val equals <- Equal:Marker;
    const ref named = cost *> name;
    const ref nullary = trying(named <* opener) <* closer;
    return (nullary <|> named <|> bind *> name) <* equals
}
```

Read the last three lines of either production. The asterisk faces the discarded operand. The result of each alternative is the name. The parentheses around the alternatives put the equals sign outside the choice. Removing the `let` branch leaves both of the other productions alone. The cost of adding a new keyword differs. Haskell applies an existing parser to a spelling at the use. The CoD author also edits the `Marker` enum and its interpreter to associate `LetWord` with `"let"`. That cost belongs to the comparison.

**What runs.** The [CoD v0.4.0 fixity rules][fixity] allow a module to define these families. The booter only implements a fixed subset. On this build it rejects the direct source, beginning at `func (*>)`. A [test adapter][expand] checks these three declarations and rewrites the builder expressions to the corresponding named CoD calls. It never sees the input declarations being parsed. CoD checking and execution both use the expanded source. Native support for this notation remains unverified.

```cod
infix left 650 (*>)
infix left 650 (<*)
infix left 600 (<|>)
```

Without the notation the last two lines read

```cod
const ref nullary = after(trying(after(named, opener)), closer);
return after(either(either(nullary, named), before(bind, name)), equals)
```

The local operators have ordinary eager operands. Each operand constructs a rule. During parsing the choice node uses [`ordered_choice` from `pcl`][pcl] to run the left child first and decide whether to try the right child. This matters because a consumed failure must stop the choice. The [Boolean family in `monad`][monad] cannot encode that decision. The module defines its own `(<|>)` and selects no conflicting family.

### Moving one parenthesis

The full [infix fixture][input] numbers bytes from zero. On `cost committed(x) = a` the following edits leave **every accepted tree** unchanged.

| Scope | Haskell | CoD proposal | Failure in both readers |
| --- | --- | --- | --- |
| Through the opener | `try (named <* opener) <* closer` | `trying(named <* opener) <* closer` | Expected `)` at `x`, byte 271 |
| Through the closer | `try (named <* opener <* closer)` | `trying(named <* opener <* closer)` | Expected `=` at `(`, byte 270 |

With the wider scope, the failed closer rewinds the whole nullary head. The plain name then succeeds and the shared equals parser encounters the opening parenthesis. The placement of the closing parenthesis in the *grammar source* controls which error a user sees. A comparison of successful inputs alone would miss that change.

A second edit removes `*> name` from the last branch, leaving a keyword where the choice needs a name. Both implementations reject it. GHC 9.10.3 points to `bind` and reports `()` versus `ByteString`. The checked booter reports `operand checking failed (code 2)` at the outer `either` in the expansion. A useful diagnostic for a native implementation would point to the written branch and name both `Marker` and `NameRule`. The adapter cannot establish that behavior.

## A value chooses a recursive rule

The [Haskell call production][reference] used ``expr `sepBy` lexeme (byte ',')``. Here is the revised production. The name has already been parsed, so the author can select the list combinator directly.

```haskell
call first nameSpan name = do
    void (lexeme (byte '('))
    let items = if Bytes.head name == 's' then sepBy else sepEndBy
    arguments <- items expr (lexeme (byte ','))
    void (label "closing parenthesis" (byte ')'))
    past <- getOffset
    horizontalSpace
    pure (Call (Span first past) nameSpan name arguments)
```

In the [CoD baseline][atom], a successful opener sets `step.name_past` and `step.call`. The [loop][loop] then decides whether another argument is mandatory. No grammar callback in that path can change the decision. With the experimental [library patch][library], the author changes the corresponding branch in one production and its imports. The [paired diff][grammar] includes every change to those clients.

```cod
val opener <- named_head(names, input, run, issue, head);
if (opener == (Absent:OptionalMatch)) { name_node(output, head.first, head.past) };
if (opener == (Present:OptionalMatch)) {
    val allow_trailing <- input[head.first] != utf8_byte("s", 0:UInt64);
    open_call(step, head.past, allow_trailing)
}
```

The CoD fragment ends at the decision. The [typed builder][builder] still supplies three actions to start an argument list, append a child and build a call. Other actions build terms, groups and binary expressions. A reader must follow those definitions to see where a `Call` comes into existence. Megaparsec keeps the children, delimiter, final span and node construction together. In return, the CoD loop can suspend the enclosing expression without asking the grammar author to write a resumption procedure.

The prototype records the policy on **each pending list**. Before the first argument, either policy admits an empty list. After a comma, only the permissive policy allows an empty failure followed by a real closing token to finish the list. No child is appended on that path. A consumed failure inside an argument still propagates. Reusing a level for another list resets its policy. A single global flag would have to restore the outer decision after `strict(f(x,),y)` and `f(strict(x),)`.

The [19-line fixture][lists] exercises both nesting orders, reuse at sibling depth, whitespace, bad commas, a missing operand and a later declaration. The original strict grammar publishes three declarations and recovers sixteen errors. The mixed grammar publishes nine and recovers ten. Both reject `f(x,,y)`. In the strict version the next item must be a term. In the permissive version the failing position also admits a closing parenthesis. The additional expectation is observable even though the language membership of that input did not change.

## Which operators belong where?

The three operators in the **host grammar** build a `NameRule`. In contrast, the **input operator** `<+>` is data in the reader’s vocabulary. The checked booter runs the latter directly through the public expression algorithm. The [full patch][infix] supplies a spelling helper, reuses a symbolic-run scanner and maps the selected table entry to the existing binary AST operation. The Haskell reader uses `makeExprParser` with a parser for the same spelling. The test covers the designated tokens. It makes no assertion about arbitrary runs of punctuation.

| Input inside or outside a call | Left-associative `<+>` below `*` | Right-associative `<+>` above `*` |
| --- | --- | --- |
| `a <+> b <+> c` | `(a <+> b) <+> c` | `a <+> (b <+> c)` |
| `a <+> b * c` | `a <+> (b * c)` | `(a <+> b) * c` |

Each table accepts eight declarations and recovers two, including a missing right operand inside a call. The final generated declaration nests 32 calls around a chain of 32 power operations. It exercises pending work at both levels. [Earlier stack measurements][round1] concern the baseline. This experiment checks grammar changes and resulting trees.

## What should move into the library?

| Change | Megaparsec 9.8.3 | Current CoD experiment |
| --- | --- | --- |
| Move the commitment point | Move a parenthesis in one expression | Same edit in the proposed source, then expand for the booter |
| Choose a list from the parsed name | Select between existing combinators | One atom branch and imports after changing the loop and publishing a helper |
| Add a third form with a new keyword | Add a local binding and alternative | Add the alternative, a marker and its matching case |
| Use a different result type | Compose parsers at the new type | The prototype only retains one name span. Another result requires more implementation work |

The [complete CoD module][heads] includes the node representation, four builders, terminal matching, the recursive interpreter and four small procedures that pass ordinary formals to synchronous callbacks. The grammar owner holds the nodes. Each invocation supplies fresh source, run, diagnostic and output arguments. An abandoned branch may have filled the scratch name. Every successful path overwrites it and the caller publishes only after the expression and line succeed. Arbitrary semantic actions with observable writes would need their own publication discipline.

We would keep the explicit boundary around `trying` and test a reusable typed rule library next. A new spelling should be a grammar value. A rule returning a byte count should be usable by the next production without extending a central interpreter. The [counted input][counted] and [ordered alternatives][choices] provide two tests. Extract one counted rule for two sites with different limits, then add an alias branch returning an existing result type. Compare the edits needed outside the new productions, including diagnostics and ownership. Repeat the recovery edit under the separate [tooling caller][tooling]. These comparisons remain open.

## Reproduction

Run [check.sh][runner] against a built `cod-seed` checkout containing [d1b01a6][source]. The script takes the library and clients from a Git archive, copies the checked booter to a private temporary prefix and uses the checkout’s matching providers, runtime and Clang. It does not change the installed library. The observed run used Linux, the checked [58076d8 build][boot], Bash, GNU patch, Python 3, GHC 9.10.3, Megaparsec 9.8.3 and parser-combinators 1.3.0. Make the two packages visible to GHC and allow a 64 MiB stack limit for the harness.

```sh
bash papers/examples/grammar-authoring/check.sh /path/to/cod-seed
```

The baseline runs first. After the library patch the unchanged `IndexedCosts` client must still give 25 successful observations. The runner then applies the two client edits in order. [CoD][codtrace] reports the selected diagnostics in source order and traverses the output after closing the parse region. [Haskell][hstrace] reverses the accepted declaration sequence to match the CoD file links. The traces compare names, declaration and expression spans, node kinds, operators, call head boundaries and child order, plus the offending byte offset and expected set on the selected failures. Independent checks pin the rejected declarations, the two grouping changes and the location and expectation change under the wider attempt.

## Conclusion

The strongest case for custom infix notation is the scope of commitment. In this grammar a reader can see exactly what may be retried. The list experiment also shows where a library can give a decision back to the production while keeping the pending work private. Both results depend on a closed vocabulary and a small set of result shapes. Megaparsec still makes a wider range of changes locally and reports a more useful type mismatch in this trial. We have yet to establish comparable ergonomics across dependent sequencing, extension and recovery.

The [evaluation][issue] remains open. Performance is secondary. The LLVM optimization comparison is deferred until `cfe` can compile the matched workloads.

[issue]: https://github.com/e-wrks/cod-effects/issues/10
[files]: examples/grammar-authoring/
[infix]: examples/grammar-authoring/infix.diff
[heads]: examples/grammar-authoring/Heads.cod.in
[fixity]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/Source.md#user-defined-infix-fixity
[expand]: examples/grammar-authoring/expand.py
[monad]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/libraries/Monad.md#operation-families
[input]: examples/grammar-authoring/infix.cost
[reference]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/Reference.hs#L150-L161
[atom]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/CostAtom.cod
[loop]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/booter/library/pcl/Expressions.cod#L658-L774
[library]: examples/grammar-authoring/library.diff
[grammar]: examples/grammar-authoring/grammar.diff
[builder]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/CostParser.cod#L22-L46
[lists]: examples/grammar-authoring/arguments.cost
[round1]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/Evaluation.md
[counted]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/transfer-manifest/InlineFrame.cod#L14-L51
[choices]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/transfer-manifest/Manifest.cod#L50-L90
[tooling]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/Tooling.cod#L31-L48
[runner]: examples/grammar-authoring/check.sh
[source]: https://github.com/e-wrks/cod-seed/commit/d1b01a664b1e607550512e3cf616690217733445
[boot]: https://github.com/e-wrks/cod-seed/commit/58076d8e2be3e831b1923a5367ac234e179cda7a
[codtrace]: examples/grammar-authoring/Trace.cod
[hstrace]: examples/grammar-authoring/Trace.hs
[pcl]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/libraries/Parser.md
