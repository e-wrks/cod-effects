# The Cost of Composable Parsing

**Bounded Control Stack, Regional Storage and Grammar Specialization in CoD**

Working paper · 14 December 2026 · [Research question and evidence](https://github.com/e-wrks/cod-effects/issues/10)

## Abstract

Can grammar authors compose recursive rules in CoD while the library bounds the native control stack and approaches the cost of handwritten parsing? We study three decisions together. Which calls can retire immediately? Where does unfinished work live? Which parts of a grammar can the implementation specialize without changing observable behavior?

We establish a baseline for `pcl`, CoD’s parser combinator library. Two expressions of identical length, each with 64 binary operators, gave sampled stack address spans of 63,472 and 475,744 bytes. The path with the larger span requested fewer bytes from regions. A separate experiment with Megaparsec 9.8.3 shows how factoring a common prefix can change both commitment and the reported error. We give a conditional stack bound for a parser that stores unfinished work explicitly. In a small CoD grammar depths 8 and 100,000 gave the same sampled native stack span while the number of pending operations grew with depth. Whether the public combinators can achieve this behavior at competitive cost remains open.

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

The [Megaparsec protocol][protocol] distinguishes consumed success, consumed failure, empty success and empty failure. Only the last permits another branch of an [ordered choice][choice]. Compare the chosen outcome, returned value or structured error, successor state, hints, delayed diagnostics and published roots. Observe semantic actions and cleanup where the grammar exposes them. For example, rewinding input cannot undo an earlier external write.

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

**Storage.** Put offsets, indices, checkpoints and temporary diagnostic state in the run owner `P`. Keep syntax nodes and edges in the result owner `N`. An index in `P` designates a node only in the context of the correct live store in `N`. Check the index against that store and resolve through its current backing after growth. A restored checkpoint can hide speculative roots without reclaiming every allocation. A diagnostic surviving rewind and a node returned by successful lookahead must remain usable. Keep the grammar and source revision independently available for as long as their uses require. The rules come from [CoD v0.3.0 on relocation][storage] and [direct lexical access][lexical]. A suspended record cannot retain a `here` callback beyond its supplying activation.

**A conditional bound.** For a fixed grammar, assume a transition uses at most `B` native stack bytes including all ordinary calls, and returns to the same loop or retires by a checked transfer. Assume the enclosing runner occupies `R` bytes and no transition recursively starts a fresh runner on the unbounded path. At every transition boundary only the runner and bounded dispatch machinery remain. Induction over transitions gives a bound of `R + B` when `B` includes dispatch overhead. Failure, recovery and cleanup must satisfy the same assumptions. If at most `d` records of at most `s` bytes are live, their payload occupies at most `d × s` bytes. Capacity, diagnostics, saved values and the AST require separate accounting. A recursive semantic action can violate the premise. The library must state the conditions on user rules.

The [working specification for explicit tail transfer][transfer], adopted after v0.3.0, requires survival through cleanup and permits a replacement return or residual failure to cancel entry. The [stored rule at 626d54c][terminal] transfers completed outcomes and keeps a live adapter while a fallback decision is pending. This illustrates one boundary. It leaves the recursive expression algorithm to be evaluated separately.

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

To reproduce the results, use the [forwarding][depth] and [grammar][grammar-control] commands at `cod-seed` revision `814b382` with a 512 KiB runtime stack. Both installed compiler stages gave the same results on Linux x86-64. The [observer][stack-observer] sampled markers in the procedures and callbacks. The recursive baseline samples regional reservations in a different grammar. We can compare depths within each experiment. Measuring the improvement over the recursive library will require the same grammar and sampling sites in both implementations.

## How much work can specialization remove?

[Willis, Wu and Pickering (2020)](https://doi.org/10.1145/3409002) use static parser structure and staging to specialize selective parsers. [Yallop, Xie and Krishnaswami (2023)](https://arxiv.org/abs/2304.05276) study fused lexing for deterministic parsing. Our question is which transformations survive the combination of runtime vocabulary, observable commitment, typed actions, recovery and separately loaded grammar data.

For example, specialize recognition of a contiguous operator spelling while leaving its meaning and binding threshold in the selected runtime table. Test the same compiled code with flipped ranks and a longer spelling that shares a prefix. If the implementation specializes a particular table, account for preparing and invalidating that specialization. For counted input the byte count is available only after parsing the head. Compare a direct bounded scan with a general repetition while preserving the failure position on a short payload.

Use one typed grammar to compare a direct implementation, a prebuilt reader executing a grammar graph and a variant that specializes selected operations. Reject a graph connecting a name result to an expression input without a conversion before any action runs. Exercise one grammar twice with independent output owners. Release the first result and read the second. This tests the [packaged grammar design][image] independently of work on the production compiler.

## Evidence needed for a production choice

| Experiment | What it can decide | Status |
| --- | --- | --- |
| Tagged recursive library | Which input shapes grow sampled stack, and what does a grammar author write today? | Measured above |
| Terminal transfers alone | How much does retiring forwarding calls save on the same grammars? | [Transfer controls][depth] and [stored outcomes][terminal] available. Matched comparison pending |
| Explicit pending operations | Does depth move into measured run storage on success and failure? | [Small grammar and recovery measured](#where-the-unfinished-work-went). Public library comparison pending |
| Specialization | Which checks and dispatches disappear, and what code size and preparation costs result? | Proposed |
| Integrated candidate | Can users write the three grammars with the chosen public library and retain the observed behavior and cost improvements? | Open |

For each material change, retain a reproducible revision, inputs, build flags, raw observations and remaining counterexamples. Record a losing variant alongside the case that ruled it out. A research tag in `cod-seed` is useful when the comparison changes. The [tracking issue][issue] connects those revisions to this paper.

1. **Match the work.** Compare the tagged version, candidate, optimized Megaparsec and a handwritten CoD control on identical inputs. Check normalized trees, child order, byte spans, outcome, state and errors before timing. Force equivalent results in Haskell. Report recognition-only runs separately from complete tree construction and recovery.
2. **Vary shape and failure.** Grow sibling lists, nested groups and calls, and both operator chains independently. Target 100,000 levels where budgets permit. Omit the final close, then supply a valid declaration. Check every retained edge iteratively after releasing run storage. Test common prefixes, malformed UTF-8 and repeated errors. Exhausting workspace must report incomplete processing without trying another grammar branch.
3. **Measure the whole cost.** Separate grammar construction, validation, specialization and input indexing from repeated parsing. Record throughput, latency distributions, peak live memory, cumulative allocation, reserved capacity, maximum pending depth and AST bytes. Measure native and runtime-managed stacks separately. Report machine, versions, flags, stack budgets, sample counts and dispersion. Exclude printing and process startup from steady-state timing. Measure fresh launches separately.
4. **Decide before production parser development.** Review the authoring interface, implemented execution strategy, failure behavior and reproducible comparisons on the actual library clients before starting the `e-wrks/cod` parser. The objective is to outperform Megaparsec on comparable work while retaining the agreed behavior. Report where each candidate wins, loses or cannot express a rule. A faster restricted parser earns a claim only for its supported cases.

## Conclusion

On the measured CoD implementation, associativity changes the amount of suspended work enough to reverse the ordering suggested by regional allocation volume. The prefix experiment shows another constraint on reducing that work. A transformation that restores branch selection can still change the error seen by a recovery handler. We therefore need independent evidence for stack usage, storage and observable parsing behavior.

In the small grammar, explicit frames let pending work grow to 100,000 operations with the same sampled native span as at depth 8. Reserving by input length left much of the frame array unused. The next test is whether the public combinators can maintain the transition bound across user-defined rules, cleanup and recovery while reducing that storage cost. Comparative performance against Megaparsec and handwritten parsing remains unmeasured.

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
[storage]: https://github.com/e-wrks/cod-lang/blob/v0.3.0/spec/Storage.md#relocation-and-publication
[lexical]: https://github.com/e-wrks/cod-lang/blob/v0.3.0/spec/Calls.md#direct-lexical-access
[transfer]: https://github.com/e-wrks/cod-lang/blob/c4f6aaf536adbeb35b9870224290439e82a8a620/spec/ResultsAndCleanup.md#explicit-tail-transfer
[terminal]: https://github.com/e-wrks/cod-seed/blob/626d54cbb767b4568bd4535f768c58a567695afb/workloads/level-3/stored-expression-rule/README.md#terminal-delivery
[image]: https://github.com/e-wrks/cod-lang/blob/c4f6aaf536adbeb35b9870224290439e82a8a620/design/ParserCombinatorLibSupport.md#packaged-production-parser
[implementation]: https://github.com/e-wrks/cod-seed/blob/814b382ae4ba2115a009041f49e82bae47a53c58/booter/docs/ModuleGraph.md#explicit-tail-transfer
[depth]: https://github.com/e-wrks/cod-seed/blob/814b382ae4ba2115a009041f49e82bae47a53c58/workloads/level-2/tail-transfer/README.md#native-stack
[grammar-control]: https://github.com/e-wrks/cod-seed/blob/814b382ae4ba2115a009041f49e82bae47a53c58/workloads/level-3/stored-expression-rule/README.md#pending-calls-and-operators
[stack-observer]: https://github.com/e-wrks/cod-seed/blob/814b382ae4ba2115a009041f49e82bae47a53c58/workloads/level-2/tail-transfer/observe.c
