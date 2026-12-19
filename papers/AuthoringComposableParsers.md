# What a Grammar Author Has to Write

Working paper · [Authoring question][issue] · [Run the two CoD readers][review] · [Earlier experiments][archive]

## Abstract

Can an author change a grammar locally while preserving the meaning of a successful parse and the usefulness of the next error? Two CoD readers test different dependencies. A frame declares how many bytes to read next. An operator declaration changes how the rest of a file parses. In the first reader the author can exchange two rules with a common prefix in one line. In the second, a rejected declaration must disappear before the next statement. A change to a size limit exposed a diagnostic that still quoted the old bound. A four-line counterexample shows how a permissive alternative hides a payload error after the length reader has returned. Calling `cut()` at the opening bracket preserves that error across the bind. An inner recovery can handle a different failure without committing the enclosing rule.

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
| Lower the frame limit to three | Change the factory argument once. Check the failure at 14 and the limit printed there. |
| Keep reading after a short body | The third line lacks a byte at 60. The next frame succeeds at 61 with an empty payload. |
| Count bytes in a UTF-8 payload | The note’s one character occupies three bytes. Check the byte span against the original source. |
| Reuse the grammar | Return one owner with a named `plan` root. Each run borrows the plan with fresh scratch and output. Inspect the result after closing scratch. |

The final column combines reference-first order with the smaller limit. The alias still succeeds. The short body now fails earlier at its length, byte 56. The [separate order check][driver] keeps the original limit so that either change can be judged independently.

Adding copy [adds eight lines and removes one][driver]. Reversing the operands takes a single edit. [Lowering the limit][limit] also changes one line. The rule definitions, imports, names and factory occupy the first 78 nonblank lines. The complete reader takes 229, plus two for Node and 217 for the private boundary and composition support above the shared primitives. This last cost matters when moving from a demonstration to a reusable library.

The [result type][node] stores spans. Their contents still need the source revision. The [reader boundary][boundary] supplies the live context, drives rejection and handles cleanup. The author supplies the rule bodies, root, draft, result delivery and line policy. This private implementation uses a nominal marker for Parsing. It does not establish general support for exporting a parser cap.

### How many times does the author write a limit?

In the [earlier reader][old-limit], changing the factory argument to 3 made the first frame fail correctly. The error still said `payload length exceeds 65535 bytes`. Only a second edit to the string fixed it.

```cod
val n <- byte_count(self.maximum, "payload length")
```

Here the limit controls both the check and its diagnostic. The frame reader needs only the label. The note reader spells `byte_count(3, "note length", "note")` because it wants `note length` when digits are missing and `note exceeds 3 bytes` on overflow. The [small control][byte-control] checks the message bytes, including the singular unit, and the value in the caller's result slot after failure.

**What did that save?** The author can change the factory argument without leaving an obsolete number in the diagnostic. The [private library][costs] adds 12 lines at the boundary and 38 net in the byte reader. It writes the number into a single local builder only on overflow. On `frame a [65536]:` with a limit of 65,535, the message cost ten extra allocation requests totaling 341 bytes over the literal version. Chained concatenation added sixteen requests totaling 557 bytes. These figures include buffer growth. The generated reader added 12,288 bytes of object text. The grammar's storage requirements stayed the same.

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

With [ordinary pcl choice][choice], an uncommitted rejection restores entry even after consumption. This includes the last arm. Keep the farthest diagnostic and the position for recovery separately. On success, including an empty success, stop. Rejection after a completed choice cannot reopen it. A checked departure runs cleanup and propagates.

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

Consider a file that also allows arbitrary text. In the [four-line reader][four], raw accepts any line and returns zero. The frame rule must decide when a typo deserves a diagnostic instead. These lines have no final newline.

```text
frame a [x]:x
frame a = old
frame a [1]:q
frame a [1]:x
```

The last two frames have identical headers. Their length reader recognizes the opening bracket, calls the ordinary procedure [`cut()`][commit] and eventually returns 1.

```cod
token("frame a [")
cut()
val n <- number(1, "length", "overflow")
token("]")
return n
```

The payload reader then consumes the colon and requires `x`. In the prepared grammar the length and payload belong to different receivers.

```cod
action frame = count >>= body
action rule = frame <|> alias <|> raw
```

| Where the author commits | First line | Second | Third | Fourth |
| --- | --- | --- | --- | --- |
| Nowhere | Raw | Alias | Raw | Frame |
| Before testing the bracket | Error 9 | Error 22 | Error 40 | Frame |
| Guard only the length and closing bracket | Error 9 | Alias | Raw | Frame |
| Call `cut()` after `[` or `=` | Error 9 | Alias | Error 40 | Frame |

The [placement controls][placements] explain the two distinct mistakes. Committing at the common prefix loses the valid alias. Guarding the length alone ends protection too early. With the marker, a payload error still bypasses raw in both groupings. Cleanup sees the old result 41 before the line handler registers each error. Two complete lines publish. The marker itself never skips input or publishes a node.

