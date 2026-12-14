# What a Grammar Author Has to Write

Working paper · [Authoring evaluation, round two][issue] · [Programs and fixtures][files]

## Abstract

How much of a state-dependent grammar can a CoD author express directly with `pcl`? We compare a public CoD parser with Megaparsec 9.8.3 on a language where a declaration changes how later expressions group. Both readers matched 34 statements before and after an extension. Each author added one production and changed one choice. A difference emerged in error reporting. The Haskell reader’s recursive rule retains the two operators that disagree. The CoD library reports the second, leaving the grammar author to reconstruct the first. A separate experiment puts the choice of a recursive list policy in the calling production. The broader comparison of authoring effort remains open.

## A declaration changes the next expression

Read this file from top to bottom.

```text
a <+> b
infixl 6 (<+>)
a <+> b <+> c
infixr 8 (**)
f(g(a <+> b ** c ** d), (x <+> y) ** z)
```

The first line must fail. The third means `(a <+> b) <+> c`. The first argument on the last line contains `a <+> (b ** (c ** d))`. The second uses parentheses to change the tree. A reader that collects every declaration before processing the first line gets an observable answer wrong.

This workload comes from [Edh’s operator examples][tour]. In the [Edh declaration parser][edh-decl], a new spelling enters the parser’s dictionary with its fixity, precedence and source location. [Token recognition][edh-token] and [expression parsing][edh-climb] consult the active vocabulary. The latter saves the state before a candidate operator and can leave it for the enclosing expression. An existing spelling can identify the original declaration when a proposed override conflicts.

Here the custom operators belong to the **language being read**. The CoD author writes an ordinary client of the [public parser library][pcl]. CoD’s bootstrap compiler uses its [own expression parser][booter]. Its support for custom notation in CoD source does not enter this comparison. The experiment requires no change to the booter grammar or to CoD’s module selection rules.

### A small language for the comparison

The [reference][hs] isolates the dependence on earlier input. It omits Edh procedure bodies, evaluation, namespaces and its wider token repertoire. In particular, these rules specify the experiment only.

* Each file starts empty. Each nonblank fixture line contains one declaration or expression. LF and final EOF terminate statements. The input alphabet is ASCII, so character and byte offsets coincide.
* `infixl`, `infixr` and `infix` give left, right and nonassociative grouping. A declaration has a nonnegative decimal rank and a parenthesized spelling. The cases use small ranks. Recognize the full contiguous run of characters from `<>+*%=?`. Identifiers contain lowercase letters. Handle horizontal space between tokens.
* An accepted declaration makes its spelling available to subsequent expressions. Repeating the same rank and direction keeps the first declaration. A conflict reports both sites and leaves the original active. Any malformed statement must leave the vocabulary unchanged.
* Calls take zero or more comma-separated expressions. A group or argument begins with no inherited precedence threshold. At equal rank, two left operators group left and two right operators group right. Reject mixed directions and nonassociative chains unless parentheses resolve them. This last choice follows the [CoD v0.4.0 grouping table][grouping]. The reference makes no claim that all Edh tie cases behave identically.
* Each expression retains the declaration selected by each operator occurrence. Recover one diagnostic per bad line and continue. A later definition cannot repair an earlier unknown use.

## What the Megaparsec author writes

### Publication and recovery

```haskell
source :: Parser [Row]
source = rows Map.empty
  where
    statement ops = declaration ops <|> Parsed <$> expression ops
    rows ops = (eof $> []) <|> do
        row <- withRecovery recover (space0 *> statement ops <* end)
        let next = case row of
                Define d@(Decl sym _) -> Map.insert (spelling sym) d ops
                _ -> ops
        (row :) <$> rows next
    end = label "end of statement" (void (char '\n') <|> eof)
    recover err = Rejected err <$ takeWhileP Nothing (/= '\n') <* end
```

A declaration returns a candidate. Only the enclosing rule knows that the terminator succeeded. The map passed to the next statement changes at exactly one site. For `infixl 9 (%%) junk`, the declaration itself can succeed while its terminator fails. The following `x %% y` must still report an unknown operator. Rewinding an input cursor alone would not undo a write to a mutable operator table.

### The recursive decision

