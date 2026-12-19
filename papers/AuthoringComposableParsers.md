# What a Grammar Author Has to Write

Working paper · [Authoring question][issue] · [Run the two CoD readers][review] · [Earlier experiments][archive]

## Abstract

Can an author change a grammar locally while preserving the meaning of a successful parse and the usefulness of the next error? Two CoD readers test different dependencies. A frame declares how many bytes to read next. An operator declaration changes how the rest of a file parses. In the first reader the author can exchange two rules with a common prefix in one line. In the second, a rejected declaration must disappear before the next statement. A separate four-line experiment shows when automatic retry can hide an error. We test a scoped cut and record what a grammar author would still need from the library.

For the short review, start from a [built cod-seed checkout][review] and run

```sh
bash workloads/pcl.sh
```

Read the manifest changes across the columns. Follow the operator table down the rows. The CoD path needs no Rust or Haskell installation. Judge each change by what the grammar author has to express, repeat and keep consistent. An established library can supply a useful idiom or a counterexample. Keep a new pcl idiom when it makes the complete task clearer. The other programs below answer narrower questions.

## What belongs on a grammar line?

A manifest can define a frame or refer to one. The runner reads the [same file][frames] twice with each [prepared grammar][manifest].

```text
frame first [4]:ABCD
frame first = previous
frame bad [4]:xy
frame ok [0]:
note tip 3:界
copy spare from first
route go -> first
```

Each leaf names the parser interpretation explicitly. The two constructors below carry a size limit and a choice of payload policy. The compositions infer their invocation signatures.

```cod
Parsing::action frameLength = make InlineFrame(limit) in g
Parsing::action payload = make Body(false) in g
Parsing::action isEmpty = make Empty in g {}
action frame = (frameLength >>= payload) <&> isEmpty
action rule = note <|> frame <|> reference <|> copy <|> route
```

The bind supplies the length to the payload reader. The mapper tests the delivered size. A length of zero still reaches the body. A nonempty payload yields false from the mapper and still wins the choice. A rejected length skips the payload reader. A rejected payload skips the mapper. The line must finish before a candidate becomes a published node.

| Author’s task | What to inspect |
| --- | --- |
| Swap frame and reference | With the limit held fixed, both first lines still succeed. The [order expression][swap] is the only edit. |
| Add copy | Reuse reference construction. A new spelling still needs a named rule, a receiver and a position in the choice. |
| Lower the frame limit to three | The first line fails at byte 14. Check the diagnostic text as well as the argument. |
| Keep reading after a short body | The third line lacks a byte at 60. The next frame succeeds at 61 with an empty payload. |
| Count bytes in a UTF-8 payload | The note’s one character occupies three bytes. Check the byte span against the original source. |
| Reuse the grammar | Return one owner with a named `plan` root. Each run borrows the plan with fresh scratch and output. Inspect the result after closing scratch. |

The final column combines reference-first order with the smaller limit. The alias still succeeds. The short body now fails earlier at its length, byte 56. The [separate order check][driver] keeps the original limit so that either change can be judged independently.

The [edit counts][driver] include eight added lines and one removal for copy. Reversing the two operands replaces one line. Reducing the limit replaces two, one for the argument and one for the message. The rule definitions, imports, names and factory occupy the first 76 nonblank lines. The complete reader takes 227, plus two for Node and 197 for the private library support. This last cost matters when moving from a demonstration to a reusable library.

The [result type][node] stores spans. Their contents still need the source revision. The [reader boundary][boundary] supplies the live context, drives rejection and handles cleanup. The author supplies the rule bodies, root, draft, result delivery and line policy. This private implementation uses a nominal marker for Parsing. It does not establish general support for exporting a parser cap.

## A declaration changes the next expression

The [operator reader][operators] tests a dependence that a single bind cannot settle. Each file starts with a fresh vocabulary. Follow the [damaged input][damage] in order.

```text
infixl 6 (+)
infixr 9 (**) junk
x ** y
x + y
infixr 9 (**)
x ** y ** z
f(x,)
ok()
f(x + y ** z, (x + y) ** z)
```

* The second declaration appears complete until the trailing junk at 27. The next line reports an unknown operator at 34. The earlier `+` still works.
* The clean declaration at 55 establishes the right-associative operator. The following tree means `x ** (y ** z)`.
* The missing argument at 75 leaves `ok()` and the last call available. In the last call the first argument groups the exponentiation first. The parentheses in the second argument override precedence.

The grammar initializes an appended row before advancing `run.state.visible`, a [branded prefix length][mark]. A checkpoint can restore that mark cheaply as long as earlier rows remain intact. A failed parse can still have performed I/O or written other storage. The library cannot retract those effects. The [rollback controls][rollback] also test a child that succeeds before its parent rejects and two edits made without moving the cursor.

## Who restores a rejected alternative?

With [ordinary pcl choice][choice], a rejection restores entry even after consumption. This includes the last arm. Keep the farthest diagnostic and the position for recovery separately. On success, including an empty success, stop. Rejection after a completed choice cannot reopen it. A checked departure runs cleanup and propagates.

