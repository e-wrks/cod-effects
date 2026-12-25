<a id="what-a-grammar-author-has-to-write"></a>

# Composable Parsing in CoD

**What the Grammar Author Writes and What the Parser Must Remember**

Working paper · [Research question][issue] · [Run the readers][review] · [Experiments and measurements](#experiments-and-measurements)

## Abstract

When a grammar author reorders two rules, what must the parser remember to preserve a valid alternative, a useful error and the next declaration? In CoD’s parser library, `pcl`, ordinary rejection restores the choice checkpoint even after the reader consumed input. The author calls `cut()` when a delimiter identifies the production. For recursive expressions the library can also store unfinished calls and operators explicitly, leaving the grammar to construct the result.

We changed two CoD grammars and measured the work behind the edits. On four lines, backtracking without a cut let a permissive fallback hide two errors. Cutting at the common prefix lost a valid reference. Cutting at the delimiter kept the reference and both errors, including one raised after the length reader returned. In a separate experiment the expression loop sampled a 78,928-byte native stack span on six input shapes from 8 to 100,000 operations. Its stack bound requires bounded callbacks. Recovery at depth 100,000 left 12 MB in the result region for a single surviving name. A restricted handwritten reader had lower median times at 1,000 operations on every shape.

## Who pays for a local change?

A manifest reader sees `frame first`. The next token may be `[`, introducing a length, or `=`, introducing a reference. If the first rule has already read the name, who puts the reader back at the start of the line? If the bracket has already selected the length rule, who keeps a later payload error from disappearing into a fallback?

The same question arises in an expression. After `f(g(x)`, the inner call is complete. The reader still has to close the outer call. On a deep input, where does it keep those obligations? If the close never arrives, which nodes can the next declaration see?

We follow three edits from the grammar to the implementation. Each has an observation that a successful parse alone would miss.

| Change | What the caller can check | What the library must keep |
| --- | --- | --- |
| [Reorder two frame rules](#what-belongs-on-a-grammar-line) | A valid reference still parses and a short payload still reports the missing byte | A checkpoint for each choice and the commitment made at the delimiter |
| [Declare an operator](#a-declaration-changes-the-next-expression) | A bad declaration leaves the next expression unchanged | The visible prefix of the operator table at entry |
| [Recover missing arguments](#keeping-a-useful-tree-after-an-error) | Both gaps survive in order and the next line still parses | Pending lists, diagnostics and the distinction between a draft and a published tree |

The [CoD v0.7.2 choice rule][choice] governs these examples. The [regular compiler replay](#reproducing-the-comparison) uses the bundled library at [47b5362][regular] for the grammar edits, choice traces and depth measurements. The [earlier experiments](#earlier-implementation-experiments) record how the loop evolved. Their consumption-based choice policy could prevent the second rule from running after the first read the name.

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

The grammar extends the library's Parsing cap with the application’s current draft. The three configured receivers store a bound or a choice of payload policy. Four stateless rules can be used directly by name. In the [regular reader][manifest], the author writes the following part of the grammar factory.

```cod
Manifest::action frameLength = make InlineFrame(limit) in g
Manifest::action message = make Body(true) in g
Manifest::action payload = make Body(false) in g
action note = (readNote >>= message) <&> isEmpty
action frame = (frameLength >>= payload) <&> isEmpty
action rule = note <|> frame <|> readReference <|> readCopy <|> readRoute
```

The reader selects `>>=`, `<&>` and `<|>` from [one bundled entry][monad]. Manifest inherits the [parser implementations][rules]. The ordinary mapper `functor isEmpty(size:UInt64) -> bool` tests for zero. The [same false receiver][false] shows why choosing an operation by the result type alone would fail. In `either(no, yes)`, false enters the second operand. In parser choice a successful false leaves the next rule idle. Only ordinary rejection retries.

The bind supplies the length to the payload reader. The mapper tests the delivered size. A length of zero still reaches the body. A nonempty payload yields false from the mapper and still wins the choice. A rejected length skips the payload reader. A rejected payload skips the mapper. The line must finish before a candidate becomes a published node.

| Author’s task | What to inspect |
| --- | --- |
| Swap frame and reference | With the limit held fixed, both first lines still succeed. The [order expression][swap] is the only edit. |
| Add copy | Add a stateless rule and give it a position in the choice. The plan supplies placement. |
| Lower the frame limit to three | Change the factory argument once. Check the failure at 14 and the limit printed there. |
| Keep reading after a short body | The third line runs out of payload at byte 60. The next frame succeeds at 61 with an empty payload. |
| Count bytes in a UTF-8 payload | The note’s one character occupies three bytes. Check the byte span against the original source. |
| Reuse the grammar | Return one owner with a named `plan` root. Each run borrows the plan with fresh scratch and output. Inspect the result after closing scratch. |

One run combines reference-first order with the smaller limit. The alias still succeeds. The short body now fails earlier at its length, byte 56. To check the changes independently, apply [the order edit][swap] alone before editing the bound. With the original limit all seven rows still matched at both owner widths.

[Adding copy][copy] adds six nonblank lines and removes one. Reversing the two frame alternatives replaces one line, as does [lowering the limit][limit]. No arm needs an explicit rewind. The closing bracket label takes one line, `described("closing payload bracket") {{ lexeme("]") }}`, with no application adapter. The rule definitions, imports and factory occupy 69 nonblank lines. The complete reader including its file driver and trace takes 201, plus two for [Node][node]. These counts exclude the shared library. The [regular checks][driver] record the library work and the limits of the tested implementations.

The grammar owns one plan. Each run supplies its own source, scratch and output. The action returns a Boolean. An ordinary procedure checks `end_line()`, completes the extent and publishes all three spans in one bits transfer, `root <- scratch`. In a separate check, `copy spare from first` retains its six offsets after `copy x from y junk` overwrites both draft names and fails at byte 36. After scratch closes, the caller can still read the source and node through the [delivered result][delivery].

### How many times does the author write a limit?

In the [earlier reader][old-limit], changing the factory argument to 3 made the first frame fail correctly. The error still said `payload length exceeds 65535 bytes`. Only a second edit to the string fixed it.

```cod
val n <- byte_count(self.maximum, "payload length")
```

Here the limit controls both the check and its diagnostic. The frame reader needs only the label. The note reader spells `byte_count(3, "note length", "note")` because it wants `note length` when digits are missing and `note exceeds 3 bytes` on overflow. The [small control][byte-control] checks the message bytes, including the singular unit, and the value in the caller's result slot after failure.

**What did that save?** The author can change the factory argument without leaving an obsolete number in the diagnostic. In the [earlier private comparison][costs], the library added 12 lines at the boundary and 38 net in the byte reader. That version wrote the number into a single local builder only on overflow. On `frame a [65536]:` with a limit of 65,535, the earlier message cost ten extra allocation requests totaling 341 bytes over the literal version. Chained concatenation added sixteen requests totaling 557 bytes. These figures include buffer growth. The generated reader added 12,288 bytes of object text. The grammar's storage requirements stayed the same.

## Who restores a rejected alternative?

On the second manifest line the inline reader has consumed `frame first` and the following space before it misses `[`. The reference reader must see the whole line, starting at byte 21. [Ordinary choice][choice] saves the cursor, the visible grammar, the publication count, the registered diagnostics and the incoming hints. It restores that checkpoint after each ordinary rejection, including the last. The author can swap the two arms without adding `attempt`. A standalone probe outside a choice can still need [explicit restoration][mark].

**Consumption and commitment answer different questions.** Consumption records progress. A [cut][commit] selects the production for choices already open in the current recovery item. A success, even an empty success or a successful `false`, ends the choice. A later failure outside that choice cannot reopen it. A checked departure propagates after cleanup.

### Can a shared prefix change the error?

Try the two words `ab` and `ac` on input `ax`. The [CoD experiment](examples/PrefixChoice.cod) first runs each parser alone, then lets an enclosing choice accept an empty fallback. The last version calls `cut()` after `a`, before opening the inner choice.

| Parser | Cursor on failure alone | Expected tokens and location | With outer fallback |
| --- | ---: | --- | --- |
| Choose between two whole tokens | 0 | `ab` or `ac` at 0 | Success at 0 |
| Read `a`, then choose `b` or `c` | 1 | `b` or `c` at 1 | Success at 0 |
| Read `a`, cut, then choose `b` or `c` | 1 | `b` or `c` at 1 | Failure at 1 |

All three read `ac` through byte 2. In the last row the cut commits the outer choice. The inner choice opens later and can still try `c` after `b` misses. In the middle row the outer choice restores entry despite the consumed `a`. [Megaparsec’s corresponding sequence](#what-a-specialization-must-preserve) needs `try` to allow that fallback. An optimizer that shares the prefix in CoD must preserve the original expected tokens and their locations even when the same fallback still runs.

**Three offsets can be live at once.** In [Layers][layers] the first arm stops at 10 and reports an error at 11. The second starts at 0, stops at 5 and reports an error at 6. After exhaustion, the caller sees `EmptyFailure` at 0. Recovery starts at 10 with the diagnostic at 11 and the grammar from entry. Reusing any one of these offsets for all three purposes would change the result.

### When does a group have its own diagnostic?

In the manifest, `frame dispatch ?` must retain both `[` and `=` at byte 15 in either grouping. Each nested choice needs its own entry and the evidence for its own alternatives. A farthest error matters on exhaustion. A different set of expectations can matter after an empty success.

### A pair of actions can share the wrong checkpoint

The [small control](examples/Grouping.cod) uses `ab`. The first rule reads both bytes and needs `!`. The next needs `m` at entry. Vary the last rule. Both groupings must visit each arm once and agree on these results.

| Last rule | Cursor | Diagnostic |
| --- | ---: | --- |
| Read a and require r | 0 | `!` at 2 |
| Succeed empty, then require y outside the choice | 0 | `m` and `y` at 0 |
| Read a, then require y outside the choice | 1 | `y` at 1 |

A shared checkpoint once gave `r` at 1 in the first row because the inner pair lost the outer failure. Keeping only the farthest error lost `m` in the second row for the left grouping. The revised comparison retains eligible entry hints separately. A label on a subexpression can still affect which hints survive. The examples establish no general associativity law.

## When should retry stop?

Consider a file that also allows arbitrary text. In the [four-line reader](examples/FrameChoice.cod), the last rule, `raw`, accepts any line and returns zero. These lines have no final newline.

```text
frame a [x]:x
frame a = old
frame a [1]:q
frame a [1]:x
```

The length reader matches `frame a`, a space and then `[`. The alias reader recognizes `frame a =`. In the delimiter variant each calls [`cut()`][commit] after its delimiter. The length reader checks the digits and the closing bracket and returns the count. A different receiver then reads the colon and, for a count of one, requires `x`.

```cod
action frame = count >>= body
action rule = frame <|> alias <|> raw
```

| Cut placement | First line | Second | Third | Fourth | Reader entries | Published / errors |
| --- | --- | --- | --- | --- | ---: | --- |
| None | Raw | Alias | Raw | Frame | 11 | 4 / 0 |
| After the space before `[` in the length reader | Error 9 | Error 22 | Error 40 | Frame | 6 | 1 / 3 |
| After `[` or `=` | Error 9 | Alias | Error 40 | Frame | 7 | 2 / 2 |

We counted entries into the length, body, alias and raw readers. Both groupings of the three alternatives gave the same visits and results. On the third line, without a cut, the body rejects `q` at 40. The alias and then raw get a fresh start at 28. With a cut after `[`, neither runs. Cleanup still sees the old result 41 and the line handler reports only `x` at 40. The count crossed `>>=` and the commitment survived the return from the length reader. Committing earlier saved one more call by losing the valid alias.

### Which choices does a cut affect?

In the [regular bind check][crossing], the first reader consumes `a` and passes zero to its continuation. The continuation opens a new choice. Its first arm expects `x` at EOF and its second succeeds. We changed whether the first reader cuts and whether the continuation then asks for `z`.

| First reader | Continuation | Outer fallback | Caller’s result |
| --- | --- | --- | --- |
| Cuts | Succeeds with `false` | Idle | 0 |
| Cuts | Rejects at 1 | Idle | Old value 41 |
| No cut | Rejects at 1 | Reads `a` again at 0 | 1 |

All three runs finish at byte 1. In a [cleanup control][cleanup], a checked exception from the producer, continuation or fallback reaches the handler with code 52 and leaves 41 intact. Only ordinary rejection enters the fallback.

The [library][boundary] keeps a counter on the session. Each arm compares the current count with its own entry value. This lets `<|>`, `ordered_choice` and `choice_of_three` share the decision. A count stored only in the high-level action context once let the lower-level choices retry in error.

```cod
export proc cut() -> void {
    var cuts -> Parsing::@active.run.cuts
    cuts <-:+ 1
}
```

**Can recovery itself be speculative?** On `[x]?`, an [inner rule][nested] cuts after `[`, registers the missing digit at 1 and recovers through `]`. The outer rule expects `!` at 3. A nested recovery item isolates the inner cut. Without an outer cut, fallback starts at 0, discards the provisional diagnostic and succeeds at 4. With an outer cut the failure at 3 and the inner diagnostic survive. The [regular replay][rollback] verified both outcomes.

### When can the reader skip a byte loop?

A cut saves attempts at other productions. Knowing the payload length saves work inside the chosen production. If the payload is opaque and the caller wants a span, the reader can compare the count with the remaining bytes in the line and advance once. A short read must still stop at the line boundary, report `payload byte` and leave the old span intact.

In the [bounded read experiment](#which-hints-survive-a-failed-recovery), the median times for 16 pairs of full and short reads were 0.261 ms for direct spans and 249.844 ms for repeated one-byte calls. Both paths checked the same 65,535-byte request. This comparison isolates the primitive. A grammar that validates every character still has to inspect the bytes.

## A declaration changes the next expression

In a frame the length affects one payload. In the [operator reader][operators] a declaration can affect every expression that follows. The grammar uses `lexeme(initial, following, "term")` for a name and `lexeme(symbol, "operator")` for an operator declaration. Its symbol predicate adds `?` to the CoD operator alphabet. In the [Unicode input][unicode], the declaration and subsequent use must agree on the entire spelling and retain byte offsets. Each file starts with a fresh vocabulary. Follow the [damaged input][damage] in order.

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

The visibility rule also limits specialization. A prepared index can reuse a spelling only while its row remains valid. The [lookup experiment](#when-does-a-first-byte-index-pay) freezes the vocabulary before timing. Even then, moving 29 spellings from the beginning to the end of the same table reversed which lookup was faster. For a grammar that changes the table while reading, the author would also have to account for rebuilding or restoring the index.

<a id="where-the-authoring-work-remains"></a>

## Keeping a useful tree after an error

What happens on `f(a,,g(x,y),,z)`? The strict CoD and Megaparsec readers both diagnosed the first omission and continued with the next line. Neither retained this call. Permitting a trailing comma admits `f(x,)` but does nothing for these two gaps.

The [editing comparison][editing] asked for all five argument positions. A small Megaparsec change preserved the two missing positions as data. Registering both errors made the standard runner return the error bundle. A reduced Chumsky 0.14.2 grammar [recovered at a comma or closing delimiter][recover] and exposed the [partial tree and both diagnostics][result] together. The first CoD experiment tried to supply a zero-width node in the atom callback and failed the argument progress check. A list reader can observe the next separator or closing delimiter and has more information than an atom does.

In CoD the list requests a node and the grammar decides whether to supply one. The strict reader leaves the slot empty. The [tolerant edit][missing] adds a case to the tree and one branch just before the ordinary term builders.

```cod
if (missing_argument(step)) { missing_node(output, step.first) }
```

The list owns the separator and the closer. Either can advance the cursor when the missing node has zero width. The completed tree keeps `f(a, missing@4, g(x,y), missing@12, z)` and both diagnostics. The file remains invalid. A missing closer still prevents the whole call from being published. Line recovery can then reach `ok()`. An abandoned alternative also discards its tentative diagnostics.

After the name, `optional_token("(")` recognizes an opener without consuming following space. Absence lets the grammar publish the name. Each call starts a fresh list. The completed node retains its head and tail. A sibling starts another list and cannot reset the first. For 600 nested-call lines followed by `ok()`, the [result owner][lists] requested 342,277 bytes in 13,810 reservations, down from 347,081 in 15,011. This comparison uses 32-bit offsets in the result. A failed list can still occupy storage until its owner closes.

The strict and tolerant files take 389 and 398 nonblank lines including reporting. The author still supplies six callbacks for terms and arguments. A reduced winnow 1.0.5 rule used [sequence construction][sequence] and [span capture][spans] to obtain the two field ranges and the range of the complete copy rule together. Its input is one immutable string. The CoD caller must also keep the correct source and node available after scratch closes.

## Where recursion costs space

To isolate the cost of nested calls and operators, we use a separate expression grammar. Compare `x+x+x` and `x^x^x`. Here `+` associates left and `^` associates right. After the second `x`, the first parser can build `+(x,x)`. The second parser still owes the outer power operation. It must first find the end of the right operand. Extending both strings by the same number of operators makes the difference easy to measure.

In the [recursive implementation][climb], the right operand has a binding threshold. An equal-rank left-associative operator ends the recursive call. The enclosing loop reduces the pair and continues. An equal-rank right-associative operator instead enters another recursive call. Each waiting activation saves a left operand, an operator occurrence and enough context to resume scanning. A similar distinction separates a [list of sibling arguments][arguments] from `f(g(x))`. The list loop can append each finished sibling. After `x` in the nested case the parser still has two delimiters to check and two calls to construct.

The [earlier recursive baseline](#baseline-measurement) makes the distinction visible. From 8 to 64 nested calls the sampled stack span rose from 213,600 to 1,310,304 bytes. Widening a single argument list from 9 to 65 arguments left its span at 76,512 bytes. [Retiring one forwarding call](#what-does-one-tail-transfer-save) saved 224 bytes per nested level relative to an ordinary wrapper. The enclosing parser still owed one close per level.

### What can the library remember for the author?

A loop can hold a record for each unfinished delimiter or operator. The grammar supplies synchronous constructors for terms and argument lists. For `f(g(x)^y^z)` the table lists pending operations from oldest to newest.

| Event | Pending operations after the event | Completed value |
| --- | --- | --- |
| Read `f(g(x` | close `f`, close `g` | `x` |
| Close `g` | close `f` | `g(x)` |
| Read `^y^z` | close `f`, power with `g(x)`, power with `y` | `z` |
| Reduce twice at `)` | close `f` | `^(g(x),^(y,z))` |
| Consume `)` | none | the completed call to `f` |

If the last `)` is missing, the reader must report the missing delimiter and withhold the incomplete call. The recovery policy decides whether to publish a replacement. A failed operator reduction must also preserve any enclosing conflict expectations.

The [first loop](#moving-the-pending-operations-into-the-library) required grammar actions to handle `SaveLeft` and `BeginCall`. The [typed loop](#which-storage-can-the-parser-reuse) moves those operations into the library. It can reuse the draft for `g(a)` while reading `h(b)` in `f(g(a),h(b))`. Reusing the published list would let the second call overwrite the first. The caller checks both lists after the run owner closes.

For a fixed grammar, suppose the runner occupies `R` native stack bytes and every transition, including its callbacks, cleanup and recovery, uses at most `B` more before it returns to the loop. Each transition then starts with the same runner and the stack is bounded by `R + B`. A callback that recursively starts another parser at every level can violate the premise. Pending records can still grow with input depth. The [execution model](#a-candidate-execution-model) gives the storage and lifetime conditions.

## What the grammar author still controls

The [expression library][evaluation] offers a loop alongside ordinary recursive combinators. The depth and timing experiments use the expression grammar with named calls. The grammar edits exercise a manifest and an operator reader. Their recovery policies differ, even when both use the same checkpoint machinery.

| Author's change | What the library handles | What the grammar still supplies |
| --- | --- | --- |
| Read a new operator table at run time | Precedence, associativity, conflicts and pending operands | A scanner for the full spelling and a meaning for the selected row |
| Accept named calls as well as plain names | Delimiters, argument order and resuming the enclosing expression | An opener decision, list construction and a way to publish the completed call |
| Recover at a line boundary | Checkpoint, rollback and registration of the original issue | The boundary and recovery policy, including whether to insert a missing node |

Megaparsec lets the author recur into a parser and return a value directly. The CoD clients pass a session, operator span, diagnostic state and result slot explicitly. Each live expression invocation starts with its own empty `ExpressionDrafts`. The numeric client uses `expression_line` for a complete line. The client with calls uses `expression_phrase` to expose the expected tokens to tooling or finish the line internally. Both leave control of storage and publication visible. A counted payload still uses ordinary sequential composition because its length comes from an earlier result.

An [open-expression test][reentry] makes that distinction observable. On `1 <+> 2 * 3` followed by LF, each binary constructor first parses the same input with fresh state. The outer constructor sees an empty expectation set on the first reduction and saves a single `*` on the second. At byte 11, the caller sees `<+>` followed by `*` and can still read the saved singleton after the grammar region closes. Finishing the line gives 16. A reusable global scratch slot could corrupt the outer observation. This test exercises one level of reentry. Arbitrarily deep recursion inside a hook falls outside the [stack argument](#a-candidate-execution-model).

## What does the loop cost?

We measured the [regular typed loop and handwritten reader](#measuring-the-regular-library) on the same six shapes. At 1,000 nested calls the loop took 9.50 ms per verified parse and the handwritten reader took 4.44 ms. Their sampled native stack spans were 78,928 and 9,504,608 bytes respectively. The handwritten reader fixes operator ranks and omits quoted text and some expectations. It still recurses for calls, groups and right operands.

With a 512 KiB native stack limit the loop completed all six shapes at 8, 64, 1,000 and 100,000 operations. Its sampled span stayed at 78,928 bytes. Reservation sites can miss the peak. The [conditional bound](#a-candidate-execution-model) explains why the behavior of the callbacks matters.

At 100,000 nested calls the result owner used 12,000,160 bytes. Omit the outermost close and add `cost b = y` on the next line. The reader reports the missing delimiter, abandons the first tree and publishes the second. Only a 48-byte name remains reachable in the expression tree, yet the result owner uses 12,000,176 bytes. Restoring the published roots leaves the abandoned nodes allocated. The same distinction matters when an author places a costly branch first in a choice.

The [prebuilt reader](#what-can-a-prebuilt-reader-change) tests a different edit. A grammar file can turn off calls or exclude underscores from names without rebuilding the executable. Its two execution modes share the [recovery callback](#when-can-recovery-insert-a-node), so a mistake in that callback affects both.

## Conclusion

The two frame rules can trade places because they recognize different delimiters and the library restores the choice checkpoint. If both arms can succeed, the first still wins. A retry also leaves external writes intact. The author still has to identify the delimiter that commits a production and decide which incomplete nodes to publish. A misplaced cut hides a valid reference or a real payload error. A restored cursor with a leaked operator declaration changes the next expression.

For a counted payload, ordinary sequencing gives the next reader exactly the information it needs. For input-dependent nesting, the typed loop lets two expression grammars share the work of saving operands and returning to unfinished lists. Its stack bound requires bounded callbacks. The cost moves into storage for pending work, diagnostic evidence and results, including abandoned drafts. On these inputs the handwritten reader traded a larger native stack at depth for lower median times at 1,000 operations. This comparison measures two readers under one choice policy. It cannot isolate the cost of changing that policy.

In [four manifest cases](#which-hints-survive-a-failed-recovery) the regular reader still drops an expected hint after recovery fails. These experiments cover scalar handoffs between parser actions and an ordinary procedure that delivers a source and node together. They leave open general borrowed results through composed actions, unbounded recursion in user code, new operations in a prebuilt reader and the cost of a production parser. A useful next comparison would reclaim failed drafts while checking that the next line, saved diagnostics and surviving loans remain valid.

## Experiments and measurements

* [Reproduce the grammar changes](#reproducing-the-comparison) and [check the recovery edit](#when-can-recovery-insert-a-node).
* [Compare the loop and handwritten reader](#measuring-the-regular-library) and [inspect the manifest discrepancy](#which-hints-survive-a-failed-recovery).
* [Compare other libraries](#what-the-external-comparisons-tell-us) or [follow the earlier implementations](#earlier-implementation-experiments).

### Reproducing the comparison

We used the checked CoD booter and bundled library from [cod-seed 47b5362][regular] on Linux x86-64. The parser library and workloads used here were unchanged at [0ca5f04][latest]. From a matching built checkout, run

```sh
driver=build/checked/bin/cod-booter
bash workloads/pcl.sh build "$driver"
python3 -B workloads/level-3/parser-authoring/regular.py build "$driver"
bash workloads/level-3/parser-backtracking/check.sh build "$driver"
```

The first command after the assignment presents the manifest edits side by side. It then shows how the operator table evolves and how the strict and tolerant readers handle the same missing arguments. The [regular checks][driver] verify the stored plan, deliveries and five-way choice. The [backtracking checks][rollback] cover nested recovery, grammar visibility, progress and the distinction between retry and recovery positions.

From this repository set `seed` to that checkout. The first two commands exercise the CoD examples without any Haskell or Rust dependencies. The last three reproduce the recovery edit and measurements.

```sh
seed=/path/to/cod-seed
bash papers/examples/ParsingChoice.sh "$seed"
bash papers/examples/check-choice.sh "$seed" "$seed/build/checked/bin/cod-booter" papers/examples/Grouping.cod
bash papers/examples/ParsingReplay.sh "$seed" recovery
bash papers/examples/ParsingReplay.sh "$seed" count
bash papers/examples/ParsingReplay.sh "$seed" depth
```

The [choice replay](examples/ParsingChoice.sh) checks visits, cleanup and delivery. In the prefix case, 900 marks entry into the empty fallback. In the frame case 101 through 104 identify the length, body, alias and raw readers. Cleanup prints zero for raw, one for a frame, two for an alias or 41 before the error offset. The last pair counts publications and registered errors. The script changes the grouping in a disposable copy. The [grouping example](examples/Grouping.cod) reports the cursor, error offset and expected bytes for each run.

### When can recovery insert a node?

In the [expression tooling client][tooling], a line ending just after `cost base =` has a missing initializer. The grammar can insert a zero-width node there. It must decline that repair if the expression has already started, if a different token blocks the expression or if the original diagnostic calls for something other than a term.

The unedited driver returned 32 on `tooling-missing.cost`, `tooling-started.cost` and `tooling-eof.cost`. That marker identifies the first failed check at the 32-bit result width. The driver stops before the second width. For the first file we saw three publications and zero registered errors, where two errors were required.

The callback tested for `EmptyFailure` on entry. [`with_recovery`][recover-impl] had already saved the original failure, selected its recovery cursor and started the handler with `EmptySuccess`. Returning immediately accepted the repair without constructing a node. The [grammar edit](examples/ParsingRecovery.diff) begins by declining recovery. Only a verified gap at the original entry can set the outcome to success after inserting the node and registering the diagnostic.

With that edit in a disposable copy, both [prebuilt reader modes](#what-can-a-prebuilt-reader-change) passed all 25 checks, the grammar changes and seven invalid graphs apiece. The original expectations stayed intact. The edit belongs to this experiment. The [regular operator reader][operators] handles missing arguments separately at the list boundary.

### Measuring the regular library

The [replay script](examples/ParsingReplay.sh) uses the [depth driver][regular-depth] and its native observer on an AMD Ryzen 7 3700X with Clang 23.1.7. For each of five rounds we alternated which reader ran first. Each reader parsed six shapes in fixed order, using a fresh process and five verified parses per shape. The table gives median milliseconds per parse and the range of the five batch averages at 1,000 operations. The stack limit for this comparison was 64 MiB. The host was shared.

| Shape | Typed loop, ms | Handwritten, ms |
| --- | ---: | ---: |
| Nested calls | 9.50 (8.86–10.44) | 4.44 (3.25–6.42) |
| Groups | 3.53 (2.99–3.71) | 2.28 (1.91–3.64) |
| Sibling arguments | 8.79 (8.60–11.12) | 1.35 (1.33–1.76) |
| Additions | 9.74 (9.20–11.57) | 1.69 (1.52–3.12) |
| Powers | 7.45 (7.18–8.57) | 1.94 (1.79–2.36) |
| Missing outer close and recovery | 10.01 (8.68–10.40) | 3.65 (3.26–6.40) |

The [84 samples](examples/ParsingRegular.csv) contain those 60 batches and a separate depth series. For depth we ran the loop alone with three verified parses per process, four sizes and a 512 KiB native stack. The driver checks a mixed expression before each series. The timer includes verification and excludes input loading and grammar preparation. A second replay matched the stack samples, reservation counts, requested bytes and regional extents in every row. Elapsed times and peak resident memory varied. The [earlier five-way comparison](#how-close-is-the-loop-to-a-handwritten-parser) used other builds. We draw no speed comparison between those runs and these.

### Which hints survive a failed recovery?

The regular [counted-byte driver][regular-count] checks a 65,535-byte request against an exact fit and a window one byte short. A failed read must leave the previous span intact and report the first missing byte. Five processes each ran direct, repeated, repeated and direct batches. Averaging each pair within a process gives median milliseconds per batch of 0.261 (0.257–0.365) and 249.844 (243.462–257.467). The [samples marked `regular`](examples/ParsingCounts.csv) measure this operation alone.

The [full manifest driver][manifest-probe] exposed a separate discrepancy. To reproduce it at [47b5362][regular], follow the [source-driver instructions][manifest-build] and compare the unedited `IndexedManifest.cod` output with the substituted reader in [`check-count.sh`][count-check]. The unchanged reader and its one-byte variant each returned zero for [four cases](https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/transfer-manifest/IndexedManifest.cod#L815-L835).

| Case | Expected result | Frame error and recovery byte | Expected hint at byte 0 |
| --- | ---: | ---: | --- |
| `Recover` | 14395455 | 14 | `route` |
| `Oversize` | 22 | 22 | `route` |
| `LengthAdjacent` | 16 | 16 | `route` |
| `LengthSpaced` | 17 | 17 | `route` |

In `Recover`, the [result](https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/transfer-manifest/IndexedManifest.cod#L463-L471) encodes four error offsets, 14, 39, 54 and 55. The hint check concerns the first line, `frame broken [x]:abc`. The [declaration choice](https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/transfer-manifest/Manifest.cod#L69-L80) tries the frame at byte 0 and fails on `x` at byte 14. The route alternative starts at 0 and immediately misses `route`. That miss supplies the expected entry hint. Recovery tries the route reader again, this time at byte 14, and fails.

After `observing`, the driver expects the cursor and the `route` hint at byte 0, with the original frame diagnostic and recovery position still at 14. The continuation was empty. In all four cases the selected diagnostic lay beyond byte 0. The [implementation of observing][observing] clears the continuation and adds hints from the saved failure only at the current offset.

In a diagnostic run we recorded the missing hint separately and let the remaining checks finish. The four aggregate results then matched the original expectations. We exclude the aggregate manifest check from the successful replay. The [choice contract][choice] describes hints on empty success. This case follows exhaustion and a failed recovery.

The [production replay at `f22e14b`](https://github.com/e-wrks/cod/blob/f22e14b5b689c20dc38842bf94e87fdee7c1b9db/examples/manifest/README.md) passed the [planned check](https://github.com/e-wrks/cod-lang/blob/main/design/ProductionCompilerRoadmap.md#preserving-diagnostic-hints-after-failed-recovery) on the same four inputs. When recovery fails, [`with_recovery`](https://github.com/e-wrks/cod/blob/f22e14b5b689c20dc38842bf94e87fdee7c1b9db/bundled/pcl/Choice.cod#L387-L438) restores the expectations saved at the retry position. [`observing`](https://github.com/e-wrks/cod/blob/f22e14b5b689c20dc38842bf94e87fdee7c1b9db/bundled/pcl/Choice.cod#L179-L226) can then offer them at the restored cursor while returning a separate snapshot of the deeper failure.

In each case the route reader failed again at the frame error. The [observer](https://github.com/e-wrks/cod/blob/f22e14b5b689c20dc38842bf94e87fdee7c1b9db/examples/choice/Recover.cod#L116-L159) found the cursor at byte 0 with `route` as the sole hint. The saved diagnostic and recovery position still pointed to the frame error shown in the table. A subsequent failure at byte 0 used the hint without changing the saved diagnostic. Removing the step that accepts the retry hint made the check fail.

A [separate parse](https://github.com/e-wrks/cod/blob/f22e14b5b689c20dc38842bf94e87fdee7c1b9db/examples/manifest/Replay.cod) committed after the frame keyword and recovered line by line. It reported 14, 39, 54 and 55 in `Recover` and one error apiece at 22, 16 and 17 in the other inputs. The caller retained the final route after both runs closed. The native program checked every rendered byte and printed the message lengths in table order, 332, 83, 123 and 98. This replay used supplied bytes. We did not time it.

### What the external comparisons tell us

Run the optional Rust check from this paper repository using a temporary package. The reported run used rustc 1.85.1 directly with winnow 1.0.5. It has no role in building the CoD readers.

```sh
work=$(mktemp -d)
cargo new --quiet --vcs none --edition 2021 "$work/placement"
cp papers/examples/Cut.rs "$work/placement/src/main.rs"
(cd "$work/placement" && cargo add 'winnow@=1.0.5' && cargo run --quiet)
rm -r -- "$work"
```

Earlier experiments cover [grouping](examples/ParserGrouping.sh), [scoped rejection and decimal entry](examples/dependent-rules/check.sh) and [cleanup](examples/dependent-rules/boundaries.sh).

**Megaparsec 9.8.3** tests comparable grammar edits. Its reference arm needs `try` when placed first. The [earlier measurements][baseline] check grouped errors and the `copycat` keyword boundary against separate expectations. A common result is useful where the grammars intend the same outcome. Matching every cursor or API name would defeat this comparison.

**winnow 1.0.5** tests the placement of a cut. In the [signed-number example][signed], the sign can select the number branch before the first digit. A lone `+` on complete input must then fail. On a partial stream it can still need more input. On `+1x`, cutting only the digits leaves a later end check free to reject ordinarily. Include the end check in the cut to keep the failure at 2.

The [JSON array example][json] adds a subtler question. On `[1,]`, a separated list can abandon the comma and failed element as one pair. Cutting the array tail alone leaves the closing-bracket check at 2. Requiring an element after each matched comma moves the failure to 3. Both [numeric variants](examples/Cut.rs) still accept `[]`. These are observations of the remaining input on a complete ASCII string. Winnow’s error mode alone does not prescribe a synchronization token or build a damaged tree.

## Earlier implementation experiments

These experiments explain the [original library evaluation][authoring]. They used earlier compiler builds and parser contracts. In particular, the old choice could stop after a consuming rejection. The [regular replay](#reproducing-the-comparison) above gives the results under default backtracking. Historical measurements below apply to their own builds.

* [Recursive baseline](#baseline-measurement), [prefix sharing](#what-a-specialization-must-preserve) and [reference grammars](#replaying-the-three-grammars)
* [Execution model](#a-candidate-execution-model), [forwarding](#what-does-one-tail-transfer-save) and [the first loop](#moving-the-pending-operations-into-the-library)
* [Typed storage](#which-storage-can-the-parser-reuse), [handwritten comparison](#how-close-is-the-loop-to-a-handwritten-parser) and [specialization](#how-much-work-can-specialization-remove)
* [Memory at depth](#what-bounded-stack-costs-in-memory) and [reproduction commands](#reproducing-the-resource-comparison)

### Baseline measurement

The [research tag][tag] fixes the library, grammars and inputs at [e4e5134][base], before explicit tail transfer. We used the checked booter from [53bc425][compiler] with the tagged library on Linux x86-64, Clang 23.1.7 and the default compiler settings. The [depth experiment](examples/ParsingDepth.sh) generates one declaration `cost a = expression` with a final LF. Each row varies one feature of the expression. The three middle columns show the span in bytes between the highest and lowest sampled stack addresses. The last two columns total requests at the same observation point for `n = 64`.

| Expression family | n = 8 | n = 32 | n = 64 | Requests | Bytes requested |
| --- | ---: | ---: | ---: | ---: | ---: |
| `n` calls around `x` | 213,600 | 683,616 | 1,310,304 | 1,706 | 33,312 |
| `n` pairs of parentheses around `x` | 192,480 | 599,136 | 1,141,344 | 1,322 | 29,472 |
| One call with `n + 1` arguments `x` | 76,512 | 76,512 | 76,512 | 1,988 | 39,828 |
| `n` additions | 63,472 | 63,472 | 63,472 | 1,438 | 34,252 |
| `n` powers | 109,280 | 266,336 | 475,744 | 808 | 23,164 |

The marginal spans between 8 and 64 were 19,584 bytes per nested call, 16,944 per group and 6,544 per power. At 32, each sample lies on the line between the two endpoints. The widest argument list requested more bytes than the deepest calls yet kept the same sampled span as the shortest list. Counting allocations alone would miss the depth problem.

To repeat the experiment, use a `cod-seed` checkout containing the pinned commit with its SDK, checked booter and matching installed library. The compiler sources are unchanged between 53bc425 and the tag. The [bootstrap instructions][build] describe how to build the checked booter at the tag. Run the following command from this paper’s repository.

```sh
bash papers/examples/ParsingDepth.sh /path/to/cod-seed
```

The script extracts the pinned sources into a temporary directory. It keeps the first clean-input path of [IndexedCosts][cost-driver], including the checks for full consumption, one publication and no registered error. It omits the final comparison to a particular shallow fixture tree. Each process runs the driver’s two regional owner choices. One linker wrapper records a local address and requested size whenever it intercepts `cod_lang_region_reserve`. Counts include setup and both parses. Two runs produced identical tables.

The span samples reservation sites and can miss the deepest call. Requested bytes omit unobserved allocation paths, alignment and spare capacity. Neither quantity measures peak live memory. The measurements characterize this build. They establish neither a maximum nesting depth nor the correctness of every generated tree.

### What a specialization must preserve

It is tempting to replace a choice of fixed strings with a shared test of their common prefix. Consider two alternatives, `ab` and `ac`, on input `ax`. Each of the following three parsers accepts the same complete words. A caller can distinguish all three.

```haskell
import Control.Monad (void)
import Data.Void (Void)
import Text.Megaparsec
import Text.Megaparsec.Char (char, string)

type P = Parsec Void String

whole, split :: P ()
whole = void (string "ab" <|> string "ac")
split = void (char 'a' *> (char 'b' <|> char 'c'))

observe :: P () -> IO ()
observe p = do
    print (runParser ((p <|> pure ()) *> getOffset) "" "ax")
    print (runParser p "" "ax")

main :: IO ()
main = mapM_ observe [whole, split, try split]
```

Save the block as `Prefix.hs` and run `ghc -O2 -Wall -Werror -package megaparsec-9.8.3 Prefix.hs` followed by `./Prefix`. With GHC 9.10.3 the first observation tests whether an empty fallback can run. The second inspects the parser’s own failure.

| Parser | With fallback | Original error offset | Unexpected | Expected |
| --- | --- | ---: | --- | --- |
| `whole` | Success at 0 | 0 | `ax` | `ab`, `ac` |
| `split` | Failure at 1 | 1 | `x` | `b`, `c` |
| `try split` | Success at 0 | 1 | `x` | `b`, `c` |

The shared `char 'a'` commits the failed sequence. `try` makes fallback possible again while preserving the deeper error. A specialized matcher can inspect the first byte once if it also reconstructs the original failure class, anchored span and alternatives. Restoring only the cursor loses information. The example uses ASCII, so its character and byte offsets coincide.

The [Megaparsec protocol][protocol] distinguishes consumed success, consumed failure, empty success and empty failure. Only the last permits another branch of a Megaparsec ordered choice. The timed [earlier CoD choice][depth-choice] used that policy. [CoD v0.7.2][choice] retries any ordinary rejection unless a cut commits the choice. The [frame experiment](#when-should-retry-stop) counts the extra visits when a shared prefix is read again. Compare the chosen outcome, returned value or structured error, successor state, hints, delayed diagnostics and published roots. Observe semantic actions and cleanup where the grammar exposes them. For example, rewinding input cannot undo an earlier external write.

### Replaying the three grammars

The [tagged workloads][base] put independent Haskell references next to their CoD clients. We compiled each `Reference.hs` with GHC 9.10.3, `-O2 -Wall -Werror` and Megaparsec 9.8.3. The two expression grammars use parser-combinators 1.3.0. We ran the three unmodified CoD drivers using the [source provider setup][depth-manifest] and the checked booter described above. The drivers `IndexedCosts`, `IndexedFormulas` and `IndexedManifest` returned their documented 25, 36 and 20 output lines respectively. The table pairs selected Haskell observations with the corresponding CoD checks. The 81 lines include checks specific to CoD.

| Input and invocation of the compiled reference | Observation to preserve |
| --- | --- |
| [Expressions][cost] · `recover.cost` | Errors at bytes 16, 36 and 54. The later declaration spans `[55,73)` and its tree is `+(*(a,b),c)`. |
| Same grammar · `--tooling tooling-missing.cost` | Two `Missing` nodes at `[11,11)` and `[22,22)` survive with the return at `[23,45)`. |
| [Runtime operators][formulas] · each of `left`, `right`, `nonassociative` and `tight` with suffix `.operators` followed by `formulas.txt` | `1 <+> 2 <+> 3` gives 123 or 33, or rejects the token at `[8,11)`. Changing precedence changes `1 <+> 2 * 3` from 16 to 36. All four recover to 20 at `[82,85)`. |
| [Counted input][depth-manifest] · `recover.manifest` | Errors at 14, 39, 54 and 55. The route at `[75,95)` survives. |
| Same grammar · `--backtrack valid.manifest` | The reference restores offset 0, reports failure at 47 and replays the first frame. The CoD recovery check also resumes at 23, registers 47 once and leaves the alias at `[23,46)` available. |

The [tooling edit](#when-can-recovery-insert-a-node) and [missing hint](#which-hints-survive-a-failed-recovery) explain why the historical totals cannot stand in for a replay under the current policy. These are behavioral checks on selected inputs. Different drivers render different data, so timing these commands against one another would give a misleading comparison.

### A candidate execution model

The [HLVM paper](AlgebraicEffectsIsAllYouNeed.md#where-does-a-recursive-parser-keep-its-work) asks what a prebuilt interpreter can execute. Here the question is what each composition costs and how the library could remove that cost. The model below separates the general proposal from the expression loop tested here.

**Authoring.** Let the author name a recursive expression once, use it under grouping and argument lists, and supply a runtime operator table and typed constructors. The caller chooses the terminator and recovery policy. A useful test is to add calls to a numeric grammar, change associativity at run time, then install a recovery that inserts a missing operand. Record which unrelated rules must change, which owner arguments cross the public boundary and whether the author needs to write any resumption logic. Keep the existing [recursive client][cost-parser] as a comparison. Public interfaces may change.

**Control.** Represent the finite set of pending library operations as data. A delimiter record saves its opener, expected closer and how to use the child. An operator record saves the left node index, occurrence span, rank, associativity and enclosing threshold. A choice record keeps the checkpoint and any failed alternative whose diagnostic can still matter. Carry run-wide capabilities across the dispatcher. Leave a terminal callback with its live supplier. Defunctionalization provides a way to derive these records from a closed set of continuations ([Danvy and Nielsen, 2001](https://doi.org/10.7146/brics.v8i23.21684)).

The [worked reduction](#what-can-the-library-remember-for-the-author) needs two pending powers and an unfinished call at the same time.

**Storage.** Put offsets, indices, checkpoints and temporary diagnostic state in the run owner `P`. Keep syntax nodes and edges in the result owner `N`. An index in `P` designates a node only in the context of the correct live store in `N`. Check the index against that store and resolve through its current backing after growth. A restored checkpoint can hide speculative roots without reclaiming every allocation. A diagnostic surviving rewind and a node returned by successful lookahead must remain usable. Keep the grammar and source revision independently available for as long as their uses require. The rules come from [CoD v0.4.0 on relocation][storage] and [direct lexical access][lexical]. A suspended record cannot retain a `here` callback beyond its supplying activation.

**A conditional bound.** For a fixed grammar, assume a transition uses at most `B` native stack bytes including all ordinary calls, and returns to the same loop or retires by a checked transfer. Assume the enclosing runner occupies `R` bytes and no transition recursively starts a fresh runner on the unbounded path. At every transition boundary only the runner and bounded dispatch machinery remain. Induction over transitions gives a bound of `R + B` when `B` includes dispatch overhead. Failure, recovery and cleanup must satisfy the same assumptions. If at most `d` records of at most `s` bytes are live, their payload occupies at most `d × s` bytes. Capacity, diagnostics, saved values and the AST require separate accounting. A recursive semantic action can violate the premise. The library must state the conditions on user rules.

[CoD v0.4.0 explicit tail transfer][transfer] requires survival through cleanup and permits a replacement return or residual failure to cancel entry. The [stored rule at 626d54c][terminal] transfers completed outcomes and keeps a live adapter while a fallback decision is pending.

### Where the unfinished work went

We tested two parts of the model with [the checked implementation of explicit tail transfer][implementation]. First, a [pair of procedures][depth] alternates between three and nine input words and forwards a synchronous callback. At 10 and 1,000,000 pairs the sampled native stack span stayed at 208 bytes on success and 112 bytes on a callback failure caught by the original caller. This isolates forwarding. No operator or delimiter waits for the callback.

The second test uses a [small expression grammar][grammar-control] using the public `ParseSession`. Descent and resumption transfer to one another. Each unfinished call or operator occupies a frame in the run owner. Each completed node occupies a separate slot in the result owner. The caller checks spans and child indices after releasing the run owner. The mixed input `f(g(x))+a+b^c^d` checks both precedence and associativity.

| Input | Depth | Slots reserved per array | Peak pending frames | Completed nodes | Sampled native span in bytes |
| --- | ---: | ---: | ---: | ---: | ---: |
| Nested calls | 8 | 25 | 8 | 9 | 3,072 |
| Nested calls | 100,000 | 300,001 | 100,000 | 100,001 | 3,072 |
| Right-associative powers | 8 | 17 | 8 | 17 | 3,072 |
| Right-associative powers | 100,000 | 200,001 | 100,000 | 200,001 | 3,072 |

Reserving one slot per input byte makes the space trade-off visible. At 100,000 nested calls the live frames held 2,400,000 bytes at their peak, while the frame array reserved 7,200,024 payload bytes. The node array reserved another 12,000,040 payload bytes. These figures follow from three 64-bit words per frame and five per node. They exclude headers, other run state and allocator overhead.

Omitting the outer close produced no root for the first declaration. At each depth `with_line_recovery` retained one diagnostic at the line feed and parsing resumed with `b=y(z)`. The two nodes of the second tree survived the run. The sampled span across both attempts was 7,760 bytes at either depth.

To reproduce the results, use the [forwarding][depth] and [grammar][grammar-control] commands at `cod-seed` revision `814b382` with a 512 KiB runtime stack. Both installed compiler stages gave the same results on Linux x86-64. The [observer][stack-observer] sampled markers in the procedures and callbacks. The recursive baseline samples regional reservations in a different grammar. The spans are comparable across depths within each experiment.

### What does one tail transfer save?

The [matched experiment][matched] asks how much stack one forwarding step costs inside the recursive expression parser. The checked booter at [58076d8][checked] could not prove the full call to `read_expression` safe after cleanup. We therefore tested a narrower change. In `parse_expression` we put the ordinary open-expression call inside a synchronous supplier and passed it to one of two procedures.

```cod
proc descend(here parser() -> void) -> void { parser() }
```

```cod
proc descend(here parser() -> void) -> void { effect return parser() }
```

Adding a single transfer changes the [internal calling convention][convention] for every CoD entry in the compiled graph. Even a chain of powers that never enters `descend` changed its sampled span at 64 operators from 469,680 to 357,984 bytes when we enabled that convention. We therefore ran a trivial transfer before parsing in **all three columns**, including the original call site without a wrapper.

The [comparison driver][depth-driver] uses 64-bit regional pointers. It samples reservations during result construction and the first parse, then walks every published edge and checks source spans after the run owner closes. Its absolute spans should be compared within this experiment. The earlier baseline included setup and two parses. Values below are sampled spans in bytes at `n = 64`.

| Input | Direct call | Ordinary wrapper | Transferring wrapper |
| --- | ---: | ---: | ---: |
| Nested calls | 1,127,008 | 1,186,400 | 1,172,064 |
| Groups | 968,288 | 1,027,680 | 1,013,344 |
| Sibling arguments | 63,568 | 64,496 | 64,272 |
| Additions | 51,552 | 51,552 | 51,552 |
| Powers | 357,984 | 357,984 | 357,984 |
| Missing outer close and recovery | 1,127,008 | 1,186,400 | 1,172,064 |

At 8, 32 and 64 nested calls or groups, retiring the wrapper saved **224 bytes per level** relative to ordinary forwarding. Introducing the transferring wrapper still cost 704 bytes per level relative to the direct call. Sibling arguments share one enclosing call, so the saving there was 224 bytes in total. Neither binary chain enters this wrapper. [Reservation counts and requested bytes](examples/ParsingForwarding.csv) agreed across the three variants at each input. The outer parser still has to close each call or group and construct its result.

### Moving the pending operations into the library

In the [first loop experiment][loop] an unmatched delimiter or an unfinished right operand pushes a level in the run owner `P`. The loop can reuse that level after returning to its parent. A synchronous grammar action keeps the saved left expression or argument list in the result owner `N`. The loop resumes the parent after checking a delimiter or reducing an operator. The ordinary recursive combinators remain available for other rules.

We ran the same six shapes with a 512 KiB native stack limit. The sampled stack span was **55,392 bytes** in every case at n = 8, 64 and 100,000. For the recovery case we omitted the outermost `)`, checked one diagnostic at the line feed and verified that only the following declaration `cost b = y` survived. The [Megaparsec driver][hs-driver] checked the corresponding outcome, offset and surviving tree. This recovery test leaves the exact set of expected tokens to separate grammar tests.

#### What stayed allocated

The [measurement code][observer] reads the used extent of `P` just before release and of `N` just before tree verification. These figures include metadata, scratch storage and abandoned work. A region can retain bytes after the last live reference disappears.

| Input at n = 100,000 | Run owner P, bytes | Result owner N, bytes |
| --- | ---: | ---: |
| Nested calls | 28,800,552 | 12,000,144 |
| Groups | 28,800,552 | 4,800,144 |
| Sibling arguments | 32,000,840 | 6,400,264 |
| Additions | 22,400,504 | 12,800,144 |
| Powers | 20,000,528 | 12,800,144 |
| Missing outer close and recovery | 28,801,152 | 12,000,144 |

Two results identify where to look for savings. The failed call chain retained as many bytes in `N` as the valid one, even though recovery published only a leaf. Also, the left fold retained exactly as many bytes in `N` as the right fold. The [grammar action][action] reuses a child slot while its parent is active. Once the top slot is popped, the next addition allocates a fresh slot. The author also has to implement `SaveLeft` and `BeginCall`. This motivated a [second loop](#which-storage-can-the-parser-reuse) that puts saved operands and slot reuse inside the library.

#### Cost of three verified parses

Each cell reports median elapsed seconds and the minimum and maximum across five fresh processes. Each process parsed the same input three times with one grammar and checked all three outputs. The times are totals for the three parses. We rotated the six inputs by one place per series and alternated which implementation ran first for each input. The [raw samples](examples/ParsingLoop.csv) list these five series in execution order and preserve an earlier pilot separately. We used a shared Linux x86-64 host with an AMD Ryzen 7 3700X, the checked booter at 58076d8, Clang 23.1.7 and GHC 9.10.3 with `-O2`, Megaparsec 9.8.3 and parser-combinators 1.3.0.

| Input at n = 100,000 | CoD loop, s | Megaparsec, s |
| --- | ---: | ---: |
| Nested calls | 2.119 (2.051–2.168) | 2.197 (2.120–2.281) |
| Groups | 1.407 (1.366–1.469) | 1.271 (1.159–1.295) |
| Sibling arguments | 2.092 (2.046–2.103) | 1.014 (0.938–1.062) |
| Additions | 2.305 (2.269–2.371) | 0.979 (0.938–1.001) |
| Powers | 1.808 (1.794–1.880) | 0.918 (0.889–0.982) |
| Missing outer close and recovery | 2.056 (2.046–2.124) | 1.907 (1.836–2.073) |

The loop had a higher median on five inputs. Additions took 2.36 times as long and the sibling list took 2.06 times as long. In both, the recursive implementation already iterated over the repeated work. For nested calls, the loop ran faster in each paired series, but the ranges overlapped and the pilot went the other way (2.052 s for CoD and 1.858 s for Megaparsec). This small sample on a shared machine leaves the ranking uncertain.

These are instrumented runs. The timers exclude process startup and file loading. CoD prepares a line index and grammar before timing and includes result creation, parsing, diagnostic handling, verification and release. GHC can defer some grammar work until the first parse. The CoD observer samples reservations during the first parse. GHC uses a separate runtime stack with a 256 MiB limit. The CSV records CoD region requests for the first parse and GHC allocation across the batch between forced collections. Those counters cover different work. Neither gives peak live memory.

#### Repeating the comparison

Use a built `cod-seed` checkout at the [research tag][loop-tag] with its matching library and the earlier baseline commit available locally. The tagged revision adds the drivers and research sources to the same compiler as 58076d8. A staged library and matching cost client work too, as described in the [driver instructions][matched]. From `workloads/level-3/fixity-expressions`, run the following commands.

```sh
for variant in recursive ordinary transfer
do
    REPEATS=1 ./depth.sh "$variant" 8 32 64
done
STACK_KIB=512 REPEATS=3 ./depth.sh current 8 64 100000
GHC_STACK=256m REPEATS=3 ./depth.sh megaparsec 8 64 100000
```

These commands produce one sample for each input. For the timing table we reused each executable and launched a fresh process per input in the order recorded in the CSV. For the direct-call column, repeat `recursive` with one change to a temporary copy of the script in the same directory. Move the [marker insertion on line 53][depth-mark] immediately below the closing `fi` on line 54. This selects the transfer convention while preserving the original grammar. The stock `recursive` command retains the original convention. The `ordinary` and `transfer` commands already insert the marker.

### Which storage can the parser reuse?

The [second loop][typed] moves the saved operands into the library. The grammar author creates one empty workspace per live phrase and supplies typed constructors. The [numeric grammar][numeric-typed] uses `ExpressionDrafts[Formula]` and `build_terms` for literals, groups and binary operators. It reads the operation from the runtime table at the selected row. The [grammar with calls][calls-typed] adds an `ArgumentDraft` type and `build_arguments` to open a list, append each argument and publish the call. Neither grammar has to handle `SaveLeft` or push a frame.

Consider `f(g(a),h(b))`. The parser can reuse the workspace for the inner calls once it has finished `g(a)`. Reusing the published list itself would allow `h(b)` to overwrite the earlier child. The [test][pending-check] verifies both chains after the run owner closes. It first makes the result owner refuse growth during a nested call. The failure must leave the alternative unentered, with no published root or registered syntax error. Both checks passed. The two expression drivers also retained their 25 and 36 observations.

#### Separating two costs

We repeated the six input shapes at 8, 64 and 100,000 with the same checked compiler, driver, regional representation and 512 KiB native stack limit. The sampled span on the second loop was 62,624 bytes throughout, up from 55,392. At 100,000 the following two changes account for the largest storage savings. Each row compares the second loop with a copy that disables just one change.

| Input and region | With the change disabled, bytes | Second loop, bytes | Fewer reservation requests |
| --- | ---: | ---: | ---: |
| Groups, run owner `P` | 28,800,552 | 9,600,528 | 800,001 |
| Additions, result owner `N` | 12,800,160 | 9,600,192 | 99,999 |

**When the stop is private.** An expression can stop because the next byte closes its group. The [group check][private-close] can skip building expected operators when the exit is private, the cursor still points at `)`, no operator is available, no conflict is pending and the parser consumes the delimiter immediately. An argument builder can run before a comma or closing parenthesis is consumed. A public caller can also inspect expectations. Those paths still construct them. The change saved 19,200,024 bytes for nested groups and left the run extent unchanged for nested calls.

**When the first slot is free.** A left fold can reuse the [first pending slot][slot] after every reduction. At 100,000 additions, saving 99,999 allocations of 32 bytes each accounts for the full difference of 3,199,968 bytes. A right fold still needs the saved values simultaneously. Its result extent stayed at 12,800,160 bytes in both versions. Recovery from a missing outer close still retained 12,000,176 bytes in the result owner despite publishing only the later declaration. Reuse within a phrase does not reclaim abandoned allocations across declarations.

All four variants passed the driver's tree and recovery checks. The [72 measurements](examples/ParsingStorage.csv) record the sampled spans, reservation counts, requested bytes and used extents. Repeat `STACK_KIB=512 REPEATS=1 ./depth.sh current 8 64 100000` with each matching library and client. Use [8b71bee][loop-tag] for `protocol` and [164f1df][typed-revision] for `typed`. For `eager`, replace `private_exit` with `false` in the group check at line 726 of that revision. For `fresh`, start again from `typed` and replace the null arm at line 805 with `null -> {}` so the next push creates a new first slot. The group and addition controls isolate storage effects. The timing series at 100,000 applies only to the first loop.

### How close is the loop to a handwritten parser?

At 1,000 nested calls the typed loop roughly halved the median time of the original recursive parser. A [handwritten CoD reader][fixed] halved it again. What accounts for that gap? The handwritten reader shares the declaration parser, identifier rule, trivia, constructors, line recovery and output checks. It hardcodes the four operator ranks and omits quoted text and the full union of expected tokens. It iterates over siblings and left folds but recurses for calls, groups and right operands. The comparison measures the combined cost of those choices.

The [driver at c30e088][rotated] first checks `f(g(x))+a+b^c^d` in a separate process. Both subtrees must have the right grouping and spans. The timed cases use the same six input shapes and verification boundaries as above. Recovery checks the error offset and the sole surviving declaration. Each implementation ran in five fresh processes per shape, with five verified parses per process. For each shape we started in column order and rotated the first implementation to the end after each round. Each cell gives the median and range of **milliseconds per parse**, computed from the five batch averages on the same shared host.

| Input at n = 1,000 | Recursive | Transfer wrapper | Typed loop | Handwritten | Megaparsec |
| --- | ---: | ---: | ---: | ---: | ---: |
| Nested calls | 14.30 (13.95–18.79) | 14.07 (13.57–18.48) | 7.95 (7.70–8.24) | 3.98 (3.39–9.00) | 4.96 (4.79–6.72) |
| Groups | 10.39 (10.36–11.08) | 8.81 (7.92–9.71) | 3.11 (2.89–3.50) | 1.86 (1.81–2.31) | 3.03 (2.69–3.89) |
| Sibling arguments | 6.82 (6.65–7.15) | 7.15 (6.76–8.15) | 7.65 (7.28–7.88) | 1.16 (1.14–1.51) | 2.62 (2.54–2.89) |
| Additions | 6.40 (6.29–7.07) | 6.67 (6.37–7.24) | 8.37 (7.99–8.75) | 1.38 (1.34–1.66) | 2.67 (2.37–2.86) |
| Powers | 8.35 (6.56–9.79) | 7.54 (5.24–8.14) | 6.49 (6.27–7.90) | 1.83 (1.58–2.04) | 2.07 (1.84–2.16) |
| Missing outer close and recovery | 15.15 (13.91–21.84) | 14.12 (12.60–22.68) | 8.52 (7.48–9.15) | 3.41 (2.95–6.87) | 5.13 (4.53–5.75) |

The typed loop had lower medians than recursive CoD for nested calls, groups, powers and recovery. It took longer on additions and sibling arguments, where the original parser already iterates. Megaparsec had a lower median than the typed loop in all six cases. The group ranges overlap. The handwritten reader had the lowest median on every shape. Its recursive calls still consume stack as nesting increases. At 1,000 nested calls the sampled stack spans were 9,290,832 bytes for handwritten CoD, 19,634,864 for recursive CoD and 62,624 for the typed loop. The transfer column includes the graph-wide convention change. Only the [matched wrappers](#what-does-one-tail-transfer-save) isolate the cost of forwarding.

The [150 raw batches](examples/ParsingComparison.csv) preserve the run order and outliers. To obtain one batch per input, use `REPEATS=5 ./depth.sh VARIANT 1000` in the same workload directory at [c30e088][rotated], substituting `recursive`, `transfer`, `current`, `handwritten` and `megaparsec` respectively. The comparison reused compiled executables and ran each batch in the recorded order. In a separate check, `STACK_KIB=512 GHC_STACK=128k REPEATS=1 ./depth.sh megaparsec 100000` passed all six inputs. Those limits establish that the runs completed within the configured budgets. The native address samples and runtime stack limits cannot establish equal stack usage.

### How much work can specialization remove?

[Willis, Wu and Pickering (2020)](https://doi.org/10.1145/3409002) use static parser structure and staging to specialize selective parsers. [Yallop, Xie and Krishnaswami (2023)](https://arxiv.org/abs/2304.05276) study fused lexing for deterministic parsing. Our question is which transformations survive the combination of runtime vocabulary, observable commitment, typed actions, recovery and separately loaded grammar data.

#### When does a first-byte index pay?

The [operator experiment][dispatch] gives one compiled reader a different vocabulary each time it starts. The grammar has already delimited the token. The reader must return the original row for an exact spelling or the row count for a miss. The [index][routes] places rows with the same first byte in a linked list in declaration order. It still tests length and bytes. A prepared view requires frozen spellings and rows. Changing the vocabulary requires a new index.

The [lookup driver][probes] repeats four lookups 50,000 times per batch. The tokens are `<+>`, `<+>>`, the unknown `<+>>>` and `*`. The three-row vocabulary gives rows 0, 1, 3 and 2. We then reversed the three declarations and added 29 spellings before them. Those spellings begin with either `!` or `<` followed by one to 29 plus signs. We also moved the 29 extra rows to the end, keeping each set of spellings and its first-byte frequencies unchanged. We checked the four results individually for both lookup methods. With the extra rows first they were 31, 30, 32 and 29. With those rows last they were 2, 1, 32 and 0.

The table reports the repeat experiment on the same Linux host and checked compiler. Each of five processes built both views, then ran a linear, indexed, indexed and linear batch. The two times per method were averaged within a process. Cells give the median and range across processes, in milliseconds per 200,000 lookups. The [raw data](examples/ParsingDispatch.csv) also preserve the initial three configurations and the setup measurements.

| Vocabulary | Linear, ms | Indexed, ms |
| --- | ---: | ---: |
| Three original rows | 37.36 (35.29–40.54) | 44.04 (39.46–46.84) |
| 29 extra rows starting with `!` first | 178.89 (175.12–194.12) | 40.18 (39.93–54.73) |
| 29 extra rows starting with `!` last | 72.99 (72.13–73.31) | 40.54 (39.69–45.72) |
| 29 extra rows starting with `<` first | 184.70 (178.97–189.90) | 168.35 (167.33–185.50) |
| 29 extra rows starting with `<` last | 74.55 (72.99–77.24) | 86.51 (84.42–88.36) |

**Row order can reverse the result.** With the extra `<` rows last, linear lookup reaches the three hits in six row visits altogether. The miss still scans all 32 rows. The index needs four visits for the hits and 31 for the miss. Moving those same extra rows to the front raises the linear total from 38 to 125 visits per four probes and the indexed total from 35 to 93. A threshold based only on table size or first-byte frequencies would miss this distinction.

The index added `8 × (256 + row count)` bytes of route payload, or 2,072 and 2,304 bytes. Median setup across the five configurations ranged from 1.26 to 2.22 µs for the linear view and 3.45 to 7.76 µs for the indexed view, after shared validation. The numeric driver passed 36 observations with both views and the single-byte grammar passed 25 with the index. The timed batches exclude scanning, parsing and diagnostics. These measurements support keeping linear lookup as the default for the small vocabularies.

Run [`dispatch.sh`][dispatch-script] at the [research tag][dispatch-tag] for the first three configurations in the CSV. To repeat the reordered controls, append these commands to a copy of the script beside the original. The expected values use the driver's weighted sum of the four rows.

```sh
{ tail -n 3 shared.operators && head -n 29 shared.operators; } > reordered
mv reordered shared.operators
sample overlap_last 3212
sed -i '1,3!s/decimal </decimal !/' shared.operators
sample distinct_last 3212
```

#### A byte count can replace a loop

In the [manifest grammar][counted-case], the header specifies a byte count and the line index gives the first inadmissible offset. The payload is opaque. To return a source span the parser only needs to compare the count with the remaining extent. When the count fits, it advances once. A short read stops at the limit, reports `payload byte` and preserves the previous span. The failure is empty if no byte was available and consumed if the parser advanced. Zero succeeds with an empty span.

We replaced that operation with [repeated one-byte calls][byte-repeat] using the same limit and a private span until success. Both implementations passed the primitive checks and the 20 manifest observations, including recovery after a short line. The [timed test][byte-test] requests 65,535 bytes and varies the admissible extent between 65,535 and 65,534. It checks offsets, consumption, the expected label and the old span on failure. The short case uses a shorter limit on the same buffer.

Each process ran a direct, repeated, repeated and direct batch, with 16 pairs of success and failure per batch. We averaged each method's two times within the process. Values are median milliseconds per batch with the range across five processes. The [measurements](examples/ParsingCounts.csv) include run creation and disposal. They exclude file loading, line indexing and declaration recovery.

| Series | Direct span | Repeated byte parser |
| --- | ---: | ---: |
| Initial | 0.355 (0.237–0.365) | 181.060 (179.576–190.515) |
| Repeat | 0.354 (0.233–0.391) | 189.816 (185.857–193.290) |

For the [regular library replay](#which-hints-survive-a-failed-recovery) we timed the primitive separately because the full manifest check had an outstanding hint discrepancy. The direct path avoids a parser invocation per byte. Decoding, validating or transforming the payload would add work that this experiment omits. For reproduction use [the source-driver archive][counted-case] and `./check-count.sh` with its path at revision `524af94`.

#### What can a prebuilt reader change?

We compiled a [reader][reader] before supplying the expression grammar. The file can contain up to ten instructions with typed connections drawn from a closed vocabulary. For example, the following six rows use zero-based row numbers.

```text
N---
M0--
C015
Q---
G5--
E342
```

Row 0 recognizes a name. Row 1 converts its span to an expression. Row 2 recognizes the name once and uses that conversion if there is no call opener. After an opener, the arguments use entry 5. Rows 3 and 4 provide quoted and grouped expressions. Row 5 selects those rows and the named branch. The [validator][read-graph] requires earlier targets on all edges except reentry after a consumed group or call opener. This ordering rules out a cycle of nonconsuming edges. It also requires the optional call and its conversion to reference the same name row.

| Change after compilation | `x` | `f(x)` | `x_y` |
| --- | --- | --- | --- |
| Original graph | Name | Call | Name |
| Entry ends in 1, selecting just the conversion | Name | Failure at byte 1 | Name |
| Call and conversion select a second name row that disallows underscores | Name | Call | Failure at byte 1 |

In that experiment each failure consumed input and left no root. Consumption alone would still allow an enclosing ordinary choice to retry under [CoD v0.7.2][choice]. Each parse had fresh run and output owners, and the [client][reader-check] checked the tree after closing the run. The seven invalid graphs in [the script][reader-script] failed before its action marker in both modes. They include a bare name where an expression is required, an unguarded cycle and a call whose conversion expects a different name. This fixture reports a failed precondition for both invalid and unreadable files.

The `E` entry follows the validated named branch at each use. Changing only the entry byte to `S` reuses the selected name row and call decision saved during validation. Both modes allocate the same plan and passed all 25 expression observations. The [direct client][direct-atom] has those decisions in its compiled code. Quoting, grouping and the available constructors remain fixed in the reader. This tests one part of the [packaged parser design][image]. It leaves installation of a general grammar image and extension with new operations open.

The [measurements](examples/ParsingReader.csv) cover six shapes at 8, 64, 1,000 and 100,000 under a 512 KiB native stack. The run and result extents, reservation counts and requested bytes matched for each input. The graph lives separately in the grammar owner.

| Variant | Sampled native span, bytes | Median grammar preparation, µs (range) |
| --- | ---: | ---: |
| Direct | 62,592 | 16.97 (11.87–26.28) |
| Follow edges (`E`) | 64,672 | 42.18 (27.31–72.65) |
| Reuse decision (`S`) | 64,672 | 36.98 (27.32–67.48) |

Preparation covers 24 processes per variant. It includes graph file access, validation and plan construction in both reader modes. Both compute the cached decision. The difference between their preparation medians supplies no evidence of a cheaper validation algorithm. Each cell for a particular input and variant has just one timed batch of three parses. This experiment cannot establish a throughput ranking.

At [2ed3902][reader], run `reader/check.sh` from `workloads/level-3/fixity-expressions`. Run `STACK_KIB=512 REPEATS=3 ./depth.sh reader 8 64 1000 100000` and repeat with `current` for the direct client.

### What bounded stack costs in memory

We used the [tagged evaluation][evaluation-tag] and the [extended driver][resources] on the same Linux x86-64 host. The first six columns describe the direct CoD loop with 64-bit regional links at 100,000 operations. Pending depth counts unfinished levels above the root, inferred from the shape. `P` and `N` are used bytes in the run and result regions. Payload estimates count just the reachable expression and its argument lists. The last two columns give process peak resident memory in KiB, first in the full experiment and then in an independent repeat.

| Input | Pending | P bytes | N bytes | Payload bytes | Requested bytes | CoD KiB | Megaparsec KiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Nested calls | 100,000 | 28,800,552 | 12,000,160 | 7,200,048 | 38,000,647 | 41,676 / 42,004 | 287,124 / 287,180 |
| Groups | 100,000 | 9,600,528 | 4,800,160 | 4,800,048 | 14,400,623 | 16,148 / 16,164 | 136,516 / 136,608 |
| Sibling arguments | 1 | 32,000,840 | 6,400,280 | 6,400,120 | 34,701,027 | 39,452 / 39,788 | 100,708 / 100,748 |
| Additions | 1 | 22,400,504 | 9,600,192 | 9,600,048 | 29,700,645 | 33,372 / 33,268 | 101,756 / 101,764 |
| Powers | 100,000 | 20,000,528 | 12,800,160 | 9,600,048 | 31,900,623 | 34,064 / 34,040 | 115,016 / 115,036 |
| Missing outer close and recovery | 100,000 | 28,801,152 | 12,000,176 | 48 | 38,001,242 | 42,088 / 41,812 | 299,380 / 299,392 |

The contrast between additions and powers isolates a cost of waiting. Both trees have 200,001 expression nodes. The right-associative chain retains 3,199,968 more bytes in `N`. A flat argument list has only one unfinished call but uses more `P` space than nested calls. Expectations and other temporary work accumulate there. A missing close leaves only `y` from the next declaration reachable. Withholding a failed root protects the published result while the abandoned tree occupies space until release.

The [payload estimate][payload] uses 48 bytes per expression, 16 per argument and 8 per list head, excluding file and declaration roots. For example, each nested call adds one expression, one list head and one argument to the innermost name. The [CoD observer][region-observer] samples stack addresses and sums requests at intercepted reservations during the first parse. Padding, capacity and other allocation paths affect the extents. For nested calls the grammar, run and result capacities were 4,096, 28,803,072 and 12,001,280 bytes respectively. Preparing the reader raised grammar use from 256 to 648 bytes within the same capacity.

The CoD and GHC drivers read Linux `VmHWM` after three verified parses. This process measure includes runtime and input costs. On nested calls the [GHC driver][runtime-observer] also observed 116,340,432 live bytes at a collection, a runtime memory peak of 288,358,400 bytes and 8,649,731,504 bytes allocated across the batch. Only the process measure has the same scope on both sides. The working sets of the live trees alone cannot be compared from these counters.

#### Reproducing the resource comparison

[CoD observations](examples/ParsingRegions.csv) and [GHC observations](examples/ParsingRuntime.csv) retain 168 `matrix` rows and 48 `repeat` rows. Each row comes from one fresh process running three parses. The repeat covers the direct loop, both reader modes and Megaparsec at the endpoints. All repeated CoD samples matched the original stack spans, reservation counts, byte totals and regional extents and capacities. The direct span stayed at 62,592 bytes and the reader span at 64,672. The 512 KiB native limit and GHC’s 128 KiB runtime stack limit show which inputs completed under those budgets. A reservation sample gives only a lower bound on peak native use.

Run these commands in `workloads/level-3/fixity-expressions` at [d1b01a6][resources] with the [checked compiler][checked] and the tagged library. The driver first verifies a mixed expression in a separate process. To repeat just the endpoints, run the first loop with the size arguments `8 100000`.

```sh
for variant in current reader megaparsec
do
    STACK_KIB=512 GHC_STACK=128k REPEATS=3 ./depth.sh "$variant" 8 64 1000 100000
done
for variant in recursive ordinary transfer handwritten
do
    STACK_KIB=65536 REPEATS=3 ./depth.sh "$variant" 8 64 1000
done
```

The files preserve the driver columns with a series label and, for CoD, the implementation and optional reader entry. CoD separates loading and indexing from grammar preparation. GHC separates reading from evaluation of its parser to weak head normal form. The parent measures `launch_ns` through child exit, including all parses. Executables occupied 912,872 bytes for direct CoD, 966,504 for the two reader entries together and 6,081,640 for GHC. These sizes include different linked support.

The resource runs provide only one batch per cell in each series. Some smaller runs shared the host with a compiler check. At 100,000 groups the loop took less time than Megaparsec in both batches, while additions went the other way. Use the [rotated comparison](#how-close-is-the-loop-to-a-handwritten-parser) for the timing result at 1,000.

### Limits of the execution evidence

The [measured caller][formal-token] passes the operator token through a formal. In a separate compiler trial, capturing a locally created token directly in the repeat callback crashed on the next line after regional movement. The [movement checks][movement] now exercise the caller, a local token and an inlined loop separately. Only the version with the formal contributed to the timing comparison. A separate measurement could isolate callback and expectation construction costs.

The early loop experiments used the [parser contract at v0.4.0][parser-contract]. Their experimental entry points do not change the released API. For the rules governing retry and commitment today, see [CoD v0.7.2 on choice][choice] and [commitment][commit].

[issue]: https://github.com/e-wrks/cod-effects/issues/10
[review]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/README.md#writing-a-grammar-with-pcl
[swap]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/edits/reverse.diff
[manifest]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/Regular.cod
[frames]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/frames.manifest
[node]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/Tree.cod
[boundary]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/booter/library/pcl/Parsing.cod#L48-L51
[driver]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/README.md#regular-compiler-checks
[operators]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/operator-declarations/Reader.cod
[damage]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-backtracking/damaged.input
[nested]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/cut/Nested.cod
[commit]: https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/libraries/Parser.md#committing-to-a-production
[costs]: https://github.com/e-wrks/cod-seed/tree/24b4b4136b7a91254bf387b915644ece6f5d7a41/workloads/level-3/parser-authoring#byte-count-support-and-replay
[limit]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/edits/small.diff
[old-limit]: https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7872041956
[byte-control]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/ByteCount.cod
[choice]: https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/libraries/Parser.md#backtracking-at-choice
[mark]: https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/libraries/Parser.md#transactional-parsing-state
[rollback]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-backtracking/README.md
[baseline]: https://github.com/e-wrks/cod-seed/tree/3b3d3a78dd1661558f9177a6223914d532fe2d3d/workloads/level-3/parser-authoring
[signed]: https://docs.rs/winnow/latest/winnow/combinator/fn.cut_err.html
[json]: https://docs.rs/crate/winnow/latest/source/examples/json/parser_alt.rs
[editing]: https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7872754858
[recover]: https://docs.rs/chumsky/latest/chumsky/trait.Parser.html#method.recover_with
[result]: https://docs.rs/chumsky/latest/chumsky/struct.ParseResult.html#method.into_output_errors
[sequence]: https://docs.rs/winnow/latest/winnow/combinator/macro.seq.html
[spans]: https://docs.rs/winnow/latest/winnow/trait.Parser.html#method.with_span
[missing]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/operator-declarations/missing/reader.diff
[copy]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/edits/copy.diff
[rules]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/booter/library/pcl/Rules.cod
[monad]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/booter/library/monad/__modu__.cod
[false]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-2/cap-operations/BooleanOrChoice.cod
[delivery]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/Regular.cod#L80-L96
[unicode]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/operator-declarations/unicode.input
[crossing]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/Crossing.cod
[lists]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/operator-declarations/missing/README.md
[tag]: https://github.com/e-wrks/cod-seed/tree/pcl/megaparsec-9.8.3-baseline
[base]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/README.md#writing-a-grammar-with-pcl
[build]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/README.md
[compiler]: https://github.com/e-wrks/cod-seed/commit/53bc42559a6080b0a913eafbac897a4085a90994
[arguments]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/booter/library/pcl/Expressions.cod#L310-L346
[climb]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/booter/library/pcl/Expressions.cod#L348-L422
[cost-driver]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/level-3/fixity-expressions/IndexedCosts.cod
[cost-parser]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/level-3/fixity-expressions/CostParser.cod
[cost]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/level-3/fixity-expressions/README.md
[depth-manifest]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/level-3/transfer-manifest/README.md
[formulas]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/level-3/authored-operators/README.md
[protocol]: https://github.com/mrkkrp/megaparsec/blob/7a40f5d1b13ab4ff4736676566f6adf458aae8a4/Text/Megaparsec/Internal.hs#L129-L141
[depth-choice]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/booter/library/pcl/Choice.cod#L213-L260
[storage]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/Storage.md#relocation-and-publication
[lexical]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/Calls.md#direct-lexical-access
[transfer]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/ResultsAndCleanup.md#explicit-tail-transfer
[terminal]: https://github.com/e-wrks/cod-seed/blob/626d54cbb767b4568bd4535f768c58a567695afb/workloads/level-3/stored-expression-rule/README.md#terminal-delivery
[image]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/design/ParserCombinatorLibSupport.md#packaged-production-parser
[implementation]: https://github.com/e-wrks/cod-seed/blob/814b382ae4ba2115a009041f49e82bae47a53c58/booter/docs/ModuleGraph.md#explicit-tail-transfer
[depth]: https://github.com/e-wrks/cod-seed/blob/814b382ae4ba2115a009041f49e82bae47a53c58/workloads/level-2/tail-transfer/README.md#native-stack
[grammar-control]: https://github.com/e-wrks/cod-seed/blob/814b382ae4ba2115a009041f49e82bae47a53c58/workloads/level-3/stored-expression-rule/README.md#pending-calls-and-operators
[stack-observer]: https://github.com/e-wrks/cod-seed/blob/814b382ae4ba2115a009041f49e82bae47a53c58/workloads/level-2/tail-transfer/observe.c
[checked]: https://github.com/e-wrks/cod-seed/commit/58076d8e2be3e831b1923a5367ac234e179cda7a
[matched]: https://github.com/e-wrks/cod-seed/blob/407e856cc58184eab45f692a1d7081fd4f978db9/workloads/level-3/fixity-expressions/README.md#depth-and-repeated-parsing
[convention]: https://github.com/e-wrks/cod-seed/blob/407e856cc58184eab45f692a1d7081fd4f978db9/booter/docs/ModuleGraph.md#explicit-tail-transfer
[depth-driver]: https://github.com/e-wrks/cod-seed/blob/407e856cc58184eab45f692a1d7081fd4f978db9/workloads/level-3/fixity-expressions/Depth.cod
[hs-driver]: https://github.com/e-wrks/cod-seed/blob/407e856cc58184eab45f692a1d7081fd4f978db9/workloads/level-3/fixity-expressions/Depth.hs
[observer]: https://github.com/e-wrks/cod-seed/blob/407e856cc58184eab45f692a1d7081fd4f978db9/workloads/level-3/fixity-expressions/observe_depth.c
[depth-mark]: https://github.com/e-wrks/cod-seed/blob/407e856cc58184eab45f692a1d7081fd4f978db9/workloads/level-3/fixity-expressions/depth.sh#L45-L54
[loop]: https://github.com/e-wrks/cod-seed/blob/8b71bee3e002cd24b1f00cd86286da9b18bfb193/booter/library/pcl/Expressions.cod#L499
[action]: https://github.com/e-wrks/cod-seed/blob/8b71bee3e002cd24b1f00cd86286da9b18bfb193/workloads/level-3/fixity-expressions/Expressions.cod#L110
[loop-tag]: https://github.com/e-wrks/cod-seed/tree/pcl/loop-protocol-trial
[typed-revision]: https://github.com/e-wrks/cod-seed/commit/164f1dfda9939106154f83a0fbb7552113a10e3f
[typed]: https://github.com/e-wrks/cod-seed/blob/164f1dfda9939106154f83a0fbb7552113a10e3f/booter/library/pcl/Expressions.cod#L597-L638
[numeric-typed]: https://github.com/e-wrks/cod-seed/blob/164f1dfda9939106154f83a0fbb7552113a10e3f/workloads/level-3/authored-operators/NumericTerms.cod#L109-L127
[calls-typed]: https://github.com/e-wrks/cod-seed/blob/164f1dfda9939106154f83a0fbb7552113a10e3f/workloads/level-3/fixity-expressions/CostParser.cod#L39-L65
[pending-check]: https://github.com/e-wrks/cod-seed/blob/164f1dfda9939106154f83a0fbb7552113a10e3f/workloads/level-3/fixity-expressions/CheckPending.cod
[private-close]: https://github.com/e-wrks/cod-seed/blob/164f1dfda9939106154f83a0fbb7552113a10e3f/booter/library/pcl/Expressions.cod#L723-L744
[slot]: https://github.com/e-wrks/cod-seed/blob/164f1dfda9939106154f83a0fbb7552113a10e3f/booter/library/pcl/Expressions.cod#L787-L832
[fixed]: https://github.com/e-wrks/cod-seed/blob/c30e0889e55ee44606af5272c980af7b40ed617d/workloads/level-3/fixity-expressions/FixedFormula.cod
[rotated]: https://github.com/e-wrks/cod-seed/blob/c30e0889e55ee44606af5272c980af7b40ed617d/workloads/level-3/fixity-expressions/README.md#depth-and-repeated-parsing
[dispatch-tag]: https://github.com/e-wrks/cod-seed/tree/pcl/dispatch-trial
[dispatch]: https://github.com/e-wrks/cod-seed/blob/b63679faf94ec59c9b287f00449704ab589de478/workloads/level-3/authored-operators/README.md#prepared-lookup-experiment
[dispatch-script]: https://github.com/e-wrks/cod-seed/blob/b63679faf94ec59c9b287f00449704ab589de478/workloads/level-3/authored-operators/dispatch.sh
[probes]: https://github.com/e-wrks/cod-seed/blob/b63679faf94ec59c9b287f00449704ab589de478/workloads/level-3/authored-operators/CompareDispatch.cod
[routes]: https://github.com/e-wrks/cod-seed/blob/b63679faf94ec59c9b287f00449704ab589de478/booter/library/pcl/Fixities.cod#L65-L106
[counted-case]: https://github.com/e-wrks/cod-seed/blob/524af948c167651c82e71fefeba0c6c5f55baa64/workloads/level-3/transfer-manifest/README.md#counted-payload-cost
[byte-repeat]: https://github.com/e-wrks/cod-seed/blob/524af948c167651c82e71fefeba0c6c5f55baa64/workloads/level-3/transfer-manifest/RepeatedBytes.cod
[byte-test]: https://github.com/e-wrks/cod-seed/blob/524af948c167651c82e71fefeba0c6c5f55baa64/workloads/level-3/transfer-manifest/CheckByteCount.cod
[reader]: https://github.com/e-wrks/cod-seed/blob/2ed3902b06aa02b5cb6b3bcfbb27e96b3172ddac/workloads/level-3/fixity-expressions/reader/README.md
[read-graph]: https://github.com/e-wrks/cod-seed/blob/2ed3902b06aa02b5cb6b3bcfbb27e96b3172ddac/workloads/level-3/fixity-expressions/reader/ReadGraph.cod
[reader-check]: https://github.com/e-wrks/cod-seed/blob/2ed3902b06aa02b5cb6b3bcfbb27e96b3172ddac/workloads/level-3/fixity-expressions/reader/CheckReader.cod
[reader-script]: https://github.com/e-wrks/cod-seed/blob/2ed3902b06aa02b5cb6b3bcfbb27e96b3172ddac/workloads/level-3/fixity-expressions/reader/check.sh
[direct-atom]: https://github.com/e-wrks/cod-seed/blob/2ed3902b06aa02b5cb6b3bcfbb27e96b3172ddac/workloads/level-3/fixity-expressions/CostAtom.cod
[evaluation]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/Evaluation.md
[authoring]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/README.md#writing-a-grammar-with-pcl
[reentry]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/authored-operators/CheckPublicExit.cod
[resources]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/README.md#depth-and-repeated-parsing
[payload]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/Evaluation.md#where-the-bytes-go
[region-observer]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/observe_depth.c
[runtime-observer]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/Depth.hs
[formal-token]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/Depth.cod#L144-L166
[evaluation-tag]: https://github.com/e-wrks/cod-seed/tree/pcl/public-reader-evaluation
[parser-contract]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/libraries/Parser.md
[movement]: https://github.com/e-wrks/cod-seed/tree/main/workloads/level-3/fixity-expressions#borrowed-outputs-across-synchronous-callbacks

[regular]: https://github.com/e-wrks/cod-seed/tree/47b5362961be71025755dbc3dc0d28f429e4940a
[latest]: https://github.com/e-wrks/cod-seed/tree/0ca5f04df62290e30f3d173e86d404872a0d7ef6
[layers]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-backtracking/Layers.cod
[cleanup]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/parser-authoring/BoundCleanup.cod
[regular-depth]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/fixity-expressions/depth.sh
[regular-count]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/transfer-manifest/CheckByteCount.cod
[manifest-probe]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/transfer-manifest/IndexedManifest.cod#L352-L378
[tooling]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/fixity-expressions/Tooling.cod#L21-L30
[recover-impl]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/booter/library/pcl/Choice.cod#L433-L477
[observing]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/booter/library/pcl/Choice.cod#L223-L269
[manifest-build]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/transfer-manifest/README.md#L92-L112
[count-check]: https://github.com/e-wrks/cod-seed/blob/47b5362961be71025755dbc3dc0d28f429e4940a/workloads/level-3/transfer-manifest/check-count.sh