```haskell
expression :: Operators -> Parser Expr
expression ops = climb Nothing
  where
    climb parent = term >>= more
      where
        more lhs = optional (lookAhead symbol) >>= \case
            Nothing -> pure lhs
            Just op -> case Map.lookup (spelling op) ops of
                Nothing -> reject op (Unknown op)
                Just d@(Decl _ fixity) ->
                    case decide parent fixity of
                        Yield -> pure lhs
                        Clash previous -> reject op (Ambiguous op previous)
                        Take -> do
                            void symbol
                            rhs <- climb (Just (op, fixity))
                            more (Binary lhs op d rhs)

    term = label "term" (grouped <|> named)
    grouped = Group <$> getOffset <* punct '(' <*> climb Nothing <*> close
    named = do
        name <- identifier
        let arguments = climb Nothing `sepBy` punct ','
        suffix <- optional (punct '(' *> (Call name <$> arguments <*> close))
        pure (maybe (Name name) id suffix)
    close = lexeme (char ')' *> getOffset)
```

The [decision function][decision] compares the pending operator with the candidate. The scanner looks ahead before the decision. Only `Take` consumes the spelling and commits to parsing a right operand. So `f(a <+> )` reports a missing term at the closing parenthesis. A weaker operator remains available to the caller. This reference scans an accepted spelling twice. It favors clarity for the authoring trial. The written `try` in the [keyword parser][keyword] covers the identifier boundary, allowing `infixlater(a)` to parse as a call.

### A change to make after the first version works

Add `operator (<+>)` to reuse an existing declaration without restating the rank. An unknown spelling must fail. Compare the [entire Haskell edit][edit] with the corresponding CoD diff. The Haskell author adds one alternative and the following production.

```haskell
inherit :: Operators -> Parser Row
inherit ops = do
    _ <- keyword "operator"
    sym <- between (punct '(') (punct ')') symbol
    case Map.lookup (spelling sym) ops of
        Nothing -> reject sym (Unknown sym)
        Just old -> pure (Reuse sym old)
```

The expression parser, table publication, recovery and AST types stay unchanged. In the [extension fixture][edit-input], `operatorlater(a)` remains a call and `operator (<+>) junk` leaves the original binding intact. Before the extension, `operator` can start an ordinary call. Its bad argument exposes the expected set of a term and a closing parenthesis. After the extension, the declaration keyword commits to a different production. Compare the [original][before] and [revised][after] errors as well as the unchanged trees.

## What the CoD author writes with the existing library

The [numeric client][numeric] reads its vocabulary from a separate file. Its [expression code][terms] gives one table to the library. The [same-file reader][reader] can still use that interface. It builds a view of the accepted declarations at the start of each statement. The table’s visible length is `file.count`. While an expression runs, the [scanner and constructors][cod-expression] see that exact view, including in nested arguments. Each binary node records where its operator was written and which declaration it used.

### Who commits the change?

Both authors postpone publication until the statement succeeds. Megaparsec passes a new map to the next invocation of `rows`. In CoD, [`declaration`][cod-declaration] writes a candidate into a draft row. The enclosing production checks for the line boundary, writes the fixity into the next slot and advances the count. For `infixl 9 (%%) junk`, the production returns at `junk` before it writes the slot or changes the count. The expression branch delegates its terminator check to `expression_line`.

<details>
<summary>Complete CoD statement, recovery and file productions</summary>

```cod
proc statement(ref file:File in N, ref input:const SourceBytes in S, ref lines:const SourceLines in S,
    ref run:ParseSession in P, ref issue:Diagnostic in P, ref row:Row in N) -> void
    where {owner N, const owner S, owner P} {
    spaces(input, run);
    val past <- 0:UInt64;
    const val indexed <- try_line_past(input, lines, run.state.offset, past);
    assert indexed;
    const ref table = infix_table(file.bytes, file.rows, file.count);
    ordered_choice(
        () => {{ declaration(table, input, run, issue, row) }},
        () => {{ parsed(table, input, run, issue, row, past) }},
        run, issue);
    if (run.outcome != (ConsumedSuccess:ParseOutcome)) return;
    if (row.kind != (Parsed:Kind)) {
        if (run.state.offset != past) {
            reject_token(run, input, issue, 1:UInt64, Label:Expectation, "end of statement");
            run.outcome <- ConsumedFailure:ParseOutcome;
            return
        };
        if (past < input.size) { run.move_cursor(past + 1:UInt64) }
    };
    if (row.kind == (Define:Kind)) {
        const ref rows = file.rows;
        val index <- file.count;
        rows[index].first <- row.first;
        rows[index].past <- row.past;
        rows[index].rank <- row.rank;
        rows[index].associativity <- row.direction;
        (file.count <- file.count + 1:UInt64):void
    };
    run.state.published <- run.state.published + 1:UInt64
}

proc line(ref file:File in N, ref input:const SourceBytes in S, ref lines:const SourceLines in S,
    ref run:ParseSession in P, ref issue:Diagnostic in P) -> void where {owner N, const owner S, owner P} {
    const ref row = new_row(file);
    val before <- run.state.registered;
    with_line_recovery(() => {{ statement(file, input, lines, run, issue, row) }}, input, lines, run, issue);
    if (run.state.registered != before &&
        row.kind != (Unknown:Kind) && row.kind != (Conflict:Kind) && row.kind != (Ambiguous:Kind)) {
        row.kind <- Syntax:Kind;
        (row.first <- issue.offset):void
    };
    append_row(file, row)
}

proc read_file(ref file:File in N, ref input:const SourceBytes in S, ref lines:const SourceLines in S,
    ref run:ParseSession in P, ref issue:Diagnostic in P) -> void where {owner N, const owner S, owner P} {
    repeat_to_end(() => {{ line(file, input, lines, run, issue) }}, input, run, issue)
}
```