### When does a group have its own diagnostic?

A single shared checkpoint once lost the inner error in a [stored pair][old-group]. A fresh choice needs its own entry and the evidence for its own alternatives. In the manifest, `frame dispatch ?` should retain both `[` and `=` at byte 15 in either grouping.

### A pair of actions can share the wrong checkpoint

The [small control](examples/Grouping.cod) uses `ab`. The first rule reads both bytes and needs `!`. The next needs `m` at entry. Vary the last rule. Both groupings must visit each arm once and agree on these results.

| Last rule | Cursor | Diagnostic |
| --- | ---: | --- |
| Read a and require r | 0 | `!` at 2 |
| Succeed empty, then require y outside the choice | 0 | `m` and `y` at 0 |
| Read a, then require y outside the choice | 1 | `y` at 1 |

Keeping only the farthest error lost `m` in the second row for the left grouping. The revised comparison retains eligible entry hints separately. A label on a subexpression can still affect which hints survive. The examples establish no general associativity law.

## When should retry stop?

**Proposal for review.** A grammar that accepts arbitrary text as a last alternative can silently accept a broken frame. Match the discriminator first. Apply `cut` to the remaining obligation, including the closing delimiter and any required terminator. Only a rejection escaping that parser becomes committed. A successful cut leaves no switch set for subsequent operations. The enclosing item’s recovery policy decides where to resume. Committing to a rule never publishes its partial result.

The [executable CoD control](examples/Cut.cod) reduces the name to `a` and the payload to at most one byte. Here the author puts the space, target and terminator inside one trailing callback. An absent space after `=` is already an error in the selected rule.

```cod
token("frame a =")
cut() {{
    token(" old")
    end_line()
}}
```

The frame rule selects `[` before checking the length, closing bracket, body and terminator. Both productions use the current parse implicitly. Build the following choice once and install its result as the plan’s reader.

```cod
action rule = frame <|> alias <|> raw
```

The last rule accepts raw text. Put the recovery boundary around that entire choice. Read these four lines, with no final newline.

```text
frame a [x]:x
frame a = old
frame a [1?:x
frame a [1]:x
```

| Scope tested | Registered errors | Published lines |
| --- | --- | ---: |
| Ordinary retry everywhere | None. Raw text wins twice. | 4 |
| Start the frame cut before testing `[` | 9, 22, 38. The valid alias is lost. | 1 |
| Cut just the length | 9. The missing bracket falls through. | 3 |
| Cut the complete suffix after the discriminator | 9, 38. Both good lines survive. | 2 |

Swapping the first two arms or grouping the last two produced the same four events. Replacing the first malformed line by plain text exercised the last arm.

The prototype uses the imported `<|>` operator and a local `cut` procedure. The procedure catches ordinary rejection escaping its callback. It then leaves both choices through a synchronous exit installed by the item reader. The failed call leaves the result slot untouched. The existing `read_lines` handler registers the error and skips the line. A raw success returns zero and still publishes. Cleanup ran before registration in a separate trace. A failing assertion ran cleanup, reached its own handler and left both counts at zero.

**Who writes the extra code?** The rule author adds one block around each selected suffix. The prototype also supplies a guard, an item handler and an adapter to the existing line driver. These should be shared by the library. The private compiler requires a redundant outer installation of `@reject` in the driver. The output check detects any visit to that installation. The prototype uses a fixed line index, one owner for the prepared grammar and scalar replies. It proves neither general loan delivery nor recovery through nested delimiters. The procedure is local to the example. No exported cut has been adopted.

## What the external comparisons tell us

**Megaparsec 9.8.3** tests comparable grammar edits. Its reference arm needs `try` when placed first. The [earlier measurements][baseline] check grouped errors and the `copycat` keyword boundary against separate expectations. A common result is useful where the grammars intend the same outcome. Matching every cursor or API name would defeat this comparison.

**winnow 1.0.5** tests the placement of a cut. In the [signed-number example][signed], the sign can select the number branch before the first digit. A lone `+` on complete input must then fail. On a partial stream it can still need more input. On `+1x`, cutting only the digits leaves a later end check free to reject ordinarily. Include the end check in the cut to keep the failure at 2.

The [JSON array example][json] adds a subtler question. On `[1,]`, a separated list can abandon the comma and failed element as one pair. Cutting the array tail alone leaves the closing-bracket check at 2. Requiring an element after each matched comma moves the failure to 3. Both [numeric variants](examples/Cut.rs) still accept `[]`. These are observations of the remaining input on a complete ASCII string. Winnow’s error mode alone does not prescribe a synchronization token or build a damaged tree.

## Reproducing the comparison

Start with the [CoD-only review][review]. Its two inputs cover the common authoring tasks. The following checks isolate details when a result needs investigation. A built `cod-seed` checkout at the cited revision supplies the checked driver. Run from the root of this paper repository.