**Whose choices does the call affect?** Each choice arm remembers the count at entry. The [library][boundary] increments it when the grammar calls `cut()`. A rejection after a change skips that choice's remaining arms. A later choice starts with the new count and can try its own alternatives. For example, a [second cut after q](https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7872041956) can require an exclamation mark in `q!` and still allow a separate `x` payload. A separate decision at the line boundary determines how to recover.

**Where does that count live?** The [first implementation][first-cut] could write `@active.cuts <-:+ 1` directly in the view of the current parse. This worked for actions. But a [low-level choice][direct] could call that same procedure and still retry. It had access to the session alone. Putting one count on the session lets `<|>`, `ordered_choice` and `choice_of_three` share the decision. The library names the existing field with a declared place alias. The selected field determines the alias kind. Built-in addition on `UInt64` supplies the type of `1`.

```cod
export proc cut() -> void {
    var cuts -> @active.run.cuts
    cuts <-:+ 1
}
```

The [earlier compiler][annotations] needed `val var` and either a numeric default or a typed literal. The [private checks][inference] remove those annotations independently and still reject a read-only destination. If ordinary resolution selects a user-defined addition, this private compiler [stops at the update][arithmetic]. The grammar needs no callback or recovery target at the call. The existing private driver still supplies an outer `@reject` that must stay idle. The lower-level tests that construct their own sessions initialize the additional word. Grammar authors using `fresh_run` skip that step.

**Can recovery itself be speculative?** On `[x]?`, an [inner rule][nested] cuts after `[`, registers the missing digit at 1 and recovers through `]`. The outer rule expects `!` at 3. With a fresh commitment scope for the inner item, outer fallback can start at 0, discard the provisional diagnostic and succeed at 4. A deliberate cut in the outer rule preserves the failure at 3 and the inner diagnostic. Both scopes use the same session and procedure. Letting the [inner count leak][isolation] lost the first behavior.

## What the external comparisons tell us

**Megaparsec 9.8.3** tests comparable grammar edits. Its reference arm needs `try` when placed first. The [earlier measurements][baseline] check grouped errors and the `copycat` keyword boundary against separate expectations. A common result is useful where the grammars intend the same outcome. Matching every cursor or API name would defeat this comparison.

**winnow 1.0.5** tests the placement of a cut. In the [signed-number example][signed], the sign can select the number branch before the first digit. A lone `+` on complete input must then fail. On a partial stream it can still need more input. On `+1x`, cutting only the digits leaves a later end check free to reject ordinarily. Include the end check in the cut to keep the failure at 2.

The [JSON array example][json] adds a subtler question. On `[1,]`, a separated list can abandon the comma and failed element as one pair. Cutting the array tail alone leaves the closing-bracket check at 2. Requiring an element after each matched comma moves the failure to 3. Both [numeric variants](examples/Cut.rs) still accept `[]`. These are observations of the remaining input on a complete ASCII string. Winnow’s error mode alone does not prescribe a synchronization token or build a damaged tree.

## Reproducing the comparison

Start with the [CoD-only review][review]. For the permissive sibling and nested recovery, use the [focused replay][replay] in the same cod-seed checkout. The earlier [block experiment][block] used a different third line to test a missing closing bracket. The [current input][four] puts the error after the handoff. Keeping the executable controls with the library lets the paper and the regression suite use the same source.

Run the optional Rust check from this paper repository using a temporary package. The reported run used rustc 1.85.1 directly with winnow 1.0.5. It has no role in building the CoD readers.

```sh
work=$(mktemp -d)
cargo new --quiet --vcs none --edition 2021 "$work/placement"
cp papers/examples/Cut.rs "$work/placement/src/main.rs"
(cd "$work/placement" && cargo add 'winnow@=1.0.5' && cargo run --quiet)
rm -r -- "$work"
```

For the full comparisons see [the stored grammar][driver], [operator checkpoints][rollback], [grouping](examples/ParserGrouping.sh), [scoped rejection and decimal entry](examples/dependent-rules/check.sh) and [cleanup](examples/dependent-rules/boundaries.sh). The [earlier paper][archive] preserves the intermediate designs, edit counts and replay instructions at their original revisions.

## Where the authoring work remains

What happens on `f(a,,g(x,y),,z)`? The strict CoD and Megaparsec readers both diagnosed the first omission and continued with the next line. Neither retained this call. Permitting a trailing comma admits `f(x,)` but does nothing for these two gaps.

The [editing comparison][editing] asked for all five argument positions. A small Megaparsec change preserved the two missing positions as data. Registering both errors made the standard runner return the error bundle. A reduced Chumsky 0.14.2 grammar [recovered at a comma or closing delimiter][recover] and exposed the [partial tree and both diagnostics][result] together. The CoD experiment in the existing atom callback hit the argument progress check. A list reader can observe the next separator or closing delimiter and has more information than an atom does.

