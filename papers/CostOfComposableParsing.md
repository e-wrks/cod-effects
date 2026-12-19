# The Cost of Composable Parsing

**Bounded Control Stack, Regional Storage and Grammar Specialization in CoD**

Working paper · 14 December 2026 · [Research question and evidence](https://github.com/e-wrks/cod-effects/issues/10)

## Abstract

Can a CoD parser library bound the native control stack for recursive expressions while preserving the behavior of composed rules? A tail transfer can retire a forwarding call. A parser still needs to remember each pending delimiter or reduction. We move those obligations into reusable, typed storage and let grammar authors supply synchronous constructors. The stack bound depends on the behavior of those constructors and the surrounding rules. Even sharing a prefix between alternatives can change commitment or the reported error.

Two expression grammars use the resulting loop. On six input shapes, including recovery, the final CoD driver sampled the same 62,592-byte native stack span from 8 to 100,000 operations. At 100,000 its process used less peak resident memory than compiled Megaparsec 9.8.3 on every shape. On a missing delimiter the result region still retained 12 MB even though only one name survived. In a separate timing comparison at 1,000 operations, Megaparsec and a restricted handwritten CoD parser both had lower median times than the loop on all six shapes. We identify where specialization avoids work and where it changes what the caller can observe.

## Where recursion costs space

Compare `x+x+x` and `x^x^x`. In this grammar `+` associates left and `^` associates right. After the second `x`, the first parser can build `+(x,x)`. The second parser still owes the outer power operation. It must first find the end of the right operand. Extending both strings by the same number of operators makes the difference easy to measure.

In the [recursive implementation][climb], the right operand has a binding threshold. An equal-rank left-associative operator ends the recursive call. The enclosing loop reduces the pair and continues. An equal-rank right-associative operator instead enters another recursive call. Each waiting activation saves a left operand, an operator occurrence and enough context to resume scanning. A similar distinction separates a [list of sibling arguments][arguments] from `f(g(x))`. The list loop can append each finished sibling. After `x` in the nested case the parser still has two delimiters to check and two calls to construct.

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

## What a specialization must preserve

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

The [Megaparsec protocol][protocol] distinguishes consumed success, consumed failure, empty success and empty failure. Only the last permits another branch of a Megaparsec [ordered choice][choice]. The timings here cover that earlier policy. The [new pcl choice](https://github.com/e-wrks/cod-effects/issues/10#issuecomment-7868323643) retries either kind of rejection. Repeated reads of a common prefix and checkpoint costs need fresh measurement before reusing these figures. Compare the chosen outcome, returned value or structured error, successor state, hints, delayed diagnostics and published roots. Observe semantic actions and cleanup where the grammar exposes them. For example, rewinding input cannot undo an earlier external write.

## Replaying the three grammars

The [tagged workloads][base] put independent Haskell references next to their CoD clients. We compiled each `Reference.hs` with GHC 9.10.3, `-O2 -Wall -Werror` and Megaparsec 9.8.3. The two expression grammars use parser-combinators 1.3.0. We ran the three unmodified CoD drivers using the [source provider setup][manifest] and the checked booter described above. The drivers `IndexedCosts`, `IndexedFormulas` and `IndexedManifest` returned their documented 25, 36 and 20 output lines respectively. The table pairs selected Haskell observations with the corresponding CoD checks. The 81 lines include checks specific to CoD.

| Input and invocation of the compiled reference | Observation to preserve |
| --- | --- |
| [Expressions][cost] · `recover.cost` | Errors at bytes 16, 36 and 54. The later declaration spans `[55,73)` and its tree is `+(*(a,b),c)`. |
| Same grammar · `--tooling tooling-missing.cost` | Two `Missing` nodes at `[11,11)` and `[22,22)` survive with the return at `[23,45)`. |
| [Runtime operators][formulas] · each of `left`, `right`, `nonassociative` and `tight` with suffix `.operators` followed by `formulas.txt` | `1 <+> 2 <+> 3` gives 123 or 33, or rejects the token at `[8,11)`. Changing precedence changes `1 <+> 2 * 3` from 16 to 36. All four recover to 20 at `[82,85)`. |
| [Counted input][manifest] · `recover.manifest` | Errors at 14, 39, 54 and 55. The route at `[75,95)` survives. |
| Same grammar · `--backtrack valid.manifest` | The reference restores offset 0, reports failure at 47 and replays the first frame. The CoD recovery check also resumes at 23, registers 47 once and leaves the alias at `[23,46)` available. |

These are behavioral checks on selected inputs. Different drivers render different data, so timing these commands against one another would give a misleading comparison.

## A candidate execution model

The [HLVM paper](AlgebraicEffectsIsAllYouNeed.md#where-does-a-recursive-parser-keep-its-work) asks what a prebuilt interpreter can execute. Here the question is what each composition costs and how the library could remove that cost. The following design is a hypothesis.

**Authoring.** Let the author name a recursive expression once, use it under grouping and argument lists, and supply a runtime operator table and typed constructors. The caller chooses the terminator and recovery policy. A useful test is to add calls to a numeric grammar, change associativity at run time, then install a recovery that inserts a missing operand. Record which unrelated rules must change, which owner arguments cross the public boundary and whether the author needs to write any resumption logic. Keep the existing [recursive client][cost-parser] as a comparison. Public interfaces may change.

**Control.** Represent the finite set of pending library operations as data. A delimiter record saves its opener, expected closer and how to use the child. An operator record saves the left node index, occurrence span, rank, associativity and enclosing threshold. A choice record keeps the checkpoint and any failed alternative whose diagnostic can still matter. Carry run-wide capabilities across the dispatcher. Leave a terminal callback with its live supplier. Defunctionalization provides a way to derive these records from a closed set of continuations ([Danvy and Nielsen, 2001](https://doi.org/10.7146/brics.v8i23.21684)).

Here is the proposed reduction order for `f(g(x)^y^z)`. The column shows pending operations from oldest to newest and omits the surrounding declaration.

| Event | Pending operations after the event | Completed value |
| --- | --- | --- |
| Read `f(g(x` | close `f`, close `g` | `x` |
| Close `g` | close `f` | `g(x)` |
| Read `^y^z` | close `f`, power with `g(x)`, power with `y` | `z` |
| Reduce twice at `)` | close `f` | `^(g(x),^(y,z))` |
| Consume `)` | none | the completed call to `f` |

A missing final `)` must still diagnose the missing delimiter and withhold the incomplete call. The recovery policy decides whether to publish a replacement. A failed operator reduction must also preserve any enclosing conflict expectations.

**Storage.** Put offsets, indices, checkpoints and temporary diagnostic state in the run owner `P`. Keep syntax nodes and edges in the result owner `N`. An index in `P` designates a node only in the context of the correct live store in `N`. Check the index against that store and resolve through its current backing after growth. A restored checkpoint can hide speculative roots without reclaiming every allocation. A diagnostic surviving rewind and a node returned by successful lookahead must remain usable. Keep the grammar and source revision independently available for as long as their uses require. The rules come from [CoD v0.4.0 on relocation][storage] and [direct lexical access][lexical]. A suspended record cannot retain a `here` callback beyond its supplying activation.

**A conditional bound.** For a fixed grammar, assume a transition uses at most `B` native stack bytes including all ordinary calls, and returns to the same loop or retires by a checked transfer. Assume the enclosing runner occupies `R` bytes and no transition recursively starts a fresh runner on the unbounded path. At every transition boundary only the runner and bounded dispatch machinery remain. Induction over transitions gives a bound of `R + B` when `B` includes dispatch overhead. Failure, recovery and cleanup must satisfy the same assumptions. If at most `d` records of at most `s` bytes are live, their payload occupies at most `d × s` bytes. Capacity, diagnostics, saved values and the AST require separate accounting. A recursive semantic action can violate the premise. The library must state the conditions on user rules.

[CoD v0.4.0 explicit tail transfer][transfer] requires survival through cleanup and permits a replacement return or residual failure to cancel entry. The [stored rule at 626d54c][terminal] transfers completed outcomes and keeps a live adapter while a fallback decision is pending.

## Where the unfinished work went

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

## What does one tail transfer save?

The [matched experiment][matched] asks how much stack one forwarding step costs inside the recursive expression parser. The checked booter at [58076d8][checked] could not prove the full call to `read_expression` safe after cleanup. We therefore tested a narrower change. In `parse_expression` we put the ordinary open-expression call inside a synchronous supplier and passed it to one of two procedures.

```cod
proc descend(here parser() -> void) -> void { parser() }
```

```cod
proc descend(here parser() -> void) -> void { effect return parser() }
```

Adding a single transfer changes the [internal calling convention][convention] for every CoD entry in the compiled graph. Even a chain of powers that never enters `descend` changed its sampled span at 64 operators from 469,680 to 357,984 bytes when we enabled that convention. We therefore ran a trivial transfer before parsing in **all three columns**, including the original call site without a wrapper.

The [comparison driver][driver] uses 64-bit regional pointers. It samples reservations during result construction and the first parse, then walks every published edge and checks source spans after the run owner closes. Its absolute spans should be compared within this experiment. The earlier baseline included setup and two parses. Values below are sampled spans in bytes at `n = 64`.

| Input | Direct call | Ordinary wrapper | Transferring wrapper |
| --- | ---: | ---: | ---: |
| Nested calls | 1,127,008 | 1,186,400 | 1,172,064 |
| Groups | 968,288 | 1,027,680 | 1,013,344 |
| Sibling arguments | 63,568 | 64,496 | 64,272 |
| Additions | 51,552 | 51,552 | 51,552 |
| Powers | 357,984 | 357,984 | 357,984 |
| Missing outer close and recovery | 1,127,008 | 1,186,400 | 1,172,064 |

At 8, 32 and 64 nested calls or groups, retiring the wrapper saved **224 bytes per level** relative to ordinary forwarding. Introducing the transferring wrapper still cost 704 bytes per level relative to the direct call. Sibling arguments share one enclosing call, so the saving there was 224 bytes in total. Neither binary chain enters this wrapper. [Reservation counts and requested bytes](examples/ParsingForwarding.csv) agreed across the three variants at each input. The outer parser still has to close each call or group and construct its result.

## Moving the pending operations into the library

In the [first loop experiment][loop] an unmatched delimiter or an unfinished right operand pushes a level in the run owner `P`. The loop can reuse that level after returning to its parent. A synchronous grammar action keeps the saved left expression or argument list in the result owner `N`. The loop resumes the parent after checking a delimiter or reducing an operator. The ordinary recursive combinators remain available for other rules.

We ran the same six shapes with a 512 KiB native stack limit. The sampled stack span was **55,392 bytes** in every case at n = 8, 64 and 100,000. For the recovery case we omitted the outermost `)`, checked one diagnostic at the line feed and verified that only the following declaration `cost b = y` survived. The [Megaparsec driver][hs-driver] checked the corresponding outcome, offset and surviving tree. This recovery test leaves the exact set of expected tokens to separate grammar tests.

### What stayed allocated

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

### Cost of three verified parses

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

### Repeating the comparison

Use a built `cod-seed` checkout at the [research tag][loop-tag] with its matching library and the earlier baseline commit available locally. The tagged revision adds the drivers and research sources to the same compiler as 58076d8. A staged library and matching cost client work too, as described in the [driver instructions][matched]. From `workloads/level-3/fixity-expressions`, run the following commands.

```sh
for variant in recursive ordinary transfer
do
    REPEATS=1 ./depth.sh "$variant" 8 32 64
done
STACK_KIB=512 REPEATS=3 ./depth.sh current 8 64 100000
GHC_STACK=256m REPEATS=3 ./depth.sh megaparsec 8 64 100000
```

These commands produce one sample for each input. For the timing table we reused each executable and launched a fresh process per input in the order recorded in the CSV. For the direct-call column, repeat `recursive` with one change to a temporary copy of the script in the same directory. Move the [marker insertion on line 53][mark] immediately below the closing `fi` on line 54. This selects the transfer convention while preserving the original grammar. The stock `recursive` command retains the original convention. The `ordinary` and `transfer` commands already insert the marker.

## Which storage can the parser reuse?

The [second loop][typed] moves the saved operands into the library. The grammar author creates one empty workspace per live phrase and supplies typed constructors. The [numeric grammar][numeric-typed] uses `ExpressionDrafts[Formula]` and `build_terms` for literals, groups and binary operators. It reads the operation from the runtime table at the selected row. The [grammar with calls][calls-typed] adds an `ArgumentDraft` type and `build_arguments` to open a list, append each argument and publish the call. Neither grammar has to handle `SaveLeft` or push a frame.

Consider `f(g(a),h(b))`. The parser can reuse the workspace for the inner calls once it has finished `g(a)`. Reusing the published list itself would allow `h(b)` to overwrite the earlier child. The [test][pending-check] verifies both chains after the run owner closes. It first makes the result owner refuse growth during a nested call. The failure must leave the alternative unentered, with no published root or registered syntax error. Both checks passed. The two expression drivers also retained their 25 and 36 observations.

### Separating two costs

We repeated the six input shapes at 8, 64 and 100,000 with the same checked compiler, driver, regional representation and 512 KiB native stack limit. The sampled span on the second loop was 62,624 bytes throughout, up from 55,392. At 100,000 the following two changes account for the largest storage savings. Each row compares the second loop with a copy that disables just one change.

| Input and region | With the change disabled, bytes | Second loop, bytes | Fewer reservation requests |
| --- | ---: | ---: | ---: |
| Groups, run owner `P` | 28,800,552 | 9,600,528 | 800,001 |
| Additions, result owner `N` | 12,800,160 | 9,600,192 | 99,999 |

**When the stop is private.** An expression can stop because the next byte closes its group. The [group check][private-close] can skip building expected operators when the exit is private, the cursor still points at `)`, no operator is available, no conflict is pending and the parser consumes the delimiter immediately. An argument builder can run before a comma or closing parenthesis is consumed. A public caller can also inspect expectations. Those paths still construct them. The change saved 19,200,024 bytes for nested groups and left the run extent unchanged for nested calls.

**When the first slot is free.** A left fold can reuse the [first pending slot][slot] after every reduction. At 100,000 additions, saving 99,999 allocations of 32 bytes each accounts for the full difference of 3,199,968 bytes. A right fold still needs the saved values simultaneously. Its result extent stayed at 12,800,160 bytes in both versions. Recovery from a missing outer close still retained 12,000,176 bytes in the result owner despite publishing only the later declaration. Reuse within a phrase does not reclaim abandoned allocations across declarations.

All four variants passed the driver's tree and recovery checks. The [72 measurements](examples/ParsingStorage.csv) record the sampled spans, reservation counts, requested bytes and used extents. Repeat `STACK_KIB=512 REPEATS=1 ./depth.sh current 8 64 100000` with each matching library and client. Use [8b71bee][loop-tag] for `protocol` and [164f1df][typed-revision] for `typed`. For `eager`, replace `private_exit` with `false` in the group check at line 726 of that revision. For `fresh`, start again from `typed` and replace the null arm at line 805 with `null -> {}` so the next push creates a new first slot. The group and addition controls isolate storage effects. The timing series at 100,000 applies only to the first loop.

## How close is the loop to a handwritten parser?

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

## How much work can specialization remove?

[Willis, Wu and Pickering (2020)](https://doi.org/10.1145/3409002) use static parser structure and staging to specialize selective parsers. [Yallop, Xie and Krishnaswami (2023)](https://arxiv.org/abs/2304.05276) study fused lexing for deterministic parsing. Our question is which transformations survive the combination of runtime vocabulary, observable commitment, typed actions, recovery and separately loaded grammar data.

### When does a first-byte index pay?

The [operator experiment][dispatch] gives one compiled reader a different vocabulary each time it starts. The grammar has already delimited the token. The reader must return the original row for an exact spelling or the row count for a miss. The [index][routes] places rows with the same first byte in a linked list in declaration order. It still tests length and bytes. A prepared view requires frozen spellings and rows. Changing the vocabulary requires a new index.

The [driver][probes] repeats four lookups 50,000 times per batch. The tokens are `<+>`, `<+>>`, the unknown `<+>>>` and `*`. The three-row vocabulary gives rows 0, 1, 3 and 2. We then reversed the three declarations and added 29 spellings before them. Those spellings begin with either `!` or `<` followed by one to 29 plus signs. We also moved the 29 extra rows to the end, keeping each set of spellings and its first-byte frequencies unchanged. We checked the four results individually for both lookup methods. With the extra rows first they were 31, 30, 32 and 29. With those rows last they were 2, 1, 32 and 0.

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

### A byte count can replace a loop

In the [manifest grammar][counted-case], the header specifies a byte count and the line index gives the first inadmissible offset. The payload is opaque. To return a source span the parser only needs to compare the count with the remaining extent. When the count fits, it advances once. A short read stops at the limit, reports `payload byte` and preserves the previous span. The failure is empty if no byte was available and consumed if the parser advanced. Zero succeeds with an empty span.

We replaced that operation with [repeated one-byte calls][byte-repeat] using the same limit and a private span until success. Both implementations passed the primitive checks and the 20 manifest observations, including recovery after a short line. The [timed test][byte-test] requests 65,535 bytes and varies the admissible extent between 65,535 and 65,534. It checks offsets, consumption, the expected label and the old span on failure. The short case uses a shorter limit on the same buffer.

Each process ran a direct, repeated, repeated and direct batch, with 16 pairs of success and failure per batch. We averaged each method's two times within the process. Values are median milliseconds per batch with the range across five processes. The [measurements](examples/ParsingCounts.csv) include run creation and disposal. They exclude file loading, line indexing and declaration recovery.

| Series | Direct span | Repeated byte parser |
| --- | ---: | ---: |
| Initial | 0.355 (0.237–0.365) | 181.060 (179.576–190.515) |
| Repeat | 0.354 (0.233–0.391) | 189.816 (185.857–193.290) |

The direct path avoids a parser invocation per byte. Decoding, validating or transforming the payload would add work that this experiment omits. For reproduction use [the source-driver archive][counted-case] and `./check-count.sh` with its path at revision `524af94`.

### What can a prebuilt reader change?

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

Each failure committed, with no root. Each parse had fresh run and output owners, and the [client][reader-check] checked the tree after closing the run. The seven invalid graphs in [the script][reader-script] failed before its action marker in both modes. They include a bare name where an expression is required, an unguarded cycle and a call whose conversion expects a different name. This fixture reports a failed precondition for both invalid and unreadable files.

The `E` entry follows the validated named branch at each use. Changing only the entry byte to `S` reuses the selected name row and call decision saved during validation. Both modes allocate the same plan and passed all 25 expression observations. The [direct client][direct-atom] has those decisions in its compiled code. Quoting, grouping and the available constructors remain fixed in the reader. This tests one part of the [packaged parser design][image]. It leaves installation of a general grammar image and extension with new operations open.

The [measurements](examples/ParsingReader.csv) cover six shapes at 8, 64, 1,000 and 100,000 under a 512 KiB native stack. The run and result extents, reservation counts and requested bytes matched for each input. The graph lives separately in the grammar owner.

| Variant | Sampled native span, bytes | Median grammar preparation, µs (range) |
| --- | ---: | ---: |
| Direct | 62,592 | 16.97 (11.87–26.28) |
| Follow edges (`E`) | 64,672 | 42.18 (27.31–72.65) |
| Reuse decision (`S`) | 64,672 | 36.98 (27.32–67.48) |

Preparation covers 24 processes per variant. It includes graph file access, validation and plan construction in both reader modes. Both compute the cached decision. The difference between their preparation medians supplies no evidence of a cheaper validation algorithm. Each cell for a particular input and variant has just one timed batch of three parses. This experiment cannot establish a throughput ranking.

At [2ed3902][reader], run `reader/check.sh` from `workloads/level-3/fixity-expressions`. Run `STACK_KIB=512 REPEATS=3 ./depth.sh reader 8 64 1000 100000` and repeat with `current` for the direct client.

## What the grammar author still controls

The [evaluated library][evaluation] keeps the expression loop and ordinary recursive combinators available side by side. The [three clients][authoring] retained the 25, 36 and 20 observations described [above](#replaying-the-three-grammars). The depth and comparative timing experiments use the expression grammar with named calls. The numeric and manifest tests check different features.

| Author's change | What the library handles | What the grammar still supplies |
| --- | --- | --- |
| Read a new operator table at run time | Precedence, associativity, conflicts and pending operands | A scanner for the full spelling and a meaning for the selected row |
| Accept named calls as well as plain names | Delimiters, argument order and resuming the enclosing expression | An opener decision, list construction and a way to publish the completed call |
| Recover at a line boundary | Checkpoint, rollback and registration of the original issue | The boundary and recovery policy, including whether to insert a missing node |

Megaparsec lets the author recur into a parser and return a value directly. The CoD clients pass a session, operator span, diagnostic state and result slot explicitly. Each live expression invocation starts with its own empty `ExpressionDrafts`. The numeric client uses `expression_line` for a complete line. The client with calls uses `expression_phrase` to expose the expected tokens to tooling or finish the line internally. Both leave control of storage and publication visible. A counted payload still uses ordinary sequential composition because its length comes from an earlier result.

An [open-expression test][reentry] makes that distinction observable. On `1 <+> 2 * 3` followed by LF, each binary constructor first parses the same input with fresh state. The outer constructor sees an empty expectation set on the first reduction and saves a single `*` on the second. At byte 11, the caller sees `<+>` followed by `*` and can still read the saved singleton after the grammar region closes. Finishing the line gives 16. A reusable global scratch slot could corrupt the outer observation. This test exercises one level of reentry. Arbitrarily deep recursion inside a hook falls outside the [stack argument](#a-candidate-execution-model).

## What bounded stack costs in memory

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

### Reproducing the resource comparison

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

## Conclusion

For expressions whose nesting depends on the input, we recommend the typed loop with synchronous constructors. Retiring a forwarding call saves one activation. Storing the remaining delimiters and operands explicitly removes recursive descent from the library path measured here. This preserves the tested outcomes, including rollback, diagnostics and recovery, provided that hooks respect the lifetime and stack conditions. Ordinary composition remains useful for short rules and data-dependent spans.

The strongest measured advantage over Megaparsec was lower peak resident memory on the deep inputs. The rotated timing comparison at 1,000 operations favors Megaparsec. An opaque byte count removes repeated parser calls, whereas operator indexing depends on row order and frequency. Keep linear lookup for the small tables tested. The closed reader shows that typed connections can change after compilation within its vocabulary. A general grammar image, recursive user actions and recursive evaluation of the finished tree remain outside the result.

The next useful measurements would isolate expectation construction and callback costs, and test reclamation of failed drafts without invalidating saved diagnostics or surviving loans. The [measured caller][formal-token] passes the operator token through a formal. In a separate compiler trial, capturing a locally created token directly in the repeat callback crashed on the next line after regional movement. That path remains unresolved. The [research question][issue] concerns the library and these workloads. The extra entry points are experimental and do not change the [released parser contract][parser-contract].

[issue]: https://github.com/e-wrks/cod-effects/issues/10
[tag]: https://github.com/e-wrks/cod-seed/tree/pcl/megaparsec-9.8.3-baseline
[base]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/README.md#writing-a-grammar-with-pcl
[build]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/README.md
[compiler]: https://github.com/e-wrks/cod-seed/commit/53bc42559a6080b0a913eafbac897a4085a90994
[arguments]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/booter/library/pcl/Expressions.cod#L310-L346
[climb]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/booter/library/pcl/Expressions.cod#L348-L422
[cost-driver]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/level-3/fixity-expressions/IndexedCosts.cod
[cost-parser]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/level-3/fixity-expressions/CostParser.cod
[cost]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/level-3/fixity-expressions/README.md
[manifest]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/level-3/transfer-manifest/README.md
[formulas]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/workloads/level-3/authored-operators/README.md
[protocol]: https://github.com/mrkkrp/megaparsec/blob/7a40f5d1b13ab4ff4736676566f6adf458aae8a4/Text/Megaparsec/Internal.hs#L129-L141
[choice]: https://github.com/e-wrks/cod-seed/blob/e4e5134c5b13e5a0a2d4079be877919e70b5e7c3/booter/library/pcl/Choice.cod#L213-L260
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
[driver]: https://github.com/e-wrks/cod-seed/blob/407e856cc58184eab45f692a1d7081fd4f978db9/workloads/level-3/fixity-expressions/Depth.cod
[hs-driver]: https://github.com/e-wrks/cod-seed/blob/407e856cc58184eab45f692a1d7081fd4f978db9/workloads/level-3/fixity-expressions/Depth.hs
[observer]: https://github.com/e-wrks/cod-seed/blob/407e856cc58184eab45f692a1d7081fd4f978db9/workloads/level-3/fixity-expressions/observe_depth.c
[mark]: https://github.com/e-wrks/cod-seed/blob/407e856cc58184eab45f692a1d7081fd4f978db9/workloads/level-3/fixity-expressions/depth.sh#L45-L54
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