</details>

The [driver][cod-run] allocates spelling bytes, fixity rows and trees in a result region. A separate parse region owns the session and diagnostics. The driver reads the diagnostics before closing the parse region, then traverses the rows and trees while the source revision remains open. Failed drafts can occupy space until the result region closes. Rolling back the visible table only requires leaving `file.count` unchanged.

### Adding one alternative

| Author’s task | [Megaparsec diff][edit] | [CoD diff][cod-edit] |
| --- | --- | --- |
| Recognize `operator (<+>)` | Add `inherit` using the current map and the existing token parsers | Add `inherit` using the current table and the existing `spelling` production |
| Insert the alternative | Put `inherit ops` between two uses of `<\|>` in `statement` | Nest a second `ordered_choice` in the expression branch of `statement` and pass the session and diagnostic again |
| Keep the original definition | Return `Reuse sym old` | Write `Reuse` and the two endpoints of the original spelling into the draft |

The new CoD production names three owner roles. The table and draft belong to `N`, the source bytes to `S` and the parse session and diagnostic to `P`. Both edits leave the tree types, imports, expression rule, publication, recovery and driver unchanged.

```cod
proc inherit(ref table:const InfixTable in N, ref input:const SourceBytes in S,
    ref run:ParseSession in P, ref issue:Diagnostic in P, ref row:Row in N) -> void
    where {owner N, const owner S, owner P} {
    if (!match_keyword(lower, run, input, issue, "operator")) return;
    if (!spelling(input, run, issue, row)) return;
    val index <- table.infix_at(input, row.first, row.past);
    if (index == table.count) { reject(row, Unknown:Kind, run, issue); return };
    row.kind <- Reuse:Kind;
    row.original <- table.rows[index].first;
    row.end <- table.rows[index].past
}
```

### A diagnostic that requires another walk

Consider the third line in the [additional input][ties].

```text
infix 7 (<=>)
infixr 8 (**)
a <=> f(b <=> c) ** d <=> e
```

The last `<=>` at byte 50 conflicts with the occurrence at byte 30. The declaration at byte 9 explains the rule. The closer occurrence inside `f` belongs to another expression. The higher precedence of `**` makes `f(b <=> c) ** d` the right operand of the first `<=>` on that line.

The Haskell rule passes the earlier token to `climb`, so `Clash` can return it directly. The CoD [expression loop][loop] reports the offending span. To recover the earlier one, the baseline author wrote [a backward scan][cod-conflict] that skips balanced parentheses and tighter operators. This works in the reduced alphabet. Quoted text containing parentheses would complicate the scan. A useful library improvement would give the grammar both occurrences at the point of conflict and preserve the expected items used by existing callers.

## Running and inspecting the comparison

With Bash, GNU patch and GHC with Megaparsec 9.8.3 available, run from this repository’s root.

```sh
bash papers/examples/grammar-authoring/compare.sh
```

The [driver][runner] compiles the reference, applies the one-production edit in a temporary directory, and rebuilds. Both builds read [live.input][live] followed by [fresh.input][fresh] in one process, then read [edit.input][edit-input] in another. The two-file control detects vocabulary leaked across runs. The final line of the second file ends at EOF without LF.

The [expected output][expected] has one row per statement in source order. `<+>@25..28#18` identifies the complete half-open byte span of an occurrence and the offset of the original declaration’s spelling. Call suffixes record the end after the closer. Groups retain their own span. Errors carry the offending span or failure offset and, where applicable, the earlier site or expected items. This is a comparison format. Wrappers may adapt each reader’s normal output without interpreting the grammar for it.