In the [tolerant grammar][missing], the author supplies the missing nodes. The required result is `f(a, missing@4, g(x,y), missing@12, z)` and two diagnostics. Dropping either node shifts a later argument into the wrong position. The list can consume the separator or closer even when a missing node has zero width. The file still fails validation.

Two other tasks still require coordination across the code. The operator reader passes input, session and diagnostic through each layer of punctuation and whitespace handling. The manifest assembles a draft and transfers six span endpoints after accepting the terminator. In a reduced winnow 1.0.5 rule, [sequence construction][sequence] and [span capture][spans] gave the two field ranges and the range of the complete copy rule together. That example uses one immutable string. The CoD task also requires the published node and the corresponding source to survive scratch closure.

On the [21-declaration fixture][baseline], automatic backtracking increased parser scratch requests from 198 to 343, including retries and retained expectations. The [two cuts][replay] brought this to 259 by skipping siblings. Grammar construction stayed at 17 requests for 301 bytes. The session gained one word even for the operator reader, which never cuts. These observations measure storage traffic on these workloads. They give no end-to-end timing estimate.

## Conclusion

The reader can backtrack across the common prefix of two productions. The author commits when a delimiter identifies one of them. The library carries that decision across the handoff to the payload reader, isolates nested recovery and discards operator declarations from abandoned branches.

These tests also show why successful recognition alone is a weak measure of authoring cost. The old limit check correctly rejected the input while reporting a false bound. A single argument now governs both. A grammar with a different synchronization policy or a result borrowing several owners still needs its own end-to-end check.

[issue]: https://github.com/e-wrks/cod-effects/issues/10
[review]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/README.md#writing-a-grammar-with-pcl
[swap]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/reverse.diff
[manifest]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/Reader.cod
[frames]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/frames.manifest
[node]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/Tree.cod
[boundary]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/pcl/Boundary.cod
[driver]: https://github.com/e-wrks/cod-seed/tree/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring
[operators]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/operator-declarations/Reader.cod
[damage]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-backtracking/damaged.input
[four]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/cut/Frames.cod
[nested]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/cut/Nested.cod
[replay]: https://github.com/e-wrks/cod-seed/tree/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/cut
[direct]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/cut/Free.cod
[first-cut]: https://github.com/e-wrks/cod-seed/blob/7ad90581fb7e42ccbbf6f868ba0e68b55f0d3a12/workloads/level-3/parser-authoring/pcl/Boundary.cod
[commit]: https://github.com/e-wrks/cod-lang/blob/7011266e3cbc9674b0356df64ab3536370b86a63/spec/libraries/Parser.md#committing-to-a-production
[costs]: https://github.com/e-wrks/cod-seed/tree/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring#byte-count-support-and-replay
[limit]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/small.diff
[old-limit]: https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7872041956
[byte-control]: https://github.com/e-wrks/cod-seed/blob/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/ByteCount.cod
[placements]: https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7870954767
[isolation]: https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7871355457
[block]: https://github.com/e-wrks/cod-effects/blob/b561fa500bfd96a9e8f123ddcb3e236736538e45/papers/examples/Cut.cod
[choice]: https://github.com/e-wrks/cod-lang/blob/7011266e3cbc9674b0356df64ab3536370b86a63/spec/libraries/Parser.md#backtracking-at-choice
[mark]: https://github.com/e-wrks/cod-lang/blob/7011266e3cbc9674b0356df64ab3536370b86a63/spec/libraries/Parser.md#transactional-parsing-state
[rollback]: https://github.com/e-wrks/cod-seed/tree/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-backtracking
[baseline]: https://github.com/e-wrks/cod-seed/tree/3b3d3a78dd1661558f9177a6223914d532fe2d3d/workloads/level-3/parser-authoring
[archive]: https://github.com/e-wrks/cod-effects/blob/585c27b2f45f2e37fc99bfb1d9d3fe3dd987aea3/papers/AuthoringComposableParsers.md
[old-group]: https://github.com/e-wrks/cod-effects/blob/38c114ad53ca61444ffd76446b57a32a098ea91b/papers/AuthoringComposableParsers.md#a-pair-of-actions-can-share-the-wrong-checkpoint
[signed]: https://docs.rs/winnow/latest/winnow/combinator/fn.cut_err.html
[json]: https://docs.rs/crate/winnow/latest/source/examples/json/parser_alt.rs
[annotations]: https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7872551164
[inference]: https://github.com/e-wrks/cod-seed/tree/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring/cut
[editing]: https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7872754858
[recover]: https://docs.rs/chumsky/latest/chumsky/trait.Parser.html#method.recover_with
[result]: https://docs.rs/chumsky/latest/chumsky/struct.ParseResult.html#method.into_output_errors
[sequence]: https://docs.rs/winnow/latest/winnow/combinator/macro.seq.html
[spans]: https://docs.rs/winnow/latest/winnow/trait.Parser.html#method.with_span
[arithmetic]: https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7873002224
[missing]: https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7872928926
