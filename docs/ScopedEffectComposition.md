# Facing Complexity with Scoped Effect Composition

A factory wants to try a candidate detector on the same exposure as its production detector. Part 42 gives a reading of 80. Production rejects readings of 90 or more. The candidate rejects at 70 or more. **How can the two runs share one reading while only production can send a reject command?**

The [exercise](../papers/examples/scoped-inspection/__main__.cod) uses counters in place of equipment. Before running it, predict the number of acquisitions, production commands and shadow records, in that order. From the repository root, use either [CoD booter at `09ba56f`](https://github.com/e-wrks/cod-seed/tree/09ba56fb4ee7d29d4ca07059ada3fdf681267ade) with its bundled `monad` library.

```sh
entry=papers/examples/scoped-inspection/__main__.cod
cod-booter --check-declarations "$entry"
cod-booter --run "$entry"
```

## Decide which part of the program should change

| When the requirement changes… | Make the change here | Check the result |
| --- | --- | --- |
| Use a new detector on the same frame | [Build a different action](#prepare-the-test-before-acquiring-a-frame) | Count physical acquisitions independently of detector calls. |
| Route one run to a different destination | [Install a binding around that run](#wire-production-and-shadow-to-one-acquisition) | Force a rejection and check both destinations. |
| Publish only successful attempts | [Stage the journal inside the retry](#choose-what-a-retry-commits) | Compare ordered entries and credits after a failed attempt. |
| Prevent a caller from reversing two scores | [Brand the arguments](#protect-the-meaning-of-an-argument) | Swap them at a call site and check the diagnostic. |
| Select a reusable algorithm | [Require a knowhow implementation](#choose-an-algorithm-for-unchanged-inputs) | Check what the caller chooses and what the result retains. |
| Reuse an intermediate image | [Choose a cache boundary](#decide-when-to-cache-a-score) | Check edge pixels and repeat the run after changing an input. |

## Lexical Names, Dynamic Bindings, and Static Checks

The [vocabulary](../papers/examples/scoped-inspection/Vocabulary.cod) gives the deployment a choice of destination. In this exercise 1 means a production command and 2 means a shadow record. A detector that passes returns 0 without asking for a destination.

```cod
export val symbol @destination:UInt64;
symbol @reject_route:proc() -> UInt64;

proc @reject_route() -> UInt64 {
    return @destination
}
export proc @reject_route;
```

The [detector](../papers/examples/scoped-inspection/Detector.cod) selects that procedure family. The caller supplies a test that returns a Boolean. Only a positive result leads to a routing request.

```cod
using "./Vocabulary.cod" proc @reject_route
using "monad" { Ordinary }

export cap Inspection extends Ordinary { export val @sample:UInt64, export val @threshold:UInt64 }

export proc inspect(action detect:[-> bool] with Inspection in G) -> UInt64 ∀[const owner G] {
    if (detect()) { return behave @reject_route() }
    return 0
}
```

The `using` declaration selects a shared identity. Declaring another symbol with the same spelling would create a different identity. For `behave`, the caller also needs to install a handler. For a [procedure symbol](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#procedure-call-forms), choose the call form according to the intended source of the routing decision.

| Call | Which code runs? | Which destination does it read? |
| --- | --- | --- |
| `@reject_route()` | The lexical procedure family, with ordinary method dispatch | The current destination |
| `behave @reject_route()` | The active handler | The current destination |
| `perform @reject_route()` | The active handler | The destination saved when this handler was installed |

## Prepare the test before acquiring a frame

The application imports `using "monad" { Ordinary, Monad, (>>=) }`. Its first action reads the existing sample. The second compares the value it receives with the current threshold.

```cod
Inspection::functor read_sample() -> UInt64 { return Inspection::@sample }
data AtLeast {}
const proc AtLeast.(())(sample:UInt64) -> bool {
    return sample >= Inspection::@threshold
}
```

The following lines in `check_shadow` build one test for both runs. At this point the camera has never been called.

```cod
own region g:Run <- make region {}
Inspection::action meets = make AtLeast in g {}
action detect = read_sample >>= meets
```

**How does the compiler find `>>=`?** The library’s [`knowhow Monad[cap M]`](https://github.com/e-wrks/cod-seed/blob/main/booter/library/monad/Operations.cod) declares the operation for two actions with the same cap. Here the compiler needs `Monad[Inspection]`. Because `Inspection` [extends `Ordinary`](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#inheriting-knowhow-implementations-through-caps), it can use the [library’s implementation for `Ordinary`](https://github.com/e-wrks/cod-seed/blob/main/booter/library/monad/__modu__.cod).

**What must the caller still supply?** The composed action keeps the `Inspection` cap. Building it stores both steps in `g`. Calling `detect()` reads the current sample and passes that `UInt64` to `meets`, which reads the current threshold.

Keep the owner `g` alive for every invocation. The [sequencing contract](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/libraries/Monad.md#capabilities-for-composition) checks that the first result can be passed to the continuation. A checked failure from the first step skips the continuation. The resulting action exposes the union of the checked exceptions from both steps, empty in this example.

The separate call to `behave @reject_route()` belongs to `inspect`. We checked this boundary by calling `detect()` directly without installing the routing procedure or either destination. The first call returned false and the second true. Neither counter advanced.

## Wire production and shadow to one acquisition

`acquire` increments the acquisition count and returns 80. `record` checks the part number and increments the counter selected by the route. The application installs the procedure once, while destination 1 is active.

```cod
val acquisitions <- 0
val commands <- 0
val would_reject <- 0
effect Inspection::@sample <- acquire(acquisitions)
effect Inspection::@threshold <- 90
effect @destination <- 1
effect proc @reject_route;
record(42, inspect(detect), commands, would_reject)
assert commands == 0 && would_reject == 0;
{{
    effect Inspection::@threshold <- 70
    effect @destination <- 2
    record(42, inspect(detect), commands, would_reject)
}};
assert Inspection::@threshold == 90 && @destination == 1
assert acquisitions == 1 && commands == 0 && would_reject == 1
```

The booter printed **1 / 0 / 1**. Production passed the part. Only the candidate requested a route. Its call used destination 2. Leaving the block restored threshold 90 and destination 1. The write to the shadow counter survived. Moving `acquire` inside `read_sample` would turn two reads of a frame into two exposures.

### Exercise both destinations

The starting case never sends a production command. Change the return value of `acquire` and leave both thresholds fixed. Adjust the assertions after each call to match the expected counts. We ran all three cases with both booters.

| Sample | Production at 90 | Shadow at 70 | Expected acquisition / command / shadow counts |
| ---: | --- | --- | --- |
| 69 | Pass | Pass | `1 / 0 / 0` |
| 70 | Pass | Reject | `1 / 0 / 1` |
| 90 | Reject | Reject | `1 / 1 / 1` |

The last row checks that a shadow request cannot issue a second command. Run another production inspection after the inner block if more parts will share the handler. It should see the outer bindings again.

## Diagnose an unexpected destination

Start from the original files for each row. For the first two, leave the original assertion in place to see it fail. Then change the expected counts to `commands == 1 && would_reject == 0` to print the observed trace.

| Edit | What the first-stage booter did | What to inspect |
| --- | --- | --- |
| Remove the inner `effect @destination <- 2` | Checked and printed **1 / 1 / 0** with the revised expectation | The outer destination remains available. |
| Change `behave` to `perform` in `Detector.cod` | Checked and printed **1 / 1 / 0** with the revised expectation | The inner destination exists, but the handler replays 1. |
| Use the bare `@reject_route()` and remove `effect proc @reject_route;` | Checked and printed **1 / 0 / 1** | The lexical method reads the current destination. No replacement handler can intercept this call. |
| Remove only `effect proc @reject_route;` | Rejected the call to `check_shadow` | Selecting a family leaves its dynamic installation to the caller. |
| Remove the sample installation | Rejected the call to `check_shadow` | The saved test still needs `Inspection::@sample`. |
| Remove `extends Ordinary` | Rejected `read_sample >>= meets` | No matching `Monad` implementation was selected. |

The checker can establish that a handler is available. Deciding whether this run may actuate equipment takes a separate check of the destination. For a version that also exercises restoration after failure, see the [scoped audit](../papers/examples/ScopedTileAudit.md#contract-and-observations).

## Add an audit without editing the detectors

Count a proposal when `record` receives a nonzero route. Count an issued command only on route 1. The original run should now report **one proposal and zero commands**. The two misrouted runs still have one proposal. A detector that calls a driver directly bypasses this audit, so a promise to cover every command must be enforced at the driver boundary.

For a new manual-inspection request, write down the two intended outcomes first. Suppose production opens a work order and shadow records a suggestion. Declare the request once in the shared vocabulary. Install the work-order provider at the production boundary and a recording provider inside the shadow run. Use the same detector in both. Force a request in each run and check for one real order and one suggestion. A gain adjustment that leaves the request and its dependencies alone needs no edit. This is the [independent extension](../papers/MarginalCostOfComposition.md#counting-the-things-authors-must-supply) the paper counts.

If a replacement handler delegates, pass the next step explicitly. Invoking `behave` again from that handler can re-enter it. `perform` also selects the active handler. Neither operation advances to an earlier wrapper.

## Choose what a retry commits

In [TileReport.cod](../papers/examples/TileReport.cod) a failed exposure still consumes two credits. The device serial and gain advance even when the report is discarded. Keep these cells and the attempt log outside the stage. Redirect only the two journals whose publication depends on acceptance.

```cod
proc stage(here body() -> bool) -> bool {
    view ids := cell(@defects_sink.value)
    view gains := cell(@samples_sink.value)
    val accepted <- false;
    {{
        effect @defects_sink = ids
        effect @samples_sink = gains
        accepted <- body()
    }};
    if (accepted) {
        @defects_sink.value <- ids.value
        @samples_sink.value <- gains.value
    }
    return accepted
}
```

Start the drafts with the existing journal prefixes. The inner block binds the two `view` symbols to local cells for the duration of the synchronous call. On leaving the block, the names refer to the enclosing sinks again. This is why the assignments under `if (accepted)` update the parent journals. Moving them inside the block would write back into the drafts. A nested stage publishes to its parent, so a later outer rejection can still discard its entries.

```cod
proc tile(scope:StageScope, k:UInt64) -> bool {
    if (scope == (PerAcquisition:StageScope)) {
        return retry_once() { stage() { inspect(k) } }
    }
    return stage() { retry_once() { inspect(k) } }
}
```

Set `k` to 1. Attempt 1 samples gain 3 and fails. Attempt 2 samples gain 4 and passes. The fixture appends one digit per entry to each journal.

| Publication unit | When is the draft created? | Published IDs | Published gains |
| --- | --- | --- | --- |
| One acquisition | Fresh draft for each call to `inspect` | `2` | `4` |
| One tile | One draft shared by both attempts | `12` | `34` |

Both orders leave four of the initial eight credits. Check the two journals separately from the final verdict. Then start with existing entries and force both attempts to fail. The original entries should survive. The example uses bounded local journals. A pair of assignments alone gives no atomicity guarantee for external devices.

[CameraReport.cod](../papers/examples/CameraReport.cod) isolates the same distinction with one credit per shot. A rejected first shot at gain 7 still spends its credit. With two credits the accepted second shot sees the restored gain 3 and publishes `23`. With only one credit the second acquisition fails. If the first shot was accepted, its entry `17` remains. Restoring a binding does not undo a write through the bound target.

### Choose between a synchronous body and a stored action

```cod
proc retry_once(here body() -> bool) -> bool { return body() || body() }
```

Use `here` when the caller lends a body for this call. The `||` operator skips the second attempt on success. The [direct lexical access contract](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#direct-lexical-access) prevents the callee from saving that body for a later run.

Use the [library’s `either`](https://github.com/e-wrks/cod-seed/blob/main/booter/library/monad/__modu__.cod) when two Boolean actions in one owner must be stored for later invocation. It runs the second only if the first returns false. A checked exception propagates. For `<|>`, read the selected `Alternative` implementation before assuming either operand will run. The next example selects one reader without invoking either one.

## Where should a policy live?

Suppose the viewer shows a raw score of 6 and a filtered score of 15. The threshold is 12. A reversed pair can change the answer to “Did filtering introduce a flag?” Start by deciding **which edits the compiler should reject**.

Run [Policies.cod](../papers/examples/scoped-inspection/Policies.cod) from the repository root. It uses two positive scores from the [grid exercise](../papers/examples/FocusedGrid.cod). The first pair of outputs is 6 and 15. The second pair is 7 and 16.

```sh
entry=papers/examples/scoped-inspection/Policies.cod
cod-booter --check-declarations "$entry"
cod-booter --run "$entry"
```

### Protect the meaning of an argument

```cod
type RawScore =: UInt64
type FilteredScore =: UInt64
func new_flag(raw:RawScore, filtered:FilteredScore) -> bool {
    return raw:UInt64 < 12 && filtered:UInt64 >= 12
}
```

These [nominal brands](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Storage.md#nominal-and-opaque-brands) give the two arguments distinct identities with the same representation. Change `new_flag(before, after)` to `new_flag(after, before)`. Both booters reject the call. Use a nominal brand when the domain can reuse the backing type’s behavior. An opaque brand such as `data RawScore =: UInt64` starts without that behavior. Both forms currently require an intrinsic numeric or immutable `String` backing.

### Choose an algorithm for unchanged inputs

The viewer sometimes needs a number immediately. Here `a.value` and `b.value` are ordinary `UInt64` fields. Both calls pass the same two values.

```cod
val raw <- select_score(a.value, b.value) where [Raw]
val filtered <- select_score(a.value, b.value) where [Filtered]
```

Put the operation in a `knowhow` so the generic body can call it using the caller’s choice of `P`. Each implementation supplies the same signature.

```cod
type Raw;
type Filtered;
knowhow Score[P] {
    func score(raw:UInt64, filtered:UInt64) -> UInt64
}
knowhow Score[Raw] {
    func score(raw:UInt64, filtered:UInt64) -> UInt64 { return raw }
}
knowhow Score[Filtered] {
    func score(raw:UInt64, filtered:UInt64) -> UInt64 { return filtered }
}
func select_score(raw:UInt64, filtered:UInt64) -> UInt64 ∀[P, Score[P]] {
    return Score::score(raw, filtered)
}
```

`type Raw;` and `type Filtered;` declare abstract types used as tags. In `∀[P, Score[P]]`, the caller supplies `P` and the checker establishes which implementation of `Score[P]` the generic body can use. The caller passes no tag value. The results remain 6 and 15 after the receivers change.

### Choose which action to keep

A live display needs to read again. [Preference.cod](../papers/examples/scoped-inspection/Preference.cod) declares two empty caps and implements `Alternative` for each. The client selects the operation and the implementations separately.

```cod
using "monad" (<|>)
using "./Preference.cod" { PreferFirst, PreferSecond, Alternative }
```

Give each pair of readers a common cap. Both pairs use the same two receivers in `g`.

```cod
PreferFirst::action raw1 = a
PreferFirst::action filtered1 = b
PreferSecond::action raw2 = a
PreferSecond::action filtered2 = b
action first = raw1 <|> filtered1
action second = raw2 <|> filtered2
assert first() == raw && second() == filtered
```

Change the two receiver fields to 7 and 16. The immediate results remain 6 and 15, while `first()` now returns 7 and `second()` returns 16. Store the immediate results when the report must reproduce the original decision. Retain the readers only when the display should follow later changes and their owner will still be live.

`PreferFirst` keeps the left action and `PreferSecond` keeps the right. Both allow exactly the same incoming effects. Change `raw1 <|> filtered1` to `raw1 <|> filtered2` and the checker rejects the mixed caps. Change it to `filtered1 <|> raw1` instead and the checker accepts the edit. The first assertion about the selected readings then fails. Both operands have the required cap, but the caller put the wrong reading first.

### Decide what a client can rely on

A library can require several operations for the same policy. Under the [CoD v0.7.3 rules](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#head-prerequisites-and-implementation-environments), a declaration such as `knowhow Parser[cap M] ∀[Monad[M], Alternative[M]]` makes both prerequisites available through `Parser[M]`, subject to visibility. Having both prerequisites alone does not establish `Parser[M]`.

An action result declared `with M` exposes the cap. A result declared [`with Alternative[M]`](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#asserting-and-forwarding-a-cap) also promises the selected choice implementation. The specification requires checking that promise even on an unused binding. The runnable example exercises the operation directly.

**Compiler limit at `09ba56f`.** Just before `action first = raw1 <|> filtered1`, both booters accept `action proof:[-> UInt64] with PreferFirst in g = a`. Changing only `with PreferFirst` to `with Alternative[PreferFirst]` gives `source read failed (code 24)` even with the implementation present. This diagnostic cannot tell the caller whether the required implementation is available.

Sometimes an existing value must keep a decision across module boundaries. For example, a [dictionary retains its hash and equality operations](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/libraries/Collections.md#selecting-key-operations) from construction. A lookup in another module must use the same rules for deciding whether `"A1"` and `"a1"` denote one key. The inspection’s caller deliberately chooses a destination afresh on each run. That is why it remains an `effect` binding.

## Decide when to cache a score

[FocusedGrid.cod](../papers/examples/FocusedGrid.cod) uses a stable image. The viewer asks for a single output. A batch inspection asks for every output. Keep the sampling rule identical in both clients.

```text
1   2   4
3   8  13
7  11  19
```

```cod
proc at_east(here sample() -> Int64) -> Int64 {
    effect @col <- east(@col)
    return sample()
}

proc at_north(here sample() -> Int64) -> Int64 {
    effect @row <- north(@row)
    return sample()
}

proc east_sum(here sample() -> Int64) -> Int64 {
    return sample() + at_east(sample)
}

proc north_difference(here sample() -> Int64) -> Int64 {
    return sample() - at_north(sample)
}

proc raw_contrast() -> Int64 {
    return north_difference() { pixel() }
}

proc north_contrast() -> Int64 {
    return north_difference() { east_sum() { pixel() } }
}
```

At the centre, the raw contrast is `8 − 2 = 6`. The filtered contrast is `(8 + 13) − (2 + 4) = 15`, enough to cross the inclusive threshold of 12. Pass the sampling operation through both scopes. Saving the original pixel instead would give `16 − 16 = 0`. Check the reported position as well as the score. The flag belongs at the centre after the temporary coordinate bindings have unwound.

### Pick a schedule for the workload

| Requested output | Compute `east_sum` on demand | Fill a separate buffer of horizontal sums once |
| --- | ---: | ---: |
| Only the centre pixel | 2 evaluations | 9 evaluations |
| All nine pixels | 18 evaluations | 9 evaluations |

These counts follow the two calls in `north_difference` even when clamping selects the same row twice. For a stable image, a buffer entry at each position equals the sum computed there on demand. Subtracting the same two entries gives the same score. Keep the input unchanged throughout the pass. Writing sums back into the source can change a neighbour before the next read.

If every evaluation publishes an event, the two schedules can produce different event counts. When a flag means one finding per frame, position and rule, publish it at that boundary and use those identifiers to suppress duplicate findings on a retry. Keep a separate trace for physical attempts when needed.

### Check the cache against real boundaries

- **Neighbour changed.** The centre depends on itself, east, north and northeast. Changing northeast from 4 to 5 lowers its score to 14. Changing only southwest leaves it at 15. Invalidate all affected outputs or key the cache by image revision, position and rule, including its boundary policy.
- **Tile seam.** A tile starting on the middle row still needs the northern row from the same image revision. Clamping at the internal seam would subtract the middle sum from itself and lose the flag.
- **Physical edge.** At the top right both moves clamp. The horizontal sum is 8 and the score is 0. The fixture checks that this visit adds no flag and restores the caller’s focus.

## Reproduce the CoD observations

We ran all five entries with both [the first-stage booter and its checked successor at `09ba56f`](https://github.com/e-wrks/cod-seed/tree/09ba56fb4ee7d29d4ca07059ada3fdf681267ade) and the matching bundled library. With either `cod-booter` on the path, run these commands from the repository root.

```sh
for entry in papers/examples/scoped-inspection/__main__.cod \
             papers/examples/scoped-inspection/Policies.cod \
             papers/examples/TileReport.cod papers/examples/CameraReport.cod \
             papers/examples/FocusedGrid.cod
do
    cod-booter --check-declarations "$entry" && cod-booter --run "$entry" || exit 1
done
```

| Entry | Printed values in order | What the assertions check |
| --- | --- | --- |
| [Shadow inspection](../papers/examples/scoped-inspection/__main__.cod) | `1 0 1` | A single exposure, the two destinations and restoration after shadow execution |
| [Score policies](../papers/examples/scoped-inspection/Policies.cod) | `6 15 7 16` | Branded inputs, values selected by type and actions selected by cap |
| [Tile report](../papers/examples/TileReport.cod) | `2 4 12 34` | The two publication orders, existing journal prefixes and nested stages |
| [Camera report](../papers/examples/CameraReport.cod) | `23 1723 17 17 0` | Gain restoration, selective publication and exhaustion of exposure credits |
| [Focused grid](../papers/examples/FocusedGrid.cod) | `6 15` | The two scores, the flag location, focus restoration and clamping at the corner |

For a cross-language comparison, see the [tile inspector](../papers/examples/ComposedTileReport.md) and [three transformer implementations](../papers/examples/ThreeBusinessTransformers.hs). The [paper](../papers/MarginalCostOfComposition.md#where-the-m--n-obligations-arise) explains which declarations count toward the cost of extending a library.