| Observation | Expected result |
| --- | --- |
| Before and after declaration | `<+>` is unknown at byte 2, then groups left using the definition at byte 18 |
| Overlapping spellings | `<+>>` fails as one token at bytes 93–97 before its declaration. Both spellings later occur in one tree |
| Compatible and conflicting declarations | The repeat and both conflicts cite byte 18. The next expression still groups left |
| Nonassociativity and recovery | The second `<=>` fails at byte 219. The grouped version succeeds |
| Failed publication | Trailing junk fails at byte 255. `%%` is unknown at 262 and becomes usable after its definition at 277 |
| Fresh file and mixed directions | `<+>` is unknown again, then groups right. An equal-rank left operator conflicts at byte 58. Parentheses resolve it |

The [baseline check][cod-check] in `cod-seed` builds the CoD reader before and after the edit and passes both paths to the driver. Each receives one or two filenames and writes the normalized rows to standard output.

```sh
bash papers/examples/grammar-authoring/compare.sh /path/to/cod-before /path/to/cod-after
```

We used GHC 9.10.3 with Megaparsec 9.8.3 and the [checked booter at 18d11f6][cod-booter] with the library in [119ffe1][cod-check]. All four builds matched 34 statements each. Both CoD builds also matched the [six additional rows][ties-expected] including the two conflict sites, a nested unknown operator and recovery into `ok()`. The [trace formatter][formatter] takes spelling slices from the source and renders the closing-parenthesis label as the reference literal. The comparisons establish agreement on these normalized observations. They leave diagnostic wording, stack behavior and throughput outside the measurement.

## A separate paired comparison of recursive lists

This additional test uses a different grammar. Names beginning with `s` still require a term after every comma. Other calls allow a single final comma after an argument, so `f(x,)` succeeds and `strict(x,)` fails. The choice comes from the name just read.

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

The [19-line fixture][lists] exercises both nesting orders, reuse at sibling depth, whitespace, bad commas, a missing operand and a later declaration. The original strict grammar publishes three declarations and recovers sixteen errors. The mixed grammar publishes nine and recovers ten. Both reject `f(x,,y)`. In the strict version the next item must be a term. In the permissive version the failing position also admits a closing parenthesis. The error therefore exposes the choice of policy even on a line that fails in both versions.

The [list driver][list-runner] runs this smaller comparison against a built `cod-seed` checkout containing [d1b01a6][source]. It takes a private archive of the sources and uses the checkout’s checked booter, providers, runtime and Clang. The observed run used the [58076d8 build][boot], GHC 9.10.3, Megaparsec 9.8.3 and parser-combinators 1.3.0. The unchanged `IndexedCosts` reader retained all 25 observations after the library patch. The [CoD trace][codtrace] walks the results after the parse region closes and the [Haskell trace][hstrace] follows the same declaration order.

```sh
bash papers/examples/grammar-authoring/lists.sh /path/to/cod-seed
```

## Conclusion

The existing public CoD library lets a grammar author make vocabulary changes visible at one point and extend the grammar as locally as the Megaparsec author in this example. Counting changed definitions alone misses two costs. The CoD edit repeats the session and diagnostic at a nested choice, and the baseline grammar reconstructs information the expression loop already had when it rejected a chain. The next comparison asks which of those costs the library can remove while preserving commitment, diagnostics and result lifetimes. The separate list trial shows how one policy moved back to the calling production. Authoring parity across [counted input][counted], [ordered alternatives][choices] and [tooling recovery][tooling] remains open.

[Round one][resources] records the resource evidence. Authoring is the primary question in [round two][issue]. The LLVM optimization comparison remains deferred until `cfe` can build the matched workloads.