```sh
repo=/path/to/cod-seed
bash papers/examples/check-cut.sh "$repo"
```

Expect `9 2 38 1 2 2`. The first four entries are error offset, alias, error offset and frame. The last two are published and registered counts. A raw fallback would print 0. The [driver](examples/check-cut.sh) accepts a prepared private build as its optional second argument.

The optional Rust check uses a temporary package. The reported run used rustc 1.85.1 directly with winnow 1.0.5. It has no role in building the CoD readers.

```sh
work=$(mktemp -d)
cargo new --quiet --vcs none --edition 2021 "$work/placement"
cp papers/examples/Cut.rs "$work/placement/src/main.rs"
(cd "$work/placement" && cargo add 'winnow@=1.0.5' && cargo run --quiet)
rm -r -- "$work"
```

For the full comparisons see [the stored grammar][driver], [operator checkpoints][rollback], [grouping](examples/ParserGrouping.sh), [scoped rejection and decimal entry](examples/dependent-rules/check.sh) and [cleanup](examples/dependent-rules/boundaries.sh). The [earlier paper][archive] preserves the intermediate designs, edit counts and replay instructions at their original revisions.

## Where the authoring work remains

The independent operator reader still spells out its state and source arguments. The prepared reader needs a receiver for each new rule and explicit publication of the result. Its reduced limit still requires a separate message edit. Compare the cost of these steps when the next grammar actually needs them.

Automatic backtracking has a measurable cost. On the [21-declaration fixture][baseline] parser scratch went from 198 requests to 343, including retries and retained expectations. Grammar construction stayed at 17 requests for 301 bytes. Those observations describe storage traffic on that workload. They give no end-to-end timing estimate.

## Conclusion

In these readers the author can reorder alternatives independently of their bodies and let a failed statement surrender its operator definitions. A permissive sibling exposes the limit of automatic retry. The four-line test favors committing only the selected suffix and keeping synchronization at the item boundary. The remaining question is how the same policy should compose when an independently prepared rule returns a value or a loan.

[issue]: https://github.com/e-wrks/cod-effects/issues/10
[review]: https://github.com/e-wrks/cod-seed/blob/611017b8039414bce710cdf2067e5f3431ddc667/workloads/README.md#writing-a-grammar-with-pcl
[swap]: https://github.com/e-wrks/cod-seed/blob/611017b8039414bce710cdf2067e5f3431ddc667/workloads/level-3/parser-authoring/reverse.diff
[manifest]: https://github.com/e-wrks/cod-seed/blob/611017b8039414bce710cdf2067e5f3431ddc667/workloads/level-3/parser-authoring/Reader.cod
[frames]: https://github.com/e-wrks/cod-seed/blob/611017b8039414bce710cdf2067e5f3431ddc667/workloads/level-3/parser-authoring/frames.manifest
[node]: https://github.com/e-wrks/cod-seed/blob/611017b8039414bce710cdf2067e5f3431ddc667/workloads/level-3/parser-authoring/Tree.cod
[boundary]: https://github.com/e-wrks/cod-seed/blob/611017b8039414bce710cdf2067e5f3431ddc667/workloads/level-3/parser-authoring/pcl/Boundary.cod
[driver]: https://github.com/e-wrks/cod-seed/tree/611017b8039414bce710cdf2067e5f3431ddc667/workloads/level-3/parser-authoring
[operators]: https://github.com/e-wrks/cod-seed/blob/611017b8039414bce710cdf2067e5f3431ddc667/workloads/level-3/operator-declarations/Reader.cod
[damage]: https://github.com/e-wrks/cod-seed/blob/611017b8039414bce710cdf2067e5f3431ddc667/workloads/level-3/parser-backtracking/damaged.input
[choice]: https://github.com/e-wrks/cod-lang/blob/0d5c019547da692303443c3df606b473fae533f3/spec/libraries/Parser.md#backtracking-at-choice
[mark]: https://github.com/e-wrks/cod-lang/blob/0d5c019547da692303443c3df606b473fae533f3/spec/libraries/Parser.md#transactional-parsing-state
[rollback]: https://github.com/e-wrks/cod-seed/tree/611017b8039414bce710cdf2067e5f3431ddc667/workloads/level-3/parser-backtracking
[baseline]: https://github.com/e-wrks/cod-seed/tree/3b3d3a78dd1661558f9177a6223914d532fe2d3d/workloads/level-3/parser-authoring
[archive]: https://github.com/e-wrks/cod-effects/blob/585c27b2f45f2e37fc99bfb1d9d3fe3dd987aea3/papers/AuthoringComposableParsers.md
[old-group]: https://github.com/e-wrks/cod-effects/blob/38c114ad53ca61444ffd76446b57a32a098ea91b/papers/AuthoringComposableParsers.md#a-pair-of-actions-can-share-the-wrong-checkpoint
[signed]: https://docs.rs/winnow/latest/winnow/combinator/fn.cut_err.html
[json]: https://docs.rs/crate/winnow/latest/source/examples/json/parser_alt.rs
