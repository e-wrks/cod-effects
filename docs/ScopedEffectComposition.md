# Facing Complexity with Scoped Effect Composition

A factory wants to try a candidate detector on the same exposure as its production detector. Part 42 gives a reading of 80. Production rejects at 90, the candidate at 70. **How can the two runs share one reading while only production can send a reject command?**

The [exercise](../papers/examples/scoped-inspection/__main__.cod) uses counters in place of equipment. Before running it, predict the number of acquisitions, production commands and shadow records, in that order. From the repository root, use either [CoD booter at `09ba56f`](https://github.com/e-wrks/cod-seed/tree/09ba56fb4ee7d29d4ca07059ada3fdf681267ade) with its bundled `monad` library.

```sh
entry=papers/examples/scoped-inspection/__main__.cod
cod-booter --check-declarations "$entry"
cod-booter --run "$entry"
```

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

When retry enters the picture, decide whether the audit counts one logical inspection or each physical attempt. The [tile replay](../papers/examples/TileReport.cod) supplies the next step explicitly as a synchronous `here` body. Invoking `behave` again from a replacement can re-enter that replacement. `perform` also selects the active handler. Neither advances to an earlier wrapper.

Try adding a manual-inspection request. Should a shadow run open a real work order? The [companion paper](../papers/MarginalCostOfComposition.md#counting-the-things-authors-must-supply) asks which parts of that change the library can supply and which decisions remain with the deployment.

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

The viewer sometimes needs a number immediately. Here `a.value` and `b.value` are ordinary `UInt64` fields. Both calls use the same arguments.

```cod
val raw <- select_score(a.value, b.value) where [Raw]
val filtered <- select_score(a.value, b.value) where [Filtered]
```

`type Raw;` and `type Filtered;` declare abstract types used as tags. In `∀[P, Score[P]]`, the caller supplies `P` and the checker establishes which implementation of `Score[P]` the generic body can use. The caller passes no tag value. The results remain 6 and 15 after the receivers change.

### Choose which action to keep

A live display needs to read again. [Preference.cod](../papers/examples/scoped-inspection/Preference.cod) declares two empty caps and implements `Alternative` for each. The client selects the operation and the implementations separately.

```cod
using "monad" (<|>)
using "./Preference.cod" { PreferFirst, PreferSecond, Alternative }
```

`PreferFirst` keeps the left action and `PreferSecond` keeps the right. Both allow exactly the same incoming effects. Change `raw1 <|> filtered1` to `raw1 <|> filtered2` and the checker rejects the mixed caps. Change it to `filtered1 <|> raw1` instead and the checker accepts the edit. The first assertion about the selected readings then fails. Both operands have the required cap, but the caller put the wrong reading first.

### Decide what a client can rely on

A library can require several operations for the same policy. Under the [CoD v0.7.3 rules](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#head-prerequisites-and-implementation-environments), a declaration such as `knowhow Parser[cap M] ∀[Monad[M], Alternative[M]]` makes both prerequisites available through `Parser[M]`, subject to visibility. Having both prerequisites alone does not establish `Parser[M]`.

An action result declared `with M` exposes the cap. A result declared [`with Alternative[M]`](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#asserting-and-forwarding-a-cap) also promises the selected choice implementation. The specification requires checking that promise even on an unused binding. The runnable example exercises the operation directly.

**Compiler limit at `09ba56f`.** Just before `action first = raw1 <|> filtered1`, both booters accept `action proof:[-> UInt64] with PreferFirst in g = a`. Changing only `with PreferFirst` to `with Alternative[PreferFirst]` gives `source read failed (code 24)` even with the implementation present. This diagnostic cannot tell the caller whether the required implementation is available.

Sometimes an existing value must keep a decision across module boundaries. For example, a [dictionary retains its hash and equality operations](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/libraries/Collections.md#selecting-key-operations) from construction. A lookup in another module must use the same rules for deciding whether `"A1"` and `"a1"` denote one key. The inspection’s caller deliberately chooses a destination afresh on each run. That is why it remains an `effect` binding.