[issue]: https://github.com/e-wrks/cod-effects/issues/10
[files]: examples/grammar-authoring/
[reference]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/Reference.hs#L150-L161
[atom]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/CostAtom.cod
[loop]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/booter/library/pcl/Expressions.cod#L658-L774
[library]: examples/grammar-authoring/library.diff
[grammar]: examples/grammar-authoring/grammar.diff
[builder]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/CostParser.cod#L22-L46
[lists]: examples/grammar-authoring/arguments.cost
[counted]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/transfer-manifest/InlineFrame.cod#L14-L51
[choices]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/transfer-manifest/Manifest.cod#L50-L90
[tooling]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/fixity-expressions/Tooling.cod#L31-L48
[source]: https://github.com/e-wrks/cod-seed/commit/d1b01a664b1e607550512e3cf616690217733445
[boot]: https://github.com/e-wrks/cod-seed/commit/58076d8e2be3e831b1923a5367ac234e179cda7a
[codtrace]: examples/grammar-authoring/Trace.cod
[hstrace]: examples/grammar-authoring/Trace.hs
[pcl]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/libraries/Parser.md
[tour]: https://github.com/e-wrks/edh/blob/a2e9b95ef1f84cc5677499512c69d4b03a12cbdc/Tour/operator.edh#L2-L55
[edh-decl]: https://github.com/e-wrks/edh/blob/a2e9b95ef1f84cc5677499512c69d4b03a12cbdc/elr/src/Language/Edh/Parser.hs#L1043-L1141
[edh-token]: https://github.com/e-wrks/edh/blob/a2e9b95ef1f84cc5677499512c69d4b03a12cbdc/elr/src/Language/Edh/Parser.hs#L1785-L1807
[edh-climb]: https://github.com/e-wrks/edh/blob/a2e9b95ef1f84cc5677499512c69d4b03a12cbdc/elr/src/Language/Edh/Parser.hs#L2215-L2279
[booter]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/booter/cod/syntax/ExpressionParser.cod#L4422-L4450
[grouping]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/Source.md#user-defined-infix-fixity
[numeric]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/authored-operators/IndexedFormulas.cod#L403-L433
[terms]: https://github.com/e-wrks/cod-seed/blob/d1b01a664b1e607550512e3cf616690217733445/workloads/level-3/authored-operators/NumericTerms.cod#L109-L127
[resources]: CostOfComposableParsing.md
[hs]: examples/grammar-authoring/Operators.hs
[decision]: examples/grammar-authoring/Operators.hs#L87-L96
[keyword]: examples/grammar-authoring/Operators.hs#L110-L111
[edit]: examples/grammar-authoring/inherit.diff
[edit-input]: examples/grammar-authoring/edit.input
[before]: examples/grammar-authoring/before.expected
[after]: examples/grammar-authoring/after.expected
[runner]: examples/grammar-authoring/compare.sh
[list-runner]: examples/grammar-authoring/lists.sh
[live]: examples/grammar-authoring/live.input
[fresh]: examples/grammar-authoring/fresh.input
[expected]: examples/grammar-authoring/operators.expected
[reader]: https://github.com/e-wrks/cod-seed/blob/119ffe142f6c3e6ca23aac79755741aadb05b420/workloads/level-3/operator-declarations/Reader.cod
[cod-expression]: https://github.com/e-wrks/cod-seed/blob/119ffe142f6c3e6ca23aac79755741aadb05b420/workloads/level-3/operator-declarations/Reader.cod#L118-L165
[cod-declaration]: https://github.com/e-wrks/cod-seed/blob/119ffe142f6c3e6ca23aac79755741aadb05b420/workloads/level-3/operator-declarations/Reader.cod#L167-L212
[cod-run]: https://github.com/e-wrks/cod-seed/blob/119ffe142f6c3e6ca23aac79755741aadb05b420/workloads/level-3/operator-declarations/Reader.cod#L418-L442
[cod-edit]: https://github.com/e-wrks/cod-seed/blob/119ffe142f6c3e6ca23aac79755741aadb05b420/workloads/level-3/operator-declarations/inherit.diff
[cod-conflict]: https://github.com/e-wrks/cod-seed/blob/119ffe142f6c3e6ca23aac79755741aadb05b420/workloads/level-3/operator-declarations/Reader.cod#L214-L257
[ties]: https://github.com/e-wrks/cod-seed/blob/119ffe142f6c3e6ca23aac79755741aadb05b420/workloads/level-3/operator-declarations/ties.input
[ties-expected]: https://github.com/e-wrks/cod-seed/blob/119ffe142f6c3e6ca23aac79755741aadb05b420/workloads/level-3/operator-declarations/ties.expected
[cod-check]: https://github.com/e-wrks/cod-seed/blob/119ffe142f6c3e6ca23aac79755741aadb05b420/workloads/level-3/operator-declarations/README.md
[formatter]: https://github.com/e-wrks/cod-seed/blob/119ffe142f6c3e6ca23aac79755741aadb05b420/workloads/level-3/operator-declarations/render.py
[cod-booter]: https://github.com/e-wrks/cod-seed/commit/18d11f69fe7e09eb06ce5007e0692960e7a3b0c9
