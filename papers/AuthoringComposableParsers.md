# What a Grammar Author Has to Write

Working paper · [Authoring evaluation, round two][issue] · [Programs and fixtures][files] · [Complete source comparison][review] · [Assessment](#where-the-authoring-work-remains) · [Passing a value](#passing-a-parsed-value-to-the-next-rule) · [Reusing a rule](#one-rule-in-three-positions) · [Scoped rejection](#when-the-library-handles-rejection) · [Borrowed context](#passing-a-record-or-installing-it) · [Sharing across grammars](#what-a-second-grammar-can-reuse) · [Declarative choice](#what-controls-the-order-of-alternatives) · [Nested choice](#when-does-a-group-have-its-own-diagnostic) · [Cap-qualified actions](#what-belongs-on-a-grammar-line)

## Abstract

How much of a state-dependent grammar can a CoD author change in one place? We compared complete edits with Megaparsec 9.8.3. Both readers matched 34 statements before and after adding an operator declaration form. In CoD, borrowing lexical slots removed 40 context arguments from two productions, although the complete edit grew once we counted the adapters and runner. Five rules can now share one executable expression. Reordering them takes one line in both languages. A separate experiment shows that a scoped exit can prevent a failed parse from reaching a user mapper. A shared checkpoint can erase the effect of grouping on diagnostics. Giving the nested choice a separate boundary recovers the expected error. In a later private grammar using `Parsing::action`, adding the copy rule matched the reference edit size. The earlier pcl policy required an extra edit to retry a complete rule. With [automatic backtracking](#who-restores-a-rejected-alternative) the same rule bodies can appear in either order. We measure agreement on the intended grammar and record differences in rejection and diagnostics separately.

## Who restores a rejected alternative?

The manifest has two rules starting with `frame` and a name. If the next token is `[`, the reader needs a length and payload. If it is `=`, the reader needs a reference. A grammar author should be able to exchange the two rules without changing either one.

```cod
action rule = note <|> reference <|> frame <|> copy <|> route
```

On `frame first [4]:ABCD`, reference rejects at byte 12. Choice restores byte 0 and the inline rule reads four payload bytes. In the other order, `frame first = previous` reaches the reference by the same route. If the input is `frame first [x]:ABCD`, keep the length error at 13 even when a later rule rejects immediately. A catch-all alternative would accept that line. For a diagnostic, put recovery around the declaration and let it continue with the next line.

We ran both orders on this single six-line file. Each order produced the same results at both regional widths.

```text
frame first [4]:ABCD
frame first = previous
frame first [x]:ABCD
copy first from previous
frame first ?
note z 0:
```

The first two lines produced an inline frame and a reference. The bad length in line three remained at file byte 57. The copy that followed survived. At byte 102 the two failures agreed on the position, so the diagnostic named both `[` and `=`. The last note published an empty payload. In a separate [short-payload test][current-short], the reader reported the missing byte at 60, then accepted the next frame at 61 in either order.

A second distinction appears on `copycat nope from old` in the [edit fixture][current-edits]. The keyword reader rejects the name at its second `c`. Its cursor never advanced. The diagnostic still points four bytes into the name, at file byte 347. The Megaparsec comparison reports alternatives at the line start, byte 343.

The [pcl decision](https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7868323643) places one checkpoint at each choice. Either arm can consume before rejection. A successful false or zero ends the choice. A subsequent rejection outside that choice cannot reopen it. A checked departure skips the fallback. [Grouping](examples/Grouping.cod) shows why the farthest error must survive even after the retry cursor returns to entry.

A grammar author also decides which changes belong to the parse. When reading operator declarations, `run.state.visible` is a [branded prefix length](https://github.com/e-wrks/cod-lang/blob/0d5c019547da692303443c3df606b473fae533f3/docs/IdiomaticCoD.md#keep-operator-declarations-local-to-a-parse). Initialize a new row before advancing this mark. A later rejection restores the old mark, so an alternative can reuse the discarded row. Earlier rows must remain intact. I/O and writes through unrelated references remain observable.

In the operator grammar a bare `infixl` can now succeed as a name and `infixl(x)` as a call. The older reader stopped both at the missing rank. The line `infixl 4` still fails at the missing opening parenthesis. Later declarations and expressions survive all three cases. If the language reserves a word even when its declaration is incomplete, the author must express that restriction. The reach of an explicit cut remains a separate question.

We use Megaparsec 9.8.3 as an independent comparison. Its author can place `try` at a shared prefix or around a complete rule. Historical measurements below retain the policy, source and drivers of each experiment. The current [decimal and scoped exit examples](#reproducing-the-comparison) and [nested choices](#a-pair-of-actions-can-share-the-wrong-checkpoint) use the revised library directly.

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

The older measurements use the sources at their cited revisions. For their matching drivers, extract [the paper examples before automatic backtracking](https://github.com/e-wrks/cod-effects/tree/38c114ad53ca61444ffd76446b57a32a098ea91b/papers/examples) and use the compiler named in each comparison. Current drivers use the [backtracking stage][backtrack-stage].

The [numeric client][numeric] reads its vocabulary from a separate file. Its [expression code][terms] gives one table to the library. The [same-file reader][reader] can still use that interface. It builds a view of the accepted declarations at the start of each statement. The table’s visible length is `file.count`. While an expression runs, the [scanner and constructors][cod-expression] see that exact view, including in nested arguments. Each binary node records where its operator was written and which declaration it used.

### Who commits the change?

Both authors postpone publication until the statement succeeds. Megaparsec passes a new map to the next invocation of `rows`. In CoD, [`declaration`][cod-declaration] writes a candidate into a draft row. The enclosing production checks for the line boundary, writes the fixity into the next slot and advances the count. For `infixl 9 (%%) junk`, the production returns at `junk` before it writes the slot or changes the count. The expression branch delegates its terminator check to `expression_line`.

<details>
<summary>Complete CoD statement, recovery and file productions</summary>

```cod
proc statement(ref file:File in N, ref input:const SourceBytes in S, ref lines:const SourceLines in S,
    ref run:ParseSession in P, ref issue:Diagnostic in P, ref row:Row in N) -> void
    where [owner N, const owner S, owner P] {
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
    ref run:ParseSession in P, ref issue:Diagnostic in P) -> void where [owner N, const owner S, owner P] {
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
    ref run:ParseSession in P, ref issue:Diagnostic in P) -> void where [owner N, const owner S, owner P] {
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
    where [owner N, const owner S, owner P] {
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

The Haskell rule passes the earlier token to `climb`, so `Clash` can return it directly. The CoD [expression loop][loop] reports the offending span. To recover the earlier one, the baseline author wrote [a backward scan][cod-conflict] that skips balanced parentheses and tighter operators. This works in the reduced alphabet. Quoted text containing parentheses would complicate the scan. The expression loop has already made this decision. Can it share the evidence with the grammar?

### What the library can return directly

The [revised entry][sites] gives the author a span for the earlier occurrence. The ordinary token still describes the offending use. The loop clears the extra span at entry and fills it only for an associativity conflict. On the right of a right-associative operator, the current operand remembers the operator that set its precedence threshold. After a left reduction, the direct child still has the operator that introduced that operand. Reading the two offsets there avoids another walk and leaves the existing diagnostic construction intact.

Two [extra calls][ten] exercise the distinction. Here `**` associates right and `+` associates left at the same rank.

| Input | Offending use | Earlier use |
| --- | --- | --- |
| `f(a ** b, c ** d + e)` | `+` at 117 | `**` at 112 in the second argument |
| `f(a + b, c + d ** e)` | `**` at 137 | `+` at 133 in the second argument |

The [candidate reader][candidate] passes one additional span through its expression rule. Its scanner, token type and tree constructors stay unchanged. This removes the application’s backward scan, including its assumptions about how to skip parentheses. Authors who only need the offending site can still call the original entry.

The [candidate extension][flat-edit] changes an import and the name of the combinator. The three alternatives now appear together.

```cod
    choice_of_three(
        () => {{ declaration(table, input, run, issue, row) }},
        () => {{ inherit(table, input, run, issue, row) }},
        () => {{ parsed(table, input, run, issue, row, past) }},
        run, issue);
```

The [helper][three] nests the same two ordered choices inside the library. This saves the author a nested callback and a repeated pair of arguments. It still gives the author a choice of a particular arity. In Haskell, inserting another `<|>` leaves the existing combinator and imports alone.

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

We used GHC 9.10.3 with Megaparsec 9.8.3 and the [checked booter at 18d11f6][cod-booter] with the library in [119ffe1][cod-check]. All four builds matched 34 statements each. Both CoD builds also matched the [six additional rows][ties-expected] including the two conflict sites, a nested unknown operator and recovery into `ok()`. The [trace formatter][formatter] takes spelling slices from the source and renders the closing-parenthesis label as the reference literal. With the same compiler, both versions of the [candidate][candidate-check] passed the 34 statements and all [ten extra rows][ten]. The comparisons establish agreement on these normalized observations. They leave diagnostic wording, stack behavior and throughput outside the measurement.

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

The [revised library][list-policy] records the policy on **each pending list**. Before the first argument, either policy admits an empty list. After a comma, only the permissive policy allows an empty failure followed by a real closing token to finish the list. No child is appended on that path. A consumed failure inside an argument still propagates. Reusing a level for another list resets its policy. A single global flag would have to restore the outer decision after `strict(f(x,),y)` and `f(strict(x),)`.

The [19-line fixture][lists] exercises both nesting orders, reuse at sibling depth, whitespace, bad commas, a missing operand and a later declaration. The original strict grammar publishes three declarations and recovers sixteen errors. The mixed grammar publishes nine and recovers ten. Both reject `f(x,,y)`. In the strict version the next item must be a term. In the permissive version the failing position also admits a closing parenthesis. The error therefore exposes the choice of policy even on a line that fails in both versions.

The [list driver][list-runner] runs this smaller comparison against a built `cod-seed` checkout containing [d1b01a6][source]. It takes a private archive of the sources and uses the checkout’s checked booter, providers, runtime and Clang. The observed run used the [58076d8 build][boot], GHC 9.10.3, Megaparsec 9.8.3 and parser-combinators 1.3.0. The unchanged `IndexedCosts` reader retained all 25 observations after the library patch. The [CoD trace][codtrace] walks the results after the parse region closes and the [Haskell trace][hstrace] follows the same declaration order.

```sh
bash papers/examples/grammar-authoring/lists.sh /path/to/cod-seed
```

## Two edits to a second grammar

The [original manifest experiment][manifest-edits] separates two questions about the original [counted input][counted] and [ordered alternatives][choices]. Can one production use a number it has just read to decide how much input to consume? Can another production join an ordered choice without changing where the parser commits? The [first edit][limits-edit] includes the Haskell definitions and the CoD definitions. The [baseline patch][limits-base] puts the counting helper in the CoD grammar and expands the choices. The candidate promotes the helper to the public library. The same Haskell source serves both comparisons.

### A number determines the next read

```text
frame first [4]:ABCD
note short 3:界
note zero 0:
```

A frame permits up to 65,535 bytes. A note permits three. The separator belongs to the grammar. In Haskell the reusable production receives the number parser itself.

```haskell
counted :: Parser Int -> Parser () -> String -> Parser (Span, ByteString)
counted number separator item = do
    size <- number
    separator
    spanned $ Bytes.pack . map (toEnum . fromIntegral) <$> count size (label item (satisfy (ascii (/= '\n'))))
```

In CoD, [`counted_line_bytes`][counted-line] reads a bounded decimal, calls a supplied separator and reads a span within the indexed line. The two callers specify their own limit and labels. `界` occupies three bytes. A zero count yields an empty span. On a short read the helper leaves the destination span unchanged. The grammar still has a named procedure for each body, and the helper requires a line index covering the start of the payload. The Haskell parser returns bytes as well as a span. A consumer of the CoD span needs the source revision.

In Haskell, `limitedDecimal` includes trailing horizontal space. The CoD author passes the separator as a callback to the byte reader. Below are the Haskell rule and the [corrected CoD rule][corrected] with its adapter.

```haskell
note :: Int -> Parser Declaration
note first = do
    keyword (Bytes.pack "note")
    name <- identifier "note name"
    payload <- counted (limitedDecimal 3 "note length" "note exceeds 3 bytes") (void (byte ':')) "note byte"
    past <- getOffset
    pure (InlineFrame (Span first past) name payload)
```

```cod
proc note_body(source:const SourceBytes in S, lines:const SourceLines in S, ref run:ParseSession in P,
    issue:Diagnostic in P, ref payload:ByteSpan in N) -> void where [const owner S, owner P, const owner N] {
    counted_line_bytes(() => {{
        take_manifest_space(source, run);
        continue_with(() => {{ expect_chunk(run, source, issue, ":"):void }}, run, issue):void
    }},
        run, source, lines, issue, payload, 3:UInt64, "note length", "note exceeds 3 bytes", "note byte"):void
}

export proc parse_note(source:const SourceBytes in S, lines:const SourceLines in S,
    ref run:ParseSession in P, issue:Diagnostic in P, result:InlineFrame in N) -> bool
    where [const owner S, owner P, const owner N] {
    val start <- run.state.offset;
    if (!read_keyword_name(source, run, issue, result.name, "note", "note name")) return false;
    if (!continue_with(() => {{ note_body(source, lines, run, issue, result.payload) }}, run, issue)) return false;
    result.declaration.first <- start;
    result.declaration.past <- run.state.offset;
    return true
}
```

The original [15 rows][manifest-output] matched in all three readers. They distinguish `[12x]`, where the error at 201 still admits a longer length, from `[12 x]`, where only the closing bracket is expected at 218. **An additional input exposed a difference.** In [541d87c][limits-edit], `note a 1 :x` succeeds in Haskell and fails at the space in CoD. The first CoD note separator expected the colon immediately. With `note d 1 x`, Haskell expected a colon at `x`. The first CoD version stopped a byte earlier and still offered a length continuation. The space changes both the error offset and the expected set.

The correction belongs in the separator. Consume horizontal space there and keep the colon inside `continue_with`. After a colon every byte counts. For example, `note leading 2 : x` has a two-byte payload consisting of a space and `x`. The [eight additional cases][separator-check] cover spaces, tabs, the two expected sets, an empty payload and a subsequent alias. Both the local and public counting helpers matched the [reference results][separator-output] with the corrected separator.

### Adding and moving an alternative

The [next edit][copy-edit] accepts `copy dispatch from notice` as another way to produce a frame reference. Both grammars add a production and a branch. The CoD author imports a keyword helper, writes into the existing reference draft and selects the alias result on success. This is a second use of `choice_of_three`. The [baseline][copy-base] expresses the same choice by nesting callbacks. Haskell adds `copyReference first` to a chain of alternatives that return the declaration directly.

Only the inline frame head through `[` is speculative. Thus `frame dispatch = notice` can still select the alias branch. Once the bracket has been accepted, `frame bad [x] = notice` fails at byte 258 expecting a length. A later `copy` followed by junk fails at 320 and leaves the earlier alias intact. The [reordering edit][move-edit] moves the route before the copy branch. All three readers matched the 21 rows in both orders. The [driver][manifest-check] compares spans and diagnostics, including expected items and custom failures. It omits the unexpected text.

## When a label also controls recovery

```text
cost base =
cost fee =
return subtotal+rate()
```

The strict grammar reports the empty initializers. The tooling grammar also needs a tree containing the later return. At the start of an initializer it may insert a zero-width `Missing` node if the parser consumed nothing, the error is at that same offset, the input is at LF or EOF and the expected set contains only the term label. A started expression such as `subtotal+` is ineligible.

The [paired change][label-change] names the label once in each grammar. CoD exports `term_label()` from the module that reads the identifier. The [tooling rule][guard] imports it for `original.expects_only(Label:Expectation, term_label())`. Haskell uses a nonempty sequence of characters, converts it to a string for `label` and compares the failure against `Set.singleton (Label termLabel)`. Both approaches make the shared dependency explicit. Introducing the shared label touches two CoD modules. The Haskell reader defines both uses in one.

The [edit test][label-check] changes `term` to `operand` at one grammar definition in each language. It updates the independent checks for the rendered text separately. The tooling trees keep missing children at 11 and 22, a later return spanning 23–45 and a third missing child at EOF in another input. With the old spelling deliberately left in the recovery guard, the strict errors stay the same but the tooling grammar loses all three children. A label used in an expected-set test is part of the recovery policy.

### An independent change of grouping

The numeric grammar reads its operator vocabulary from a file. Changing [`left`][left-ops] to [`right`][right-ops] leaves the grammar alone. For `1 <+> 2 <+> 3`, the operation combines two values as `10 * left + right`. Left association gives 123 with the root operator at bytes 8–11. Right association gives 33 with the root at 2–5. In a [separate reentry test][reentry], both reduction callbacks start a fresh parse. The outer expression still reports its own exit at byte 11.

## Where the authoring work remains

The [round-two comparison][review], including [tooling recovery][tooling], predates the [typed callback](#binding-the-number-in-the-production). It separates the cost of writing the library, setting up one grammar, editing a production and observing a run. We judge locality by which definitions have to change together. We judge composition by what the author has to pass between them. The two measures give different answers.

| Change | What the evidence supports | What the CoD author still handles |
| --- | --- | --- |
| Add `operator (<+>)` | One new production and one choice in both readers | Change the import for a third alternative and write the result into a shared draft |
| Cite both conflicting uses | The revised loop supplies the earlier site and removes a grammar-specific search | Pass a second span through the expression entry and interpret it on failure |
| Choose the list policy | Once the loop supports the policy, each author selects it at the call opener | Supply the actions for starting, extending and finishing a typed argument list |
| Read a dependent payload | One helper implements both limits and leaves the old span intact on failure | Provide the line index, storage, separator and a named adapter for each body |
| Add an alias and move it | The two branch orders preserve commitment and publication | Set the selected kind and coordinate the drafts until the terminator succeeds |
| Rename the term label | After sharing the definition, a single edit preserves both recovery policies | Keep the diagnostic expectation and recovery guard tied to that definition |

### One-time work and repeated work

The candidate changes four [library files][pcl-library]. The list policy adds a field to `ExpressionStep`. The loop initializes it to false, so callbacks that only set the call flag and name boundary stay strict. Code constructing that record directly must initialize the new field. The conflict entry leaves `OperatorSpan` unchanged.

In the same-file reader, the CoD grammar uses 88 lines for types and construction and 182 for tokens, expressions and statements. The Haskell source uses 14 and 89 respectively, including its own precedence climb. These counts include whitespace. They exclude imports, the file driver and output formatting. The [breakdown][work] identifies ten CoD signatures that state owner constraints. A reader can follow the active vocabulary through one table and can see which trees outlive a parse. Those benefits come with repeated arguments for the session, diagnostic and output, even in small rules.

### What a wrong result tells the author

We made one deliberately wrong edit in each implementation. These errors occur at different operations. The question is what information the author gets at the point of failure.

| Edit | Diagnostic |
| --- | --- |
| Construct `ResultSlot[Row]` where [`parsed`][candidate] passes an expression slot | The checked booter rejects the call at `Reader.cod:221:9` with `operand checking failed (code 2)` |
| Replace `maybe (Name name) id suffix` with `maybe name id suffix` in [`named`][hs] | GHC rejects `Operators.hs:83:21` and identifies expected `Expr` and actual `Token` |

Both tools located a bad use. Only the second diagnostic told the author which two types to inspect. This is evidence about the tested compilers. Another [compiler limitation][work] affects the shape of the CoD rule. Passing `row.rank` directly as the decimal output in the continuation produced a runtime fault on `infixl 6 (<+>)` with the checked booter at 18d11f6. The round-two reader parses into a local integer and writes the field on success. The [later callback](#reuse-for-an-operator-rank) removes this local without exercising the failing call. We count that workaround as effort for authors using this compiler. Its status as a compiler finding is separate from the library comparison.

### Limits of the comparison

The [final verification][verification] retained the existing 25 cost, 36 numeric and 20 manifest observations. The strict and mixed list checks also passed with the revised library. Six expression shapes at depths 8 and 100,000 each spanned 64,496 sampled native stack bytes under a 512 KiB limit. This covers the typed expression loop and its bounded callbacks. On the missing-close input at depth 100,000, the result region retained 12,000,176 bytes even though only the following declaration survived. Returning to an earlier input offset and reclaiming a failed tree are separate operations.

## Passing a parsed value to the next rule

In the [round-two comparison][second-round], CoD required two named adapters to read two kinds of counted payload. Can a grammar author express the dependency inside the production and keep the point of commitment visible?

In `note leading 2 : x`, the parser reads a count of two, consumes the separator, then reads the bytes for a space and `x`. In `frame p [2]:a`, the same count leads to a short read. Understanding the first line requires following the value. Understanding the second also requires knowing whether the parser can still try a different rule.

### What the author binds

The [Megaparsec rule](#a-number-determines-the-next-read) contains `size <- number`, then `separator`, then a parser built with `count size`. The value of `size` is in scope for the last action. A failure in either earlier action prevents it from running. The author can change the number parser or the separator at a call site.

The [CoD helper][counted-line] takes the upper bound and three labels. It chooses the decimal parser internally. The relevant sequence in that helper is

```cod
    ref size = make UInt64 { 0:UInt64 };
    if (!read_bounded_decimal_with_hint(session, source, issue, size, maximum, length, overflow, length)) return false;
    if (!continue_with(() => {{ separator() }}, session, issue)) return false;
    val past <- 0:UInt64;
    const val indexed <- try_line_past(source, lines, session.state.offset, past);
    assert indexed;
    val count <- size;
    return continue_with(() => {{ take_bounded_bytes(session, source, issue, result, count, past, item):void }}, session, issue)
```

This code runs for both callers. Count it once as library work. The [two grammar adapters][corrected] still supply the separator, pass the session and diagnostic, and lend a place for the result. Those costs recur. An operator declaration offers a second use. There the number supplies a rank to retain across the next parse.

### A control for the scope of choice

The [probe][dependent-probe] puts an observable fallback after the candidate parser. Megaparsec can reach it only after an empty failure. An error escaping that choice is therefore committed. The observer reads the cursor after the choice. It also reports the actual bytes of a successful payload.

| Input | Rule under observation | Result |
| --- | --- | --- |
| `frame dispatch = notice` | Rewind only the name parser, then require `[` | Committed failure at 15 |
| Same alias | Rewind the name and opening bracket together | Fallback at 0. The full declaration accepts the alias through byte 23 |
| `frame bad [x] = notice` | Stop rewinding once the bracket is accepted | Committed failure at 11 |
| `frame p [2]:a` | Same scope | Committed failure at 13 |
| Either malformed frame | Extend the rewind over the whole inline frame | Fallback at 0 in both cases |
| `note n 1:xy` | Observe the note, then independently observe the declaration | The note returns `x` at cursor 10. The declaration rejects the extra `y` at 10 |

The last row distinguishes a result available to the next rule from a result ready for publication. Publishing a note as soon as its payload succeeded would make this malformed declaration visible.

In the [pcl observer][current-probes], five of the fifteen rows differ. The short head, bad count, short body, overflow and trailing statement all enter fallback at zero. There is no need to widen a rewind. On the last input the note alone still returns `x` at 10. To report the unwanted `y`, let the complete declaration reject and recover around it. An unconditional fallback inside the declaration would hide that error.

Run the [driver][dependent-check] with a local `cod-seed` repository containing [16e6c8e][review], Bash, Git, GNU patch, GHC and Megaparsec 9.8.3.

```sh
bash papers/examples/dependent-rules/check.sh /path/to/cod-seed
```

The driver takes a private archive, applies the same paired edit as the [manifest comparison][corrected] and exports the resulting Haskell rules to the observer. GHC 9.10.3 matched [15 expected observations][dependent-results]. The [historical CoD observer][lexical-observe] matched those observations with all three versions of the grammar under the old policy.

### A scoped exit can skip the choice

The [CoD example][rejection-example] reads the digit `4` with a maximum of three. Its decimal reader consumes the digit and rejects at byte 1. The right rule accepts a literal `4`. The example asserts that the right rule starts at zero, since the final cursor alone cannot distinguish a retry from a consumed failure.

| Where the failed read returns | Next action | Output |
| --- | --- | --- |
| The [scoped exit][here-exit] returns from the caller of choice | Choice never regains control | 99 |
| The exit returns from a guard inside the arm | Choice observes the rejection and starts the second arm at zero | 1 |
| The decimal reader returns normally after recording failure | The same retry succeeds | 1 |

The arm has to report the rejection to the choice. It has no rewind step to skip. The [earlier example](https://github.com/e-wrks/cod-effects/blob/38c114ad53ca61444ffd76446b57a32a098ea91b/papers/examples/dependent-rules/Rewind.cod) needed two further cases to distinguish a guard outside a rewind from a guard inside it. The [Megaparsec control][dependent-probe] uses `try` on the bounded decimal.

### Binding the number in the production

A [first version][early-callback] passed the same 15 observations but put the callback first. The reader encountered the use of `size` before finding the count limit and labels at the end of the call. In [the revised grammar][lexical-frame], the count policy precedes the binding. The callback receives `size` only after the decimal succeeds. Compare the [earlier note and its adapter](#a-number-determines-the-next-read) with the complete replacement.

```cod
export proc parse_note(source:const SourceBytes in S, lines:const SourceLines in S,
    ref run:ParseSession in P, issue:Diagnostic in P, result:InlineFrame in N) -> bool
    where [const owner S, owner P, const owner N] {
    val start <- run.state.offset;
    if (!read_keyword_name(source, run, issue, result.name, "note", "note name")) return false;
    if (!decimal_then(run, source, issue, 3:UInt64, "note length", "note exceeds 3 bytes", true -> hint) (size) => {
        take_manifest_space(source, run);
        continue_with(() => {{ expect_chunk(run, source, issue, ":"):void }}, run, issue):void;
        line_bytes_after(run, source, lines, issue, result.payload, size, "note byte"):void
    }) return false;
    result.declaration.first <- start;
    result.declaration.past <- run.state.offset;
    return true
}
```

In the [callback version][lexical-frame], a failed head skips the decimal. With backtracking at choice the head can simply report its outcome. The separator still belongs to the author.

```cod
    parse_inline_head(source, run, issue, result);
    if (!decimal_then(run, source, issue, rule.maximum, "payload length", "payload length exceeds 65535 bytes", true -> hint) (size) => {
        separator(source, run, issue);
        line_bytes_after(run, source, lines, issue, result.payload, size, "payload byte"):void
    }) return false;
```

The [public helper][lexical-helper] keeps the temporary integer and calls [`continue_with`][lexical-continue] twice. The first call checks the preceding outcome and reads the number. The second runs the supplied body and preserves consumption and diagnostic hints. The library also factors the indexed byte read into `line_bytes_after`. A failed separator skips even the index lookup. The author still supplies an output place and the index on a successful path.

| Work in `InlineFrame.cod` | [Corrected counting helper][corrected] | [Typed callback][lexical-frame] |
| --- | --- | --- |
| Named body adapters | `note_body` and `frame_body` | None |
| Named procedures including the public rules | 6 | 4 |
| Times the author passes `run` and `issue` as arguments | 24 and 19 | 22 and 17 |
| Payload destination | Passed through each adapter | `result.payload` at each byte read |

The counts cover all procedure bodies in that file, including calls inside callbacks. They exclude parameter declarations and the four cursor reads through `run.state`. The [full accounting][author-cost] puts the module at 59 lines, down from 66. One adapter took five arguments and the other took six. The public library added 43 lines and removed seven across the byte readers, choice and exports, including the new operation for [starting an alternative](#starting-an-alternative). The runner and comparison probes are separate.

The [Megaparsec helper](#a-number-determines-the-next-read) binds `size` with `<-` and accepts a number parser as an argument. A CoD author can now see the number and its use together, but still passes the session and diagnostic to successive operations.

### Reuse for an operator rank

[The operator reader][lexical-rank] uses the same helper with the decimal hint disabled. It saves the rank in a draft after reading the spelling. [Publication][lexical-publish] waits for the statement terminator.

```cod
    if (!decimal_then(run, input, issue, 18446744073709551615:UInt64, "rank", "rank overflow", false -> hint) (rank) => {
        if (spelling(input, run, issue, row)) { (row.rank <- rank):void }
    }) return;
```

This removes the [temporary rank variable][previous-rank] from the grammar. The [Megaparsec rule][rank-hs] binds the rank and spelling in consecutive statements. Both CoD applications receive `UInt64`. The count determines a subsequent read length. The rank is retained across a read whose syntax is independent of its value. This establishes reuse of one numeric operation. Passing an arbitrary parser result to a subsequent rule remains open.

Changing only `(rank)` to `(rank:bool)` failed at `Reader.cod:196:111` with `here receiver type does not match the selected callback signature`. The diagnostic identified the callback but omitted the two types. The [departure test][lexical-departure] also checks that a thrown assertion leaves a pending assignment untouched and runs the enclosing cleanup once.

### What if the result is a span?

In `f(x)` the reader needs the end of `f` before inspecting the opening parenthesis. The [Haskell rule][named-hs] binds a token with `name <- identifier`. The [original CoD rule][named-cod] lends a lexical `ByteSpan` to the scanner and reads its two fields. A separate trial moved the two cursor reads into a helper around the scanner.

| What the callback receives | What the author gains and gives up |
| --- | --- |
| [A readonly loan of a `ByteSpan`][span-edit] | The author writes `name.first` and `name.past`. The [helper][span-helper] makes a record in the parse region for each successful name. Each record takes space until the region closes. |
| [Two `UInt64` values][offset-edit] | The helper passes `first` and the current offset directly. There is no span allocation. Either argument can occupy either position without a type error. |

Both variants matched the operator fixtures before and after the edit, including the additional conflict cases. The first shows that a callback can receive a typed record. The second avoids retaining the record by giving up the named fields at the call boundary. Neither establishes a throughput advantage. The working reader keeps its lexical span.

Why allocate in the first trial? In the [small driver][span-small], we also tried a lexical `ByteSpan` with `val span:ByteSpan`, implicit value reception and `ref span:const ByteSpan` without the regional owner. The checked booter stopped at `next(span)` with operand code 11 in all three cases. This limits what we could test on that compiler. The comparison gives no reason to require a regional allocation in the language.

### Starting an alternative

A continuation needs a preceding success. A fresh alternative must be able to start after a failure. In the [two-limit test][alternative] the smaller policy rejects `4` after consuming it. The larger policy reads four and checks end of input. It starts at zero whether used alone or as the right arm.

| Entry into the larger policy | Earlier reader | Automatic backtracking |
| --- | --- | --- |
| Alone in a fresh run | 1 | 1 |
| Directly as the second arm | 0 | 1 |
| Match an empty chunk first | 1 | 1 |
| Start with `succeed(run)` | 1 | 1 |

The numbers are exit offsets. In the [older control](https://github.com/e-wrks/cod-effects/blob/38c114ad53ca61444ffd76446b57a32a098ea91b/papers/examples/dependent-rules/Alternative.cod), restoring the cursor still left a failure that suppressed the decimal in the second arm. The new choice starts each arm with its own outcome. The last two rows are controls. A grammar author can write the second row. Inside a sequence, a missing required prefix must still suppress the decimal.

### Reproducing the comparison

Use a built `cod-seed` checkout with the private [backtracking stage][backtrack-stage], the [checked booter][cod-booter] and the historical [manifest][review]. The [driver][dependent-check] checks Megaparsec against its own observations. It stages the private library for the two CoD controls, checks declarations and providers and expects `99/1/1` and `1/1/1/1`. From the paper repository run

```sh
repo=/path/to/cod-seed
bash papers/examples/dependent-rules/check.sh "$repo" "$repo/build/checked/bin/cod-booter"
bash papers/examples/ParserGrouping.sh "$repo"
```

The [factored reader](#repeating-the-control) and [offset driver][offset-run] use the current checkout. Both stage the library privately.

```sh
bash papers/examples/dependent-rules/offsets.sh "$repo"
```

For the earlier complete grammars, use the matching examples from the paper repository. In a built `cod-seed` checkout at [aa19611][lexical-revision], run

```sh
archive=$(mktemp -d)
git -C /path/to/cod-effects archive 38c114ad53ca61444ffd76446b57a32a098ea91b papers/examples | tar -xC "$archive"
examples="$archive/papers/examples"
bash workloads/level-3/transfer-manifest/authoring/check.sh "$examples/dependent-rules"
bash workloads/level-3/operator-declarations/check.sh "$examples/grammar-authoring"
```

To replay the alternatives, run the [trial driver][trials] from the built [trial revision][trials-rev]. The trial driver excludes a [capture variant][capture-trial]. Moving span construction just outside the callback passed declaration checking but crashed the hosted program in the [reported compiler test][trial-assessment].

```sh
bash workloads/level-3/transfer-manifest/authoring/trials/check.sh "$examples"
rm -r -- "$archive"
```

The [manifest driver][lexical-tests] tests the local helper, public counting helper and typed callback. Each matched 15 statements, then 21 with the added alternative, then 21 after reordering. All three stages also matched the eight separator cases. The observer reads successful payload bytes after the parse region closes, with the source and result still alive. The [operator driver][rank-tests] matched 34 statements in each version and the ten additional conflict cases in both.

## One rule in three positions

If a parser can read `4` on its own, can the author use that same parser after a failed alternative and after an opening bracket? In [Megaparsec][entry-hs] the author names the larger policy once.

```haskell
    let small = limitedDecimal 3 "count" "small"
        larger = limitedDecimal 4 "count" "large" <* eof
        alternative = try small <|> larger
        prefixed = byte '[' *> larger
```

The [CoD trial][entry-cod] keeps the same division of responsibility. The [number rule][entry-number] starts at the current cursor whenever invoked. Only a successful read offers its value.

```cod
    val size <- 0:UInt64;
    if (read_bounded_decimal_with_hint(run, source, issue, size, limit, name, overflow, hint)) {
        continue_with(() => {{ receive(size) }}, run, issue):void
    }
```

The enclosing combinator decides whether to invoke the rule. Below, `seen` records delivery for the observer, even if the subsequent end-of-input check fails.

```cod
            ordered_choice(
                () => {{ smaller(run, issue, source) }},
                () => {{ (seen <- larger(run, issue, source)):void }},
                run, issue)
```

```cod
            sequence_with_diagnostics(
                () => {{ expect_chunk(run, source, issue, "["):void }},
                () => {{ (seen <- larger(run, issue, source)):void }},
                run, issue)
```

On `4`, choice restores byte 0 after the smaller policy rejects and enters the larger policy. The sequence skips it because the bracket is missing. On `[4`, the sequence offers four once. The author neither reads nor resets the previous outcome. The earlier [continuation](#starting-an-alternative) checked that outcome inside the decimal helper.

| Input | Use of the rule | Observation |
| --- | --- | --- |
| `4` | Alone or after the smaller policy | Accept four at byte 1 |
| `4` | After a required `[` | Empty failure at 0, expecting `[` |
| `@4` | After `@` and a required `[` | Consumed failure at 1, expecting `[` |
| `4x` | Alone | At 1, expect `count` and end of input |
| `4x` | After the smaller policy | Retain the first arm’s custom error `small` at 1. The pcl cursor returns to 0. The Megaparsec cursor stays at 1. |

The last two rows distinguish delivery from successful completion. Both deliver four, then fail. The two readers enable the same digit hint. Even with identical errors, they can leave a different cursor for the caller. The ten inputs contain no spaces. The Megaparsec lexeme consumes trailing horizontal space. In the full CoD grammar the receiver does that work before the delimiter. CoD also [retries the choice inside a live callback][entry-nested]. The outer parse retains its value of two, its cursor at one and its own expectations of `count` and `:`.

### Where the repeated arguments went

The [complete edit][entry-frame] also shares a `counted` procedure between the two productions. The head fills the name span in a draft. The callback receives the size by value. The payload goes into the draft only after the delimiter and byte read succeed. The enclosing declaration still checks the terminator before publication.

To separate the two changes we kept the shared head, delimiter, labels, owner roles and draft, then [put the earlier `decimal_then` back][factored-edit] at the one call that always follows a head. This position has a preceding outcome in every invocation.

| Two-limit grammar | Whole lines | `run` arguments | `issue` arguments | Cursor reads |
| --- | ---: | ---: | ---: | ---: |
| [Separate productions with `decimal_then`][lexical-frame] | 59 | 22 | 17 | 4 |
| [Shared production with `decimal_then`][factored-edit] | 59 | 17 | 13 | 2 |
| [Shared production with `number`][entry-frame], including [its helper][entry-number] | 73 | 20 | 16 | 2 |

As in the [first count](#binding-the-number-in-the-production), argument counts exclude formal declarations and cursor reads. Lines include imports, declarations and blanks. The last row includes 62 lines of grammar and 11 of helper. Shared library code, unchanged token readers and test drivers are outside all three counts. None adds a per-run object. See the [other factoring choices][entry-report].

**Sharing the production saved nine argument occurrences.** Giving the number rule independent entry added six back, including the helper. It earns its place when the author needs that reuse. In the two productions alone the number always follows a head. Sharing also asks the reader to connect two suppliers, nine ordinary arguments and six owner roles. The [Megaparsec helper](#a-number-determines-the-next-read) takes a replaceable number parser, separator and label. The CoD helper fixes the decimal reader and exposes its policies.

### Can the caller pass the context once?

Two [smaller programs][entry-limits] stopped before a full comparison. A [lexical record][entry-view] grouped the source in S with the session and diagnostic in P. The [checked booter][cod-booter] rejected allocation authority through P at the reader. [Passing the writable diagnostic separately][explicit-issue] got past that check. Declaration checking then stopped at the session projection and hosting rejected the lexical record result. A [regional pair][entry-pair] containing just the session and diagnostic stopped at the product storage check.

An [owner argument in a lexical record][entry-storage] carries identity. A reader also needs [authority][entry-authority] to allocate diagnostics. The [later comparison](#passing-a-record-or-installing-it) includes construction, projection and authority checks under a revised contract.

### Repeating the control

Run the [driver][factored-run] with a built checkout containing the [backtracking stage][backtrack-stage]. It supplies the [shared `decimal_then` edit][factored-edit] to the manifest comparison. Check the [pcl observations][current-probes] and the [Megaparsec observations][dependent-results] separately.

```sh
bash papers/examples/dependent-rules/factored.sh /path/to/built/cod-seed
```

In the [earlier comparison][entry-tests], each of the five CoD variants matched the 15 observations, the three edits with 15, 21 and 21 declarations, and eight trivia cases per edit. In a separate run we substituted the shared `decimal_then` control for the three-choice reader’s `InlineFrame.cod` and reproduced its [20 integrated checks][entry-integrated]. The ten policy cases now check the one cursor difference on `4x` explicitly. The [earlier cases][entry-cod] used matching cursors. The nested retry is an additional CoD check. The policy cases exercise `number`. The shared `decimal_then` control tests only the productions where a head precedes it.

## When the library handles rejection

The [guard in the arm](#a-scoped-exit-can-skip-the-choice) already allowed a retry. Can the combinator put that guard in the right place for every caller? In this trial, success returns an ordinary value. A mismatch records its position and expectations in parser state, then invokes a synchronous exit with `behave @reject()`. Here is the complete [note production][reject-rules].

```cod
export proc note(maximum:UInt64, source:const SourceBytes in S, lines:const SourceLines in S,
    ref run:ParseSession in P, issue:Diagnostic in P, result:InlineFrame in N)
    -> void where [const owner S, owner P, const owner N] {
    named(source, run, issue, result.name, "note", "note name");
    val size <- decimal(run, source, issue, maximum, "note length", "note exceeds 3 bytes");
    skip_manifest_space(source, run);
    expect(run, source, issue, ":");
    payload(run, source, lines, issue, result.payload, size, "note byte")
}
```

The author can follow `size` from the decimal to the payload across the delimiter, as in the [Megaparsec production](#a-number-determines-the-next-read). A failed decimal skips both later reads. The frame uses the same steps with a different limit. Choice can restore the entire arm, including the count. A malformed count still prevents the payload read.

### One symbol, several live destinations

The [trial library][reject-lib] declares one [bottom-returning here symbol][here-exit]. Each invocation of the helper installs its own return destination.

```cod
export here symbol @reject() -> ⊥;

proc guard(here parser() -> void) -> bool {
    effect @reject = () => { return false };
    parser();
    return true
}
```

On `4`, choice first tries a limit of three. Rejection returns false from the guard of the left arm. Once the guard has left scope, the previous installation is live again. Choice restores entry and the second arm accepts four. A guard outside the whole choice would bypass that decision.

This is a [far return][here-exit]. The helper remains active while the child runs. The [runner][reject-runner] checks success after leaving the installation and records the draft span. The surrounding declaration publishes only after checking the terminator. In the [policy comparison][reject-policies], `larger` reads four on `4x`, then fails its end check. Its caller's pending assignment retains 99. The earlier [callback observer][entry-cod] recorded four **inside** the callback before the end check failed. The two observers agree on failure, position and expected items.

### What survives a rejection?

The checkpoint belongs to the whole choice. A standalone probe inside a branch can also restore its own cursor. The two restorations have different destinations.

| Check | Observation |
| --- | --- |
| A consumed prefix followed by an attempted read on `@4x` | The inner probe restores byte 1. The enclosing choice can enter fallback at 0. The colon error stays at 2. In a separate run, recovery registers one error and reaches 3. |
| A left arm succeeds empty on `4:` and the following colon fails | The other arm could have consumed `4`. It stays uncalled. The error expects only a colon at 0. |
| The first arm rejects after registering cleanup | Cleanup runs before the fallback. A separate assertion in the body reaches its ordinary handler without retry. |
| The deferred action itself fails during rejection | The caller catches [`UnhandledDeferError`][reject-drain]. The pending assignment stays unchanged, fallback stays uncalled and the outer exit works again. |

The [original checks][reject-tests] also exercise a failed left arm whose hint survives the other arm's empty success. The [additional cases][reject-edit] distinguish a completed choice from the sequence that follows it and a cleanup failure from an ordinary mismatch.

The [earlier completion rule][reject-lib] uses the final cursor relative to entry for forward token reads with explicit rewinds. In that trial a later offset committed the sequence. At the entry offset, success is empty and failure retains the child's classification. This comparison leaves arbitrary cursor edits and commitment without movement untested. The approach also relies on the primitive recording its failure before invoking the exit.

### How much work moved?

The [complete comparison][reject-report] counts nine lines for the note and fifteen for the frame, including signatures. The earlier [shared control][factored-edit] used 59 lines and passed `run` and `issue` 30 times altogether. There are three places to look for that work.

| Scope | Lines | `run` arguments | `issue` arguments |
| --- | ---: | ---: | ---: |
| Rules including types and a named token adapter | 43 | 17 | 12 |
| Runner and conversion to the two existing Boolean entry points | 38 | 6 | 5 |
| Additional reusable support, including the policy end check | 84 | 16 | 8 |

The first two rows together use 81 lines and pass `run` and `issue` 40 times. The new support is shared separately. Both versions still use the existing token readers and downstream publication. A compiler limitation also affects setup. The [local installation][reject-local] left an outstanding requirement on its caller. An [installation one call farther out][reject-outer] satisfied it. The inner guard returned false. Its caller returned 41 and the outer fallback of 99 remained unused.

The [earlier six grammars][reject-script] and [policy checks][reject-policies] can be replayed at [the trial revision][reject-revision] with the archived examples. Run the [boundary checks][reject-run] here against the current built checkout.

```sh
bash papers/examples/dependent-rules/boundaries.sh /path/to/built/cod-seed
```

### What does a nested parse borrow?

The [note and frame bodies][reject-rules] alone pass four context names 43 times across 16 calls. Those counts include the source and line index as well as the session and diagnostic. Their scopes differ. A completed result can retain byte offsets after the run closes. Reading the bytes still requires the original source revision.

The [borrowing experiment][borrow-report] held the rejection mechanism fixed. A [smaller working control][borrow-scalar] installed a readonly bound and a writable result as two reference symbols. Changing the bound from one to two after installation let the outer parse accept two. A nested run then succeeded, rejected or raised an assertion in separate tests. Each time the original pair was available afterwards. The check also rejected a write through the readonly binding.

There is a limit to that result. The working code read and wrote the symbols in the installing procedure. [Moving those operations into a called rule][borrow-across] failed the booter’s check for a borrowed input. The [grouped session and diagnostic][borrow-group] stopped at the declaration. A [lexical record holding only the indexed input][borrow-index] stopped at owner checking and at result delivery in the two commands. Run the [comparison script][borrow-tests] in the built checkout at [the borrowing revision][borrow-rev] to repeat these observations.

[CoD v0.4.0][borrow-decl] can constrain grouped objects to one region. Independently declared references do not establish shared owners. The [first sketch][borrow-proposal] proposed a separate lending clause and seven adapters. The next trial uses the existing owner declarations and five adapters.

## Passing a record or installing it

Does a grammar get easier to change when a rule can borrow the current parser through its dynamic scope? We kept the rejection code, underlying readers and public entry points fixed. The [explicit version][view-explicit] passes a lexical record to each rule. The [dynamic version][view-dynamic] installs it once around the chosen production. Both keep the limit and output explicit.

```cod
view Parser[owner S, owner P] {
    const ref source:const SourceBytes in S,
    const ref lines:const SourceLines in S,
    const ref run:ParseSession in P,
    const ref issue:Diagnostic in P,
}

view symbol @parser:Parser[S,P] where [const owner S, owner P]
```

Under the [working specification after v0.4.0][view-contract], `effect @parser = p` borrows the caller’s slots as a group. The session binding is fixed. Its target is writable. That component [qualifies P][view-grant] for allocation through a writable record, and the caller must supply the authority. The source and line index remain readonly in S. The output in N can survive the run.

Here is the same dependent step in the two note productions, with separators omitted where the language permits. Both versions take the first space after the colon as payload in `note a 1 : x`. The trailing `x` prevents publication.

| Explicit view | View symbol |
| --- | --- |
| `val size <- number(p, maximum, "note length", "note exceeds 3 bytes")` | `val size <- number(maximum, "note length", "note exceeds 3 bytes")` |
| `space(p)` | `space()` |
| `token(p, ":")` | `token(":")` |
| `bytes(p, result.payload, size, "note byte")` | `bytes(result.payload, size, "note byte")` |

### Where the arguments went

| Source counted | [Separate inputs][reject-rules] | [Explicit view][view-explicit] | [View symbol][view-dynamic] |
| --- | ---: | ---: | ---: |
| Whole records passed in the two production bodies | 0 | 14 | 0 |
| Individual context arguments in those bodies | 43 | 3 | 3 |
| Individual context arguments inside adapters | 3 | 15 | 15 |
| Lines from the first adapter through the last production | 31 | 46 | 46 |
| Complete lines including declarations, adapters and runner | 81 | 102 | 105 |

Count each written argument once. In this historical count, the three remaining arguments in the frame pass the session to `rewind` and the session and diagnostic to `described`. Both view versions collect the other projections in adapters for names, spaces, tokens, payloads and numbers. Line counts include blanks and exclude the same 84 lines of rejection support. The [full comparison][view-report] separates setup from each rule. The paired Megaparsec section uses 33 lines for the two productions and four helpers. Its two productions take seven lines each. Both CoD view versions take eight and fourteen.

Moving from a view parameter to a symbol removes fourteen arguments and seven corresponding formal parameters. It adds a declaration and an installation. Moving from separate inputs to either view also changes how much code the adapters share. We cannot attribute that entire difference to dynamic scope.

### What restoration preserves

The [nested reader][view-reentry] parses `2` and starts a separate run on `4x`. Both cursors reach byte one. The inner reader must report count and end of input. After the inner installation ends, the outer reader must still report count and colon. Comparing just offsets would miss a diagnostic delivered to the wrong run. The test also crosses an installation with a synchronous rejection and a real assertion, then forces the outer region to move before the colon check.

The [replay control][view-replay] gives a sharper test of slot identity. It captures a handler, advances its cursor to one and installs a different cursor at zero. To discriminate a saved slot from a copy made at shadowing, change the original *while hidden*. In the inner scope replace the assertion that expects one from `perform` with these three statements.

```cod
it.offset <- 2:UInt64;
assert (perform @read()) == 2:UInt64;
assert (behave @read()) == 0:UInt64
```

Both installed booters passed the assertions and printed two after restoration. Replay read the current contents of the original slot. The intervening call left the inner selection intact.

The [two new readers][view-report] matched the 15 probes, the three edits with 15, 21 and 21 statements, eight trivia cases per edit and the original 20 integrated observations. Run [the slot and movement checks][view-check] and [the grammar driver][view-driver] at [the tested revision][view-revision] with the [pinned reference inputs][view-fixtures]. The booter trial uses a local symbol and up to two distinct owner substitutions. The next comparison measures how much of this work another grammar can share.

## What a second grammar can reuse

Can an author pay for borrowing parser state once and reuse that work in an independently written grammar? Consider two numbers. A payload length controls how many bytes to read after a colon. An operator rank becomes part of a declaration if the spelling and terminator succeed. Both readers can use the same decimal conversion. They need different behavior when the next token is missing.

The [shared module][adapter-tokens] defines two procedures, a hint policy and the rejection symbol. Each grammar imports the same source in its own module root. Here are the two uses of the number reader.

```cod
# Inside the manifest's number adapter
return bounded(@parser.run, @parser.source, @parser.issue, maximum, name, overflow, Retain:DigitHint)
```

```cod
# Inside the operator declaration
val rank <- bounded(run, input, issue, 18446744073709551615:UInt64, "rank", "rank overflow", Omit:DigitHint);
spelling(input, run, issue, row);
row.rank <- rank
```

The [manifest][adapter-manifest] keeps the length label for a missing adjacent colon. Consuming space before the miss leaves just the colon. After the colon a space can be part of the payload. The [operator reader][adapter-operators] preserves its earlier choice to omit a digit hint. Both callers also use the same exact-token procedure.

### Where the context goes

The shared procedures receive the session, input and diagnostic separately. The manifest still has five local adapters to unpack its view. The [method variant][adapter-methods] gives two of them a receiver. The author can now write `@parser.number(...)` and `@parser.token(":")`. Inside those methods `self` supplies the same fields. The count remains 18 field projections across the manifest module, including three inside the productions. Writing the two methods adds four owner mentions and six explicit receiver selections.

When would the author need `knowhow`? In a [separate test][adapter-knowhow] two clients select different implementations of a free operation on the same lexical record type. The same relay then returns 41 and 42 in either import order. The grammar comparison fixes the implementation and passes the hint policy as an argument. It needs no such selection.

Can the shared module take a whole borrowed view? Take [the single-token reader][adapter-input] that consumes `4` and returns cursor 1. [Move the view][adapter-split] `Input[S,P]`, its factory and the procedure `read` into a second module, export all three and select them in the client. At [the first comparison revision][adapter-revision] the first-stage booter rejects the imported signature of `read`. Importing just the type and factory permits construction of an unused view. Typing a local reader parameter as `Input[S,P]` fails at the type application. Projecting the session in the client fails even when the compiler infers the type. In another [control][adapter-provider] an installation inside the provider leaves the supplier's symbol requirement unproved. The [later whole-view comparison](#sharing-the-borrowed-context) repeats this split after the compiler learned to preserve the two owner roles.

### Accounting for both edits

Count nonblank lines excluding comment-only lines. This differs from the preceding section, which includes blank lines and excludes the common rejection support. Here the first reader includes its grammar, token helpers and rejection support. The second includes its whole CoD reader. Unchanged drivers, renderers and test programs are outside the totals.

| Source | Original | Shared procedures | With manifest methods |
| --- | ---: | ---: | ---: |
| Common module, charged once | 0 | 21 | 21 |
| Manifest excluding common module | 200 | 190 | 190 |
| Operator reader before inheritance | 402 | 407 | 407 |
| Both readers including common module | 602 | 618 | 618 |
| Additional lines for `operator (<+>)` | 12 | 16 | 16 |

Under the earlier consumption rule the manifest saves ten local lines. The second reader needs five more. Its earlier sequencing combinators preserved commitment after the declaration keyword. With the shared procedures the author installs a rejection exit and uses deferred cleanup to retain commitment after an empty miss. The [inheritance edit][adapter-inherit] repeats that work even though the new branch reads no rank. In the [Megaparsec grammar][adapter-haskell] the declaration uses `rank <- lexeme L.decimal` and `between`. Adding inheritance grows the file by seven lines. Its ranks are unbounded integers. The counts compare the specific edits, with different rank domains and harnesses.

The free and method versions tie in lines. The [character counts and alternatives][adapter-report] explain the difference within those lines. Including indentation and excluding line endings, the manifest and common module take 10,515 characters with free procedures and 10,617 with methods. These measurements locate repeated work. They cannot measure how quickly a reader understands an explicit receiver.

### Recovery and diagnostic evidence

The free and method versions both matched 15 manifest probes, the three edits with 15, 21 and 21 statements, eight trivia cases per edit and the 20 integrated results. On reentry the outer session and hints survived restoration and forced relocation. The shared operator grammar matched 34 statements before inheritance and 34 after it. Both versions also passed the additional conflict cases.

In that comparison a [nine-statement recovery input][adapter-misses] revealed three pre-existing differences between the [CoD][adapter-output] and [Megaparsec][adapter-hs-output] diagnostics. At byte 6 the missing number is labelled `rank` in CoD and `integer` in Megaparsec. At bytes 15 and 39 both expect the same delimiter. Megaparsec also reports `digit` and `operator` respectively. The original and shared CoD readers agreed, including the later tree and the site of the first conflicting declaration.

The [same input with automatic backtracking][current-recovery] changes the first observation. The line ends after `infixl`, so the expression rule now accepts a name. The delimiter errors at 15 and 39, the later tree and the conflict still agree with the earlier CoD runs.

To separate the effect of a label from the effect of a continuation hint, run the readers on these six lines with LF endings. In a second build change only `Omit:DigitHint` to `Retain:DigitHint` in the shared operator reader.

```text
infixl 3!
infixl 3 !
infixl 3 (*x
infixl 3 (* x
infixr 4 ( * )
x*y
```

| Byte | Original and shared CoD | CoD with Retain | Megaparsec 9.8.3 |
| ---: | --- | --- | --- |
| 8 | `(` | `(`, rank | `(`, digit |
| 19 | `(` | `(` | `(` |
| 32 | `)` | `)` | `)`, operator |
| 46 | `)` | `)` | `)` |

All four runs recovered and registered the operator at byte 59, then parsed `x*y` with it. Keeping a decimal hint changes only the adjacent miss at byte 8. Its name comes from the caller. It cannot supply the independent operator hint at byte 32. Comparing only error positions and the final tree would hide both choices.

Run the [reproduction commands][adapter-run] at [the comparison revision][adapter-revision]. These observations used the first-stage booter. The experiment changes no public `pcl` entry.

### Sharing the borrowed context

The [shared token module][whole-tokens] now receives a single view of the source, session and diagnostic. It owns the projections for both token operations. The source is readonly in S. The two operations can allocate in P. Each client still owns its policy, and the manifest alone supplies its line index. An [independent test][whole-reader] checks both owner roles on imported calls, including a read after the region moves.

With the inheritance edit included and the common module counted once, the [two complete readers][whole-reader] take 614 nonblank lines originally, 634 with shared operations and 626 with the shared view. These counts exclude comment-only lines. Sharing the view saves eight lines over sharing only the operations. The manifest loses two helpers. Adding inheritance still takes 17 lines, compared with 12 in the original.

## What controls the order of alternatives?

The [five-rule edit][decl-copy] recognizes both `frame dispatch = notice` and `copy dispatch from notice`. Each spelling has its own rule. They publish the same kind of reference node. Can an author write the order once and reuse the result after the factory returns? We parsed the same bytes in two independent sessions, each with its own output region.

```cod
action rule = note <|> inline <|> alias <|> copy <|> routing
```

This was the executable expression inside the earlier [configured factory][decl-manifest] after the edit. Each operand is a callable object. The monad library stops at the first true result. A [parser adapter][decl-alt] returns true on empty success, consumed success and committed failure. A successful parser producing false therefore stops too. Only an empty failure advances to the next alternative. Each invocation has its own checkpoint. The adapter restores the choice entry, supplies the accumulated failure to `ordered_choice` and runs the next rule once. The previous rules have already run.

### A change in grouping is observable

On these two lines the first declaration fails and the second succeeds.

```text
frame dispatch ?
copy dispatch from notice
```

In the original trial the inline reader tries to read `[` at byte 15 and rewinds. The reference reader commits to the prefix and expects `=` at 15. Which expectations survive depends on when the earlier miss on `note` combines with the rewound failure. In Megaparsec 9.8.3, merging two empty trivial failures can prefer the one at choice entry over the deeper error.

| Grouping | Expected at byte 15 |
| --- | --- |
| Left, as written in the configured reader and Megaparsec | `=` |
| Right, as in the procedural three-way helper and the explicitly grouped Haskell control | `=` and `[` |

All four recover the same reference at [17,42). The [two-byte control][decl-group] makes the difference visible even in the error offset. On `ab`, try `ab` followed by `!` with rollback, then `m`, then `a` followed by `r`. Both groupings commit at cursor 1. The left grouping expects `r` at 1. The right grouping expects `!` at 2. The [updated pcl comparison](#a-pair-of-actions-can-share-the-wrong-checkpoint) retains `!` at 2 in both groupings.

### Type checking and execution can disagree about order

In the original comparison, swapping the inline and reference readers on `frame first [4]:ABCD` changed the frame at [0,20) into a request for `=` at byte 12. In Megaparsec, exchanging the two operands changes the result immediately. The [current pcl reader](#who-restores-a-rejected-alternative) has a different discriminator. The visits change, but the frame survives.

The [static trial][decl-static] constructs a nested `Type[Choice[L,R]]` by ordinary generic calls. Each result becomes the next left input. The receiving factory declares the complete expected type.

| Edit to the static trial | Observation |
| --- | --- |
| Exchange the two inputs to the type construction | The consumer rejects the reversed type. |
| Also update the consumer's parameter type | Checking succeeds. The frame still parses. |
| Also exchange the executable actions | The reader now expects `=` at byte 12. |

The [mixed trial][decl-mixed] similarly checks two literal positions alongside three configured objects. Both factories spell out the executable order. The mixed signature checks the positions of the two literals. The factory constructs both corresponding receivers explicitly. A reusable binary implementation would have to select the operator overload, establish a common result for the two rules and their composite, and invoke the selected children in the order given by the type. The [compiler controls][decl-limits] distinguish each of these steps. Dispatch on a single bounded literal already works.

### Does a failed parse invoke the mapper?

The [dependent payload][decl-payload] composes `count >>= body` and then `counted <&> is_empty`. An oversized count skips the payload read. A short payload keeps the old span. In both cases a rejection handler or a guard returns zero to the ordinary action mapper. The caller checks the parser outcome before publishing, so a total emptiness test hides the distinction between a zero-length success and a failed read.

The [mapper probe](examples/ParserMapping.sh) isolates three calls. The only successful payload in this set has positive length. We first run the original mapper, then insert `assert size > 0:UInt64` at the beginning of the mapper as an observation. Each trial runs in its own process.

| Input and limit | Original result | With the assertion |
| --- | --- | --- |
| `4:ABCD`, 65535 | One body read, span [2,6) | Same result |
| `4:ABCD`, 3 | No body read, span remains [99,99) | Assertion in the mapper |
| `2:x`, 3 | One attempted body read, span remains [99,99) | Assertion in the mapper |

A parser map must call the user's function on a successful zero and skip it on either failure. Inspecting the returned value cannot make that distinction. In this trial the rejection handler returns a placeholder to the composed action. [Moving rejection outside both actions][decl-outer] reached a compiler limit. The experiment leaves open how the public library should implement success-only mapping.

### Cost of adding and moving one rule

The [edit comparison][decl-cost] counts nonblank lines, including imports and comments. The table measures changes to the production files. The Haskell file contains its observation harness. CoD keeps the drivers separate.

| Edit | Megaparsec | Procedural CoD | Configured CoD |
| --- | ---: | ---: | ---: |
| Add the copy rule | +8 / −1 | +16 / −2 | +18 / −1 |
| Move copy after route | +1 / −1 | +4 / −4 | +1 / −1 |

The configured version adds a callable receiver and its construction. The 63-line alternative adapter, 72 lines for rejection and the reader's publication code remain in the comparison. The [recursive trial][decl-recursive] matches all 19 success or error positions under each of two list policies. It creates actions at each nested level and still handles the comma policy explicitly.

On the 21-row input the [configured reader][decl-storage] requested 9,776 bytes per parse in the session region with 64-bit regional offsets. The procedural reader requested 5,408. Grammar requests totalled 180 and 10 bytes respectively. The configured plan stayed live across both parses. The measurements include a holder for the captured action and word-sized fields for byte policies. Both work around compiler limitations.

The closed static client adds one defined text symbol over the configured client. A comparison of whole object sizes is sensitive to paths. Increasing the staging directory name by 21 characters changed the configured object's size from 1,035,880 to 1,036,104 bytes. Its string section grew by 231 bytes. The text section stayed at 833,779 bytes with 317 defined text symbols. Neither this observation nor the closed trial measures the cost of general generic specialization.

Run the [pinned comparisons][decl-replay] with the paired [312ce79 compiler][decl-compiler]. To repeat the mapper observation, run `bash papers/examples/ParserMapping.sh ../cod-seed` from this repository with the same compiler. The script reads the pinned workload from Git and changes only temporary copies.

## When does a group have its own diagnostic?

The [next comparison][composition] separates two decisions. Which parser runs next? When can its caller inspect a completed failure? One expression controls the order in all three readers below.

```cod
action rule = note <|> frame <|> reference <|> copy <|> route;
```

The [configured reader][comp-reader] builds callable records with the supplied policies. The [type-selected reader][comp-static] uses `leaf(Frame)` to select a tag, then constructs a callable record. Its dispatch identifies the production. Only the expression orders the retries. The [mixed reader][comp-mixed] combines three type-selected rules with a configured frame and route. All three execute runtime actions. Direct choice between two type literals remains outside the tested compiler profile.

In the earlier comparison [exchanging frame and reference][comp-flip] changed a valid frame into a committed error expecting `=` at byte 12. All three recover the next declaration at [21,46). Holding the expression fixed and exchanging only the two type literals also changes the parse. Lowering the supplied limit to three rejects a four-byte frame at byte 14 only in the two readers with a configured frame. The overflow message still names the original limit in that isolated edit in both languages.

### A pair of actions can share the wrong checkpoint

Try the three [rules on `ab`](#a-change-in-grouping-is-observable) again. Rule p reads `ab` and expects `!`. Rule q expects `m`. Rule r reads `a` and expects `r`. The [CoD example](examples/Grouping.cod) calls each rule once and checks that each starts at 0. The [driver](examples/ParserGrouping.sh) checks the cursor, error offset and the complete set of expected tokens. Neither consuming rule needs a wrapper.

| Composition | pcl cursor, diagnostic | Megaparsec 9.8.3 cursor, diagnostic with `try` on p |
| --- | --- | --- |
| `(p <\|> q) <\|> r` | 0, `!` at 2 | 1, `r` at 1 |
| `p <\|> (q <\|> r)` | 0, `!` at 2 | 1, `!` at 2 |

Now vary just r and require `y` after the choice. If r succeeds without consuming, both groupings report `m` and `y` at 0. If r takes `a`, only `y` belongs at 1. The first arm’s `!` is the best explanation when every arm fails. The second arm’s `m` remains useful if an empty success leaves us at entry. An [earlier build](https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7868661291) kept only the farthest failure across a nested choice. It lost `m` in the left grouping.

The [replay](examples/ParserGrouping.sh) compares each implementation with its own expected results. Keeping the farthest error makes this particular diagnostic independent of grouping. This does not prove general associativity. A label around a pair can still change the hints available to a subsequent parser. The [original shared-checkpoint experiment](https://github.com/e-wrks/cod-effects/blob/38c114ad53ca61444ffd76446b57a32a098ea91b/papers/examples/ParserGrouping.sh) also tested a named pair and a Boolean adapter under the earlier policy.

The [receiver experiment](EffectfulLambda.md#can-the-call-signature-choose-a-policy) and [OsOP & COP](OsOP.md) ask how one action can promise both correct invocation and further composition. The same two stored operands give true under Boolean choice and false under explicit parser choice. A [private compiler trial](EffectfulLambda.md#is-choice-closed-under-composition) uses local overloads and a separate checkpoint for each choice. It preserves both grouping diagnostics but needs another factory for two completed choices. The [Megaparsec commitment control](EffectfulLambda.md#the-family-survives-does-commitment) adds a test for sequencing. Even when both expressions still admit choice and finish at the same cursor, only one may enter the fallback.

### Leaving before the mapper runs

The [bind and map experiment][comp-map] places one rejection handler around the invocation of the composed action. Each action carries the requirement for the current handler. Rejection leaves the invocation before the next user operation can run.

```cod
action counted = count >>= body;
action empty = counted <&> is_empty;
```

With limit three, `0:` reaches the body and mapper once each and publishes [2,2). For `4:ABCD` neither runs. For `2:x` the body runs once and the mapper never runs. Both failures preserve [99,99). An [observer at mapper entry][comp-rejection] recorded only the three successful lengths 2, 0 and 4 across five calls with two limits. While processing an outer zero, the body caught an assertion from one nested invocation and observed a short payload in another. The outer zero still mapped successfully. The full five-rule reader still uses typed local results for dependent payloads.

How much information should rejection carry? After an attempted `a` followed by `!` on `ab`, the next branch overwrites the current diagnostic with `?` at 0. Both [protected state][comp-state] and a [nominal snapshot ID][comp-ticket] retained `!` at 1 across that write and a nested session. Neither registered a speculative failure. Ordered choice ultimately reported `?` at 0, matching Megaparsec. Preserving an earlier failure lets the combinator decide whether to report it.

On the outer run with 64-bit regional offsets, protected state requested 364 bytes in 12 reservations. The ID version requested 564 in 20, plus a separate enclosing store. This probe excludes the five mapper calls. An ID also needs a link to its originating run. The readonly snapshot loan stopped at signature checking. Protected state is the simpler working control for this grammar.

### What the application still supplies

| Edit | Megaparsec | Configured | Mixed | Type-selected |
| --- | ---: | ---: | ---: | ---: |
| Add copy | +8 / −1 | +12 / −1 | +13 / −3 | +11 / −1 |
| Move copy after route | +1 / −1 | +1 / −1 | +1 / −1 | +1 / −1 |

The [configured addition][comp-copy] includes six lines for the production, four for the callable record, one construction and the edited choice. The application still builds a context and publishes the winning draft after the terminator. The [full accounting][comp-cost] assigns 52 lines to draft setup, running and publication, and separately counts 72 lines for reusable rejection support and 63 for alternatives. On the 21-row input, each new reader requested 9,776 bytes in the session region with 64-bit offsets. The procedural control requested 5,408.

Run the [two drivers](#reproducing-the-comparison) for the revised examples. The [earlier replay instructions][comp-replay] cover the three readers, application edits and failure observers.

## What belongs on a grammar line?

In `frame message [0]:`, zero is a successful length. The next reader must still consume the colon. The author needs to say which reader gets the length and which readers can use the parser’s effects. How much else must the author repeat?

```cod
Parsing::action frameLength = make InlineFrame(limit) in g
Parsing::action payload = make Body(false) in g
Parsing::action isEmpty = make Empty in g {}
action countedFrame = frameLength >>= payload
action frame = countedFrame <&> isEmpty
```

The [declaration rule](https://github.com/e-wrks/cod-lang/blob/279ff88770d1f024cc24bb53030a2b83d75bb072/spec/Source.md#cap-qualified-local-actions) lets the author choose Parsing independently of arity. The length reader takes no argument. The body reader accepts that length. The final mapper tests the delivered size. Repeating their signatures at construction would repeat facts already available from the three receivers. The last two lines inherit their contracts from the operations. [OsOP & COP](OsOP.md#what-a-binding-commits-to) explains why a shared cap alone cannot supply those operations.

The [earlier private grammar][qualified-reader] makes eight such choices for its leaves and one for the plan that returns the parsed record. Five compositions need only `action`. The implementation still represents Parsing with a nominal marker and infers the session requirements. A [separate local test][qualified-local] uses a real cap. That test can distinguish two caps with identical effect symbols. The grammar result measures what the author writes with the private library. It leaves the exported parser cap open.

In the [earlier replay][qualified-replay], 864 observations across eight versions, six inputs and two regional pointer widths matched Megaparsec 9.8.3. Each comparison covers the reported spans and category on success or the offset and diagnostic items on failure. On the malformed line `frame dispatch ?`, grouping determined whether the diagnostic at byte 15 retains just `=` or both `=` and `[`. Both runs recover and parse the copy on the next line. A comparison of successful payloads alone would miss the difference.

In the [current rooted reader][current-grammar], both groupings keep `=` and `[` at 15. The seven CoD versions each parse 54 declarations at two regional widths, giving 756 observations. Three ways to pass the same arguments add 324. The reference for the reversed order uses `try` on the reference arm. The comparison checks each library’s own expectations on the grouped error and on the `copycat` keyword boundary.

To measure edits, first exchange the operands without changing the readers. Then, where necessary, edit the whole reference arm to keep accepting inline frames.

| Edit to the complete program | pcl | Megaparsec |
| --- | ---: | ---: |
| Add copy | +8 / −1 | +8 / −1 |
| Move copy after route | +1 / −1 | +1 / −1 |
| Move reference before frame | +1 / −1 | +1 / −1 |
| Additional change to retry the reference arm | None | +1 / −1 |
| Lower the maximum and update the diagnostic | +2 / −2 | +1 / −1 |

The counts include rule bodies. The rooted copy grammar takes 229 nonblank lines, plus two for Node and 197 for private support. The 320-line Haskell program includes its own driver and additional controls. These totals cover different responsibilities. The [older pcl version][qualified-replay] required another six added lines and three deletions to retry a whole arm. The checkpoint work now belongs to the library. In Haskell the author can make both changes in one edit by moving the operand and adding `try` on the same line.

### How does the caller find the prepared rule?

The cap tells a caller what the rule may need. When the procedure that assembled the grammar returns, how does the next caller find that particular rule?

Give the grammar a [named root](https://github.com/e-wrks/cod-lang/blob/54c8d502f4a78e098eeee7af21918889dcfd6cd3/docs/IdiomaticCoD.md#give-a-region-named-entry-points). The [factory](https://github.com/e-wrks/cod-seed/blob/3b3d3a78dd1661558f9177a6223914d532fe2d3d/workloads/level-3/parser-authoring/Reader.cod#L103-L120) builds the readers inside `make region g:Grammar` and initializes its required root with `plan = make Plan in g { read = rule }`. Its result is one `own region :Grammar`. The caller needs only the schema to find the plan.

```cod
region Grammar { ref plan:const Plan }
```

```cod
own region grammar:Grammar <- prepare_grammar(65535)
consume(grammar.plan, source, lines, 32)
consume(grammar.plan, source, lines, 64)
```

The factory’s local names have gone out of scope. Each run borrows the same plan and supplies its own session and result storage. The owner can now travel without a second argument telling the recipient where to start. This distinction matters even in RAM. A later process reopening a disk-backed memory region must also be able to find the entry from the schema and the image. Persistence would additionally require validation of the stored selections.

Can the reader still find the right plan when two owners are live? Prepare two grammars with limits 65,535 and 3 before calling either. Use the same diagnostic text, `payload length exceeds limit`, for both. On [a four-byte frame followed by a copy](https://github.com/e-wrks/cod-seed/blob/06f5f0a0397a2c815e1d97ccc5c78f0977776f9a/workloads/level-3/declarative/order.manifest), run the first, the second and the first again with 32-bit scratch and results. The first accepted the frame both times. The second reported the limit at byte 14. All three read the copy at bytes `[21, 46)`. Reusing the most recently built plan for both owners would fail this test.

The numbers 32 and 64 in the two calls to `consume` select the scratch and result widths for the two runs. The [storage comparison][root-cost] varied the grammar’s own width separately. With the default 32-bit grammar, the root grew from a one-byte placeholder to a four-byte reference. The backing still used 328 bytes. An eight-byte root in a 64-bit grammar brought that to 336. All three preparations made 17 reservations for 301 bytes, measured separately from the root. In that earlier comparison the factory and handoff cost four more nonblank lines (231 total) and 1,232 more bytes of unoptimized executable code at the default width. Removing the inline rewind later saved two lines.

The checkpoint also has a cost at run time. On the [21-declaration input][current-edits], the earlier and revised grammars made the same 17 requests for 301 bytes during preparation. With the [revised library][current-grammar], scratch requests during parsing rose from 198 to 343. Bytes requested rose from 4,224 to 7,306 with 32-bit regional offsets and from 5,624 to 9,866 with 64-bit offsets. These counts include retries and retained expectations. An [intermediate implementation][backtrack-stage] took 289 requests, but lost an entry expectation after an empty success in one grouping. The final version keeps those hints. The numbers measure allocation requests in the scratch region. They cannot tell us the fraction of compilation time spent parsing.

## Conclusion

Changing an operator’s associativity or renaming a shared label required a local edit in both grammars. Adding an alternative also changed the CoD adapters. The library can own decisions that require knowledge of the pending expression, such as the two sites of a precedence conflict. That change eliminated a whole search from the grammar.

**A typed callback removed both adapters for the counted payloads.** The rank reader reused it and dropped a temporary variable. CoD authors still coordinate the result storage, session, diagnostics and publication. The examples establish an improvement for a decimal followed by another action. The [span comparison](#what-if-the-result-is-a-span) shows why a second value type deserves its own test. The working callback with a named record also changed the lifetime of its storage. General parity with Megaparsec remains open.

The [scoped rejection trial](#when-the-library-handles-rejection) lets a production bind an ordinary result while the combinator decides whether to retry. [Dynamic borrowing](#passing-a-record-or-installing-it) also preserved the caller’s live slots and restored the correct diagnostic context. It removed most context arguments from the two productions. Both ways of grouping the inputs cost more lines once we included the adapters and runner.

[Sharing two operations across grammars](#what-a-second-grammar-can-reuse) gave the authors one place to maintain decimal and exact-token reads. The local adapters still unpacked the borrowed context. In the earlier version the second grammar also had to preserve commitment explicitly. The combined source grew. That comparison preserved the operator reader’s earlier diagnostics. [Default backtracking](#recovery-and-diagnostic-evidence) changes one malformed declaration into a valid identifier. A later shared view moved those projections into the module and recovered eight of the 20 additional lines across the two edited grammars.

[Runtime actions](#when-does-a-group-have-its-own-diagnostic) gave the grammar one executable order. The mapper preserved successful zero and skipped both failures. The original experiment left checkpoint ownership to an adapter. In the updated examples choice owns restoration. The two groupings now preserve the same farthest failure.

In the [cap-qualified grammar](#what-belongs-on-a-grammar-line), the author wrote `Parsing::action` at each leaf and left the cap implicit in all five compositions. The private reader used a nominal marker for Parsing. Adding and moving a rule matched the reference edit sizes. Default backtracking removes the extra retry edit, at the cost of revisiting shared prefixes. A permissive fallback needs particular care because it can hide a useful error. The public library and final author assessment remain open.

[Round one][resources] records the resource evidence. Authoring is the primary question in [round two][issue]. The LLVM optimization comparison remains deferred until `cfe` can build the matched workloads.

[root-cost]: https://github.com/e-wrks/cod-seed/blob/06f5f0a0397a2c815e1d97ccc5c78f0977776f9a/workloads/level-3/parser-authoring/README.md#boundaries-and-costs
[qualified-reader]: https://github.com/e-wrks/cod-seed/blob/ef2390bc6f519462031a0087fc1fc20276aab055/workloads/level-3/parser-authoring/Reader.cod#L103-L121
[qualified-replay]: https://github.com/e-wrks/cod-seed/blob/ef2390bc6f519462031a0087fc1fc20276aab055/workloads/level-3/parser-authoring/README.md#replay
[qualified-local]: https://github.com/e-wrks/cod-seed/blob/ef2390bc6f519462031a0087fc1fc20276aab055/workloads/level-3/parser-authoring/idioms.py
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
[sites]: https://github.com/e-wrks/cod-seed/blob/5fabe7ef1d94f54a86e1cf1074980cae271fceb2/booter/library/pcl/Expressions.cod#L639-L672
[ten]: https://github.com/e-wrks/cod-seed/blob/5fabe7ef1d94f54a86e1cf1074980cae271fceb2/workloads/level-3/operator-declarations/ties.expected
[candidate]: https://github.com/e-wrks/cod-seed/blob/5fabe7ef1d94f54a86e1cf1074980cae271fceb2/workloads/level-3/operator-declarations/Reader.cod#L212-L234
[flat-edit]: https://github.com/e-wrks/cod-seed/blob/5fabe7ef1d94f54a86e1cf1074980cae271fceb2/workloads/level-3/operator-declarations/inherit.diff
[three]: https://github.com/e-wrks/cod-seed/blob/5fabe7ef1d94f54a86e1cf1074980cae271fceb2/booter/library/pcl/Choice.cod#L260-L265
[candidate-check]: https://github.com/e-wrks/cod-seed/blob/5fabe7ef1d94f54a86e1cf1074980cae271fceb2/workloads/level-3/operator-declarations/README.md
[manifest-edits]: https://github.com/e-wrks/cod-seed/blob/541d87c86fb8ee1e1b7a372253e126daff33c9b6/workloads/level-3/transfer-manifest/authoring/README.md
[limits-edit]: https://github.com/e-wrks/cod-seed/blob/541d87c86fb8ee1e1b7a372253e126daff33c9b6/workloads/level-3/transfer-manifest/authoring/limits.diff
[limits-base]: https://github.com/e-wrks/cod-seed/blob/541d87c86fb8ee1e1b7a372253e126daff33c9b6/workloads/level-3/transfer-manifest/authoring/baseline-limits.diff
[manifest-output]: https://github.com/e-wrks/cod-seed/blob/541d87c86fb8ee1e1b7a372253e126daff33c9b6/workloads/level-3/transfer-manifest/authoring/changes.expected
[copy-edit]: https://github.com/e-wrks/cod-seed/blob/541d87c86fb8ee1e1b7a372253e126daff33c9b6/workloads/level-3/transfer-manifest/authoring/copy.diff
[copy-base]: https://github.com/e-wrks/cod-seed/blob/541d87c86fb8ee1e1b7a372253e126daff33c9b6/workloads/level-3/transfer-manifest/authoring/baseline-copy.diff
[move-edit]: https://github.com/e-wrks/cod-seed/blob/541d87c86fb8ee1e1b7a372253e126daff33c9b6/workloads/level-3/transfer-manifest/authoring/reorder.diff
[manifest-check]: https://github.com/e-wrks/cod-seed/blob/541d87c86fb8ee1e1b7a372253e126daff33c9b6/workloads/level-3/transfer-manifest/authoring/check.sh
[counted-line]: https://github.com/e-wrks/cod-seed/blob/541d87c86fb8ee1e1b7a372253e126daff33c9b6/booter/library/pcl/ByteStream.cod#L287-L303
[label-change]: https://github.com/e-wrks/cod-seed/commit/b2e04bfcef7925c0cb9914d9d7c23fad9c25c649
[guard]: https://github.com/e-wrks/cod-seed/blob/b2e04bfcef7925c0cb9914d9d7c23fad9c25c649/workloads/level-3/fixity-expressions/Tooling.cod#L21-L30
[label-check]: https://github.com/e-wrks/cod-seed/blob/b2e04bfcef7925c0cb9914d9d7c23fad9c25c649/workloads/level-3/fixity-expressions/check-terms.sh
[corrected]: https://github.com/e-wrks/cod-seed/blob/343222b2311a2588e70fab3514b7aeb164b6ba90/workloads/level-3/transfer-manifest/authoring/limits.diff
[separator-check]: https://github.com/e-wrks/cod-seed/blob/343222b2311a2588e70fab3514b7aeb164b6ba90/workloads/level-3/transfer-manifest/authoring/trivia.manifest
[separator-output]: https://github.com/e-wrks/cod-seed/blob/343222b2311a2588e70fab3514b7aeb164b6ba90/workloads/level-3/transfer-manifest/authoring/trivia.expected
[review]: https://github.com/e-wrks/cod-seed/blob/16e6c8ef4ef45ce07109890c087a9f0ba60be8ce/workloads/level-3/operator-declarations/Authoring.md
[work]: https://github.com/e-wrks/cod-seed/blob/16e6c8ef4ef45ce07109890c087a9f0ba60be8ce/workloads/level-3/operator-declarations/Authoring.md#work-outside-the-rule
[verification]: https://github.com/e-wrks/cod-seed/blob/16e6c8ef4ef45ce07109890c087a9f0ba60be8ce/workloads/level-3/operator-declarations/Authoring.md#verification-boundaries
[left-ops]: https://github.com/e-wrks/cod-seed/blob/16e6c8ef4ef45ce07109890c087a9f0ba60be8ce/workloads/level-3/authored-operators/left.operators
[right-ops]: https://github.com/e-wrks/cod-seed/blob/16e6c8ef4ef45ce07109890c087a9f0ba60be8ce/workloads/level-3/authored-operators/right.operators
[reentry]: https://github.com/e-wrks/cod-seed/blob/16e6c8ef4ef45ce07109890c087a9f0ba60be8ce/workloads/level-3/authored-operators/CheckPublicExit.cod
[list-policy]: https://github.com/e-wrks/cod-seed/commit/92c6484088efb4e25dcff167aa5f610d2c8665f1
[pcl-library]: https://github.com/e-wrks/cod-seed/tree/16e6c8ef4ef45ce07109890c087a9f0ba60be8ce/booter/library/pcl
[second-round]: https://github.com/e-wrks/cod-effects/blob/7b116cb2fb88472da222b8a8ba8c426cb5b2f5db/papers/AuthoringComposableParsers.md#where-the-authoring-work-remains
[dependent-probe]: examples/dependent-rules/Probe.hs
[dependent-check]: examples/dependent-rules/check.sh
[dependent-results]: examples/dependent-rules/probe.expected
[rejection-example]: examples/dependent-rules/Rejection.cod
[current-short]: https://github.com/e-wrks/cod-seed/blob/3b3d3a78dd1661558f9177a6223914d532fe2d3d/workloads/level-3/parser-authoring/frames.expected
[current-recovery]: https://github.com/e-wrks/cod-seed/blob/3b3d3a78dd1661558f9177a6223914d532fe2d3d/workloads/level-3/reader-adapters/recovery.expected
[current-edits]: https://github.com/e-wrks/cod-seed/blob/3b3d3a78dd1661558f9177a6223914d532fe2d3d/workloads/level-3/transfer-manifest/authoring/changes.manifest#L19
[current-grammar]: https://github.com/e-wrks/cod-seed/tree/3b3d3a78dd1661558f9177a6223914d532fe2d3d/workloads/level-3/parser-authoring
[current-probes]: https://github.com/e-wrks/cod-seed/blob/3b3d3a78dd1661558f9177a6223914d532fe2d3d/workloads/level-3/transfer-manifest/authoring/probe.expected
[backtrack-stage]: https://github.com/e-wrks/cod-seed/tree/3b3d3a78dd1661558f9177a6223914d532fe2d3d/workloads/level-3/parser-backtracking
[here-exit]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/Calls.md#bottom-returning-here-symbols
[alternative]: examples/dependent-rules/Alternative.cod
[rank-hs]: examples/grammar-authoring/Operators.hs#L46-L56
[previous-rank]: https://github.com/e-wrks/cod-seed/blob/16e6c8ef4ef45ce07109890c087a9f0ba60be8ce/workloads/level-3/operator-declarations/Reader.cod#L188-L205
[lexical-revision]: https://github.com/e-wrks/cod-seed/commit/aa19611c791516552bdeccfcec14bf29991a8a0b
[lexical-helper]: https://github.com/e-wrks/cod-seed/blob/aa19611c791516552bdeccfcec14bf29991a8a0b/booter/library/pcl/ByteStream.cod#L287-L326
[lexical-continue]: https://github.com/e-wrks/cod-seed/blob/aa19611c791516552bdeccfcec14bf29991a8a0b/booter/library/pcl/Choice.cod#L68-L77
[lexical-frame]: https://github.com/e-wrks/cod-seed/blob/aa19611c791516552bdeccfcec14bf29991a8a0b/workloads/level-3/transfer-manifest/InlineFrame.cod
[lexical-observe]: https://github.com/e-wrks/cod-seed/blob/aa19611c791516552bdeccfcec14bf29991a8a0b/workloads/level-3/transfer-manifest/authoring/Observe.cod#L53-L119
[lexical-tests]: https://github.com/e-wrks/cod-seed/blob/aa19611c791516552bdeccfcec14bf29991a8a0b/workloads/level-3/transfer-manifest/authoring/check.sh
[lexical-departure]: https://github.com/e-wrks/cod-seed/blob/aa19611c791516552bdeccfcec14bf29991a8a0b/workloads/level-3/transfer-manifest/CheckDependent.cod
[lexical-rank]: https://github.com/e-wrks/cod-seed/blob/aa19611c791516552bdeccfcec14bf29991a8a0b/workloads/level-3/operator-declarations/Reader.cod#L166-L208
[lexical-publish]: https://github.com/e-wrks/cod-seed/blob/aa19611c791516552bdeccfcec14bf29991a8a0b/workloads/level-3/operator-declarations/Reader.cod#L242-L264
[rank-tests]: https://github.com/e-wrks/cod-seed/blob/aa19611c791516552bdeccfcec14bf29991a8a0b/workloads/level-3/operator-declarations/check.sh
[named-hs]: examples/grammar-authoring/Operators.hs#L77-L84
[named-cod]: https://github.com/e-wrks/cod-seed/blob/aa19611c791516552bdeccfcec14bf29991a8a0b/workloads/level-3/operator-declarations/Reader.cod#L118-L132
[offset-edit]: examples/dependent-rules/offsets.diff
[offset-run]: examples/dependent-rules/offsets.sh
[trials-rev]: https://github.com/e-wrks/cod-seed/commit/4bec9d8ce504fd9a959dc5bec02b4067a673ec25
[early-callback]: https://github.com/e-wrks/cod-seed/blob/4bec9d8ce504fd9a959dc5bec02b4067a673ec25/workloads/level-3/transfer-manifest/authoring/trials/first.diff
[trials]: https://github.com/e-wrks/cod-seed/blob/4bec9d8ce504fd9a959dc5bec02b4067a673ec25/workloads/level-3/transfer-manifest/authoring/trials/check.sh
[span-edit]: https://github.com/e-wrks/cod-seed/blob/4bec9d8ce504fd9a959dc5bec02b4067a673ec25/workloads/level-3/transfer-manifest/authoring/trials/span.diff
[span-helper]: https://github.com/e-wrks/cod-seed/blob/4bec9d8ce504fd9a959dc5bec02b4067a673ec25/workloads/level-3/transfer-manifest/authoring/trials/Spanned.cod
[span-small]: https://github.com/e-wrks/cod-seed/blob/4bec9d8ce504fd9a959dc5bec02b4067a673ec25/workloads/level-3/transfer-manifest/authoring/trials/CheckSpan.cod
[capture-trial]: https://github.com/e-wrks/cod-seed/blob/4bec9d8ce504fd9a959dc5bec02b4067a673ec25/workloads/level-3/transfer-manifest/authoring/trials/capture.diff
[author-cost]: https://github.com/e-wrks/cod-seed/blob/5f04724c4755350b953610c6d899288658806c3a/workloads/level-3/transfer-manifest/authoring/Dependent.md#what-authors-still-pay
[trial-assessment]: https://github.com/e-wrks/cod-seed/blob/5f04724c4755350b953610c6d899288658806c3a/workloads/level-3/transfer-manifest/authoring/Dependent.md#alternatives-retained-for-review
[entry-tests]: https://github.com/e-wrks/cod-seed/blob/5e29b626bb70b645aaeb71e03a935541b3ca8ca3/workloads/level-3/transfer-manifest/authoring/check.sh
[entry-hs]: https://github.com/e-wrks/cod-seed/blob/5e29b626bb70b645aaeb71e03a935541b3ca8ca3/workloads/level-3/transfer-manifest/authoring/entry/Entry.hs
[entry-cod]: https://github.com/e-wrks/cod-seed/blob/5e29b626bb70b645aaeb71e03a935541b3ca8ca3/workloads/level-3/transfer-manifest/authoring/entry/CheckEntry.cod
[entry-number]: https://github.com/e-wrks/cod-seed/blob/5e29b626bb70b645aaeb71e03a935541b3ca8ca3/workloads/level-3/transfer-manifest/authoring/entry/Number.cod
[entry-frame]: https://github.com/e-wrks/cod-seed/blob/5e29b626bb70b645aaeb71e03a935541b3ca8ca3/workloads/level-3/transfer-manifest/authoring/entry/InlineFrame.cod
[entry-nested]: https://github.com/e-wrks/cod-seed/blob/5e29b626bb70b645aaeb71e03a935541b3ca8ca3/workloads/level-3/transfer-manifest/authoring/entry/CheckEntry.cod#L117-L129
[entry-view]: https://github.com/e-wrks/cod-seed/blob/5e29b626bb70b645aaeb71e03a935541b3ca8ca3/workloads/level-3/transfer-manifest/authoring/entry/trials/View.cod
[entry-pair]: https://github.com/e-wrks/cod-seed/blob/5e29b626bb70b645aaeb71e03a935541b3ca8ca3/workloads/level-3/transfer-manifest/authoring/entry/trials/Pair.cod
[entry-report]: https://github.com/e-wrks/cod-seed/blob/0749907617af154a51f3b0ec9f2dd6dc0a014501/workloads/level-3/transfer-manifest/authoring/entry/README.md#the-production-and-the-supporting-work
[entry-limits]: https://github.com/e-wrks/cod-seed/blob/0749907617af154a51f3b0ec9f2dd6dc0a014501/workloads/level-3/transfer-manifest/authoring/entry/README.md#reproduction-and-limits
[entry-storage]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/Storage.md#lexical-records
[entry-authority]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/Storage.md#owner-qualified-construction
[factored-edit]: examples/dependent-rules/factored.diff
[factored-run]: examples/dependent-rules/factored.sh
[explicit-issue]: examples/dependent-rules/explicit-issue.diff
[entry-integrated]: https://github.com/e-wrks/cod-seed/blob/5e29b626bb70b645aaeb71e03a935541b3ca8ca3/workloads/level-3/transfer-manifest/README.md
[reject-rules]: https://github.com/e-wrks/cod-seed/blob/42e65aef05a26a0fd9f1d69b75375d1f04a6dcca/workloads/level-3/transfer-manifest/authoring/reject/Rules.cod
[reject-lib]: https://github.com/e-wrks/cod-seed/blob/42e65aef05a26a0fd9f1d69b75375d1f04a6dcca/workloads/level-3/transfer-manifest/authoring/reject/Reject.cod
[reject-runner]: https://github.com/e-wrks/cod-seed/blob/42e65aef05a26a0fd9f1d69b75375d1f04a6dcca/workloads/level-3/transfer-manifest/authoring/reject/InlineFrame.cod
[reject-policies]: https://github.com/e-wrks/cod-seed/blob/42e65aef05a26a0fd9f1d69b75375d1f04a6dcca/workloads/level-3/transfer-manifest/authoring/reject/Policies.cod
[reject-tests]: https://github.com/e-wrks/cod-seed/blob/42e65aef05a26a0fd9f1d69b75375d1f04a6dcca/workloads/level-3/transfer-manifest/authoring/reject/Boundaries.cod
[reject-report]: https://github.com/e-wrks/cod-seed/blob/42e65aef05a26a0fd9f1d69b75375d1f04a6dcca/workloads/level-3/transfer-manifest/authoring/reject/README.md#whole-edits
[reject-local]: https://github.com/e-wrks/cod-seed/blob/42e65aef05a26a0fd9f1d69b75375d1f04a6dcca/workloads/level-3/transfer-manifest/authoring/reject/trials/Caller.cod
[reject-outer]: https://github.com/e-wrks/cod-seed/blob/42e65aef05a26a0fd9f1d69b75375d1f04a6dcca/workloads/level-3/transfer-manifest/authoring/reject/trials/Outer.cod
[reject-script]: https://github.com/e-wrks/cod-seed/blob/42e65aef05a26a0fd9f1d69b75375d1f04a6dcca/workloads/level-3/transfer-manifest/authoring/check.sh
[reject-revision]: https://github.com/e-wrks/cod-seed/commit/42e65aef05a26a0fd9f1d69b75375d1f04a6dcca
[reject-drain]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/ResultsAndCleanup.md#deferred-failures-and-return-state
[reject-edit]: examples/dependent-rules/boundaries.diff
[reject-run]: examples/dependent-rules/boundaries.sh
[borrow-report]: https://github.com/e-wrks/cod-seed/blob/27f1f13b42f6353709d3f21dec46d861f6863f24/workloads/level-3/transfer-manifest/authoring/reject/context/README.md
[borrow-scalar]: https://github.com/e-wrks/cod-seed/blob/27f1f13b42f6353709d3f21dec46d861f6863f24/workloads/level-3/transfer-manifest/authoring/reject/Scoped.cod
[borrow-across]: https://github.com/e-wrks/cod-seed/blob/27f1f13b42f6353709d3f21dec46d861f6863f24/workloads/level-3/transfer-manifest/authoring/reject/context/across.diff
[borrow-group]: https://github.com/e-wrks/cod-seed/blob/27f1f13b42f6353709d3f21dec46d861f6863f24/workloads/level-3/transfer-manifest/authoring/reject/context/Grouped.cod
[borrow-index]: https://github.com/e-wrks/cod-seed/blob/27f1f13b42f6353709d3f21dec46d861f6863f24/workloads/level-3/transfer-manifest/authoring/reject/context/Indexed.cod
[borrow-tests]: https://github.com/e-wrks/cod-seed/blob/27f1f13b42f6353709d3f21dec46d861f6863f24/workloads/level-3/transfer-manifest/authoring/reject/context/check.sh
[borrow-proposal]: https://github.com/e-wrks/cod-seed/blob/27f1f13b42f6353709d3f21dec46d861f6863f24/workloads/level-3/transfer-manifest/authoring/reject/context/README.md#one-possible-design-for-review
[borrow-decl]: https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/Calls.md#declaring-a-symbol-by-kind-or-by-type
[borrow-rev]: https://github.com/e-wrks/cod-seed/commit/27f1f13b42f6353709d3f21dec46d861f6863f24
[view-contract]: https://github.com/e-wrks/cod-lang/blob/32688b19c3649b34c69b875631a3fc70ea31ac05/spec/Calls.md#borrowing-a-lexical-record
[view-grant]: https://github.com/e-wrks/cod-lang/blob/32688b19c3649b34c69b875631a3fc70ea31ac05/spec/Storage.md#owner-qualified-construction
[view-revision]: https://github.com/e-wrks/cod-seed/commit/14b6c4472f2991671aa5a1e6a414fa87286b9a80
[view-report]: https://github.com/e-wrks/cod-seed/blob/14b6c4472f2991671aa5a1e6a414fa87286b9a80/workloads/level-3/transfer-manifest/authoring/views/README.md
[view-explicit]: https://github.com/e-wrks/cod-seed/blob/14b6c4472f2991671aa5a1e6a414fa87286b9a80/workloads/level-3/transfer-manifest/authoring/views/explicit/InlineFrame.cod
[view-dynamic]: https://github.com/e-wrks/cod-seed/blob/14b6c4472f2991671aa5a1e6a414fa87286b9a80/workloads/level-3/transfer-manifest/authoring/views/dynamic/InlineFrame.cod
[view-reentry]: https://github.com/e-wrks/cod-seed/blob/14b6c4472f2991671aa5a1e6a414fa87286b9a80/workloads/level-3/transfer-manifest/authoring/views/Reentry.cod
[view-replay]: https://github.com/e-wrks/cod-seed/blob/14b6c4472f2991671aa5a1e6a414fa87286b9a80/workloads/level-3/transfer-manifest/authoring/views/Replay.cod
[view-check]: https://github.com/e-wrks/cod-seed/blob/14b6c4472f2991671aa5a1e6a414fa87286b9a80/workloads/level-3/transfer-manifest/authoring/views/check.sh
[view-driver]: https://github.com/e-wrks/cod-seed/blob/14b6c4472f2991671aa5a1e6a414fa87286b9a80/workloads/level-3/transfer-manifest/authoring/check.sh
[view-fixtures]: https://github.com/e-wrks/cod-effects/tree/6719bea3e825dd2bb7a8e1b1a197c7412997f915/papers/examples/dependent-rules
[adapter-tokens]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/Tokens.cod
[adapter-manifest]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/manifest.diff
[adapter-methods]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/methods.diff
[adapter-operators]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/operators.diff
[adapter-inherit]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/inherit.diff
[adapter-provider]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/trials/ProviderTest.cod
[adapter-knowhow]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-2/knowhow/views/README.md
[adapter-input]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/transfer-manifest/authoring/entry/trials/View.cod
[adapter-haskell]: examples/grammar-authoring/Operators.hs
[adapter-report]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/README.md#cost-at-the-actual-edit-sites
[adapter-misses]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/recovery.input
[adapter-output]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/recovery.expected
[adapter-hs-output]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/recovery.hs.expected
[adapter-run]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/README.md#reproduce
[adapter-revision]: https://github.com/e-wrks/cod-seed/commit/ccda2436995f76654d113d278f6216cfcc41d253
[adapter-split]: https://github.com/e-wrks/cod-seed/blob/ccda2436995f76654d113d278f6216cfcc41d253/workloads/level-3/reader-adapters/trials/split.sh
[whole-tokens]: https://github.com/e-wrks/cod-seed/blob/e50611cf2d173a0f148602746ddb4a3a3cd6004e/workloads/level-3/reader-adapters/whole/Tokens.cod
[whole-reader]: https://github.com/e-wrks/cod-seed/blob/e50611cf2d173a0f148602746ddb4a3a3cd6004e/workloads/level-3/reader-adapters/README.md#sharing-the-whole-view
[decl-compiler]: https://github.com/e-wrks/cod-seed/commit/312ce79ab3d3a32d5d921fbfe8ec6fe7d607d98b
[decl-copy]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/copy.diff
[decl-manifest]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/Manifest.cod
[decl-alt]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/Alternatives.cod
[decl-group]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/Grouping.hs
[decl-static]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/static.diff
[decl-mixed]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/mixed.diff
[decl-limits]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/README.md#compiler-boundaries-and-rejected-trials
[decl-payload]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/Payload.cod
[decl-outer]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/trials/outer.diff
[decl-cost]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/README.md#cost-of-the-edits
[decl-recursive]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/Recursive.cod
[decl-storage]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/README.md#observed-storage-and-code
[decl-replay]: https://github.com/e-wrks/cod-seed/blob/f4a54cc44467f8a319ca8a7ad384979fef369979/workloads/level-3/declarative/README.md#reproduce
[composition]: https://github.com/e-wrks/cod-seed/tree/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-3/composition
[comp-map]: https://github.com/e-wrks/cod-seed/blob/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-2/callback-transfers/Mapping.cod
[comp-reader]: https://github.com/e-wrks/cod-seed/blob/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-3/composition/Manifest.cod
[comp-static]: https://github.com/e-wrks/cod-seed/blob/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-3/composition/static.diff
[comp-mixed]: https://github.com/e-wrks/cod-seed/blob/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-3/composition/mixed.diff
[comp-flip]: https://github.com/e-wrks/cod-seed/blob/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-3/composition/flip.diff
[comp-rejection]: https://github.com/e-wrks/cod-seed/blob/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-3/composition/rejection.sh
[comp-state]: https://github.com/e-wrks/cod-seed/blob/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-3/composition/State.cod
[comp-ticket]: https://github.com/e-wrks/cod-seed/blob/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-3/composition/Ticket.cod
[comp-copy]: https://github.com/e-wrks/cod-seed/blob/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-3/composition/copy.diff
[comp-cost]: https://github.com/e-wrks/cod-seed/blob/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-3/composition/README.md#cost-to-the-author
[comp-replay]: https://github.com/e-wrks/cod-seed/blob/0394eb64cc8628640fe8241e5b6e50d485c1c99a/workloads/level-3/composition/README.md#storage-and-replay
