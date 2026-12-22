# Closures Are a Poor Man’s Objects

**The lexical lifetime of a `here` callback in CoD¹**

## Abstract

How much of the work of a closure can a library do while the caller still owns every lexical binding? CoD¹ lets a library invoke a `here` callback repeatedly and forward it synchronously. The body can update its supplier’s live variables and even return from that invocation. The library has no operation that turns this access into a value it can keep past the supplier’s lifetime. A running example distinguishes retiring a forwarding call from retiring the supplier. A second example shows what an author must decide when work really does outlive its builder. We defend excluding closure values from CoD¹ on the grounds that the retained state, authority to change it and time of selection should be visible in the implementation.

## Which call has to stay alive?

A fare search visits 80 and then 95. The caller wants a running total. The library knows how to enumerate fares. Why should it have to know how the caller keeps accounts?

```cod
proc total() -> UInt64 {
    val sum <- 0:UInt64
    defer { behave @print(3:UInt64) }
    return relay((fare) => {{
        sum <- sum + fare
        return sum
    }})
}
```

This is the familiar use of a closure. The author writes a body next to the variable it uses, then hands the body to someone else. Both visits must update **the same slot in this invocation of `total`**. A fresh copy initialized to zero for each visit would yield 95 on the second visit. A global accumulator could mix two searches.

CoD¹ calls the mechanism [direct lexical access](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#direct-lexical-access). Here is the rest of the call chain in [HereLifetime.cod](examples/HereLifetime.cod).

```cod
proc relay(here visit(fare:UInt64) -> UInt64) -> UInt64 {
    defer { behave @print(1:UInt64) }
    effect return scan(visit)
}

proc scan(here visit(fare:UInt64) -> UInt64) -> UInt64 {
    defer { behave @print(2:UInt64) }
    behave @print(visit(80:UInt64))
    return visit(95:UInt64)
}
```

The relay forwards `visit` and retires. Its cleanup prints 1 **before the first visit**. The scanner calls the body twice. The first call returns 80 to the scanner, which prints it. The second returns 175. The scanner and supplier clean up in that order, printing 2 and 3. The client prints 175.

**A callback can outlive a forwarding call. It cannot outlive the invocation that supplied the body.** At each invocation the original supplying activation, the slots the body uses, their owners and the applicable control destinations must still be live. A recursive call to the same declaration would be a different activation. Passing the body through a compatible `here` parameter preserves that association. It grants no right to prolong it. [CoD v0.7.2 callable selection and storage](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#callable-selection-and-storage)

## Move one word up the call chain

Move `effect` from `return scan` in `relay` to `return relay` in `total`. Ordinary `return` evaluates its operand while the current invocation is live. [Explicit tail transfer](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/ResultsAndCleanup.md#explicit-tail-transfer) prepares the call, settles cleanup and retires the transferring invocation before entry. This time the departing invocation owns `sum`. The very first addition would need a slot whose lifetime has ended.

| Independent edit to the program | Observation | What the caller learns |
| --- | --- | --- |
| As printed | `1 80 2 3 175` | The body survives retirement of the relay. |
| Use `return scan(visit)` in the relay | `80 2 1 3 175` | Keeping the relay live changes cleanup order even when the total agrees. |
| Use single braces around the supplied body | `1 2 3 80` | The first `return sum` leaves `total`. The scanner never prints a reply or visits 95. |
| Move `effect` from the relay to the supplier | Rejected at `relay` | Entering after cleanup would require the retired supplier. |

These are observations from the [checked CoD booter](https://github.com/e-wrks/cod-seed/tree/47b5362961be71025755dbc3dc0d28f429e4940a) on Linux x86-64. From the repository root, check each variant separately and run the accepted ones.

```sh
cod-booter --check-declarations papers/examples/HereLifetime.cod
cod-booter --run papers/examples/HereLifetime.cod
```

The last variant failed declaration checking with “cannot prove this call can enter after cleanup of the transferring invocation”. Leaving both calls as transfers also failed, even after replacing the addition and return in the body with just `return fare`. The diagnostic establishes refusal of this transfer. It cannot tell us whether the checker distinguished the particular read of `sum`. The contract rules out the original transfer independently.

The single-brace case shows why keeping the bits of `sum` would solve only half the problem. Suppose the scanner queued the body and returned. After `total` delivered its answer, where would `return sum` deliver a replacement? Even a separately allocated cell cannot supply a second live return destination. Changing to double braces makes the return local to the callback. It leaves the lifetime of `sum` unchanged. [Two live destinations](EffectfulLambda.md#one-operation-two-live-destinations)

## Is this a closure?

A [closure](https://github.com/e-wrks/cod-lang/blob/main/docs/Glossary.md#closure) pairs code with bindings from its defining environment. If the question is how `scan` can run somebody else’s code against somebody else’s `sum`, **`here` is CoD¹’s solution to that closure problem**. The caller supplies the body and the live context in which its names and exits have meaning. If the question is what value `scan` received that it can put away for tomorrow, the answer is none. CoD¹ excludes closure values.

A receiver of `here` can invoke it, skip it or forward it synchronously. An API can promise a more specific count. A receiver cannot return the body as a function value, put it in a regional action field or enqueue it for a later turn. A queue that usually drains immediately still permits a late delivery unless its contract guarantees synchronous use. Boxing the local, keeping the frame or silently changing an access into a snapshot would give the compiler a choice the source never made. [Language model](https://github.com/e-wrks/cod-lang/blob/main/design/CallableViewsAndCaptures.md#language-model-no-closure-abstraction)

Why put the restriction on the parameter? Consider replacing `scan` in a library upgrade. The author of `total` should be able to see from `here visit` that the library cannot silently start saving visitors for tomorrow. A promise in the current loop implementation would force every caller to inspect the replacement. With the restriction in the interface, a change to deferred work needs a different interface. The caller then gets to decide what should survive.

This is a restriction on what the program may do. It prescribes no particular calling convention. An implementation can pass a frame reference, specialize the receiving call or inline the body as long as accesses, destinations and cleanup agree. Equally, a language with closure values can enforce lifetimes. The question for CoD¹ is what an implementer should have to specify when a dependency crosses a lifetime boundary.

## The next caller really does arrive tomorrow

Tomorrow’s search needs the same discount policy. Should the booking desk keep yesterday’s ceiling, follow corrections to the tariff it selected, or ask tomorrow’s operator? Each can be written as a function of one fare. To see the difference, inspect what [the builder](examples/FarePolicy.cod) puts in the catalog.

```cod
slot = make Tariff in g { maximum <- 100:UInt64 }
quote = make Quote in g { maximum <- g.slot.maximum }
live = make Live in g { tariff = g.slot }
current = make Current in g {}
```

The quote holds bits. The live rule holds an edge to the same tariff in g. The last node has no fields. Its interpreter reads the current `@limit`. The builder returns the owning region. The search can now run with a fresh callback and a fresh total.

Try a change that looks harmless at construction. Give the live rule a private tariff initialized with the same ceiling.

```cod
live = make Live in g { tariff = make Tariff in g { maximum <- g.slot.maximum } }
```

Run `cod-booter --run papers/examples/FarePolicy.cod` before and after replacing that one line. The [complete trace](AlgebraicEffectsIsAllYouNeed.md#one-mutation-three-answers) compares lexical and regional reads with the same inputs. In both programs the slot is switched to a second tariff. The original ceiling is then edited from 100 to 70.

| Offers from the live rule | After the slot switches | After the original tariff changes |
| --- | --- | --- |
| Edge to the selected tariff | 80, 95 | None |
| Edge to a private duplicate | 80, 95 | 80, 95 |

Both versions compiled and ran. Both keep their targets alive. Only one preserves the promised sharing. The first disagreement occurs at the fifth number of the second group, which changes from `0` to `8095`. The experiment observes sharing through a write. It cannot establish general graph identity from outputs alone.

This is the positive case for an object in CoD¹. An author reviewing the construction can point to the exact edge on which the correction depends. They can ask who may write the target and whether an edit should follow that edge. A closure implementation can expose the same decisions through explicit capture modes and ownership rules. Once the decisions are explicit, CoD¹ already has fields, typed edges and ordinary owners to express them. The price is extra declarations and explicit construction when a computation must escape.

## What the object leaves open

Must the author now write a class for every function? A [stateless owned callable](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#owned-callables) has one body and two entry paths. Consider an archive that already knows the report ID and a second caller that will obtain it by filing a report.

```cod
export functor shelf_for_report(id:ReportId) -> ArchiveShelf {
    return shelf_for_batch(filing_batch(id))
}
```

The direct `shelf_for_report(id)` needs no receiver allocation. In `action shelved = shelf_for_report · reporting`, construction prepares a receiver in the reporting owner. Calling `shelved(outcome)` issues the report and maps its ID. A reservation failure during preparation can prevent the second program from starting. An implementation that also reserved a receiver for the direct call would introduce that risk into ordinary lookup.

This shelf example illustrates the contract. The [earlier explicit-receiver comparison](../applications/monad/README.md#mapping-an-issued-report) recorded one filing and shelf 17 for report 171080. The checked booter used here rejects the older generic declarations in `shipping.cod`. Updating the binder spelling alone still leaves the first `>>=` without a matching `Monad` implementation. A useful further check would exercise the singleton and explicit receivers after a backing move and then refuse the reservation before filing.

Two shorter programs exercise the current distinction. With the same checked booter, run these commands from the matching `cod-seed` checkout.

```sh
cod-booter --run workloads/level-2/owned-callables/Copy.cod
cod-booter --run workloads/level-2/cap-operations/Later.cod
```

[Copy](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/owned-callables/Copy.cod) printed `2 8 2 2`. The direct caller installs 8 in its scope and the surrounding calls see 2. In [Later](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/cap-operations/Later.cod) a factory prepares a fee reader and a receiver holding 100, composes them with `>>=` and returns the region before the client installs a fee. The client obtained `103 107 103`. The selected receiver survived the factory. The fee changed and was restored.

The [HLVM design](AlgebraicEffectsIsAllYouNeed.md#three-decisions-behind-one-choice) generalizes that split. OOP makes the stored state explicit. OsOP lets a library define what the participants do together. COP bounds the required effects so the running program can connect to its caller’s environment. A lexical function value selects code, a lexical functor value borrows a receiver, and a typed action field retains a same-owner receiver edge with its call interpretation. None lets an application store yesterday’s `here` body.

## The converse belongs to CoD²

The [CoD charter](https://github.com/e-wrks/cod-lang/blob/main/design/Manifesto.md#2-领域语义是一等对象) takes both sides of the [old exchange about objects and closures](https://people.csail.mit.edu/gregs/ll1-discuss-archive-html/msg03277.html) seriously. The proposed companion, *Objects Are a Poor Man’s Closures*, belongs to CoD². Its question is why a domain author should have to design a catalog layout at all to say “honor the selected tariff, including corrections.”

The case to make there is for confining OO encapsulation to the engineering of machine execution. An author could close a rule over the chosen tariff and compose it with a search. The implementation would have to account for each free binding, when it is read, what keeps it live and which edits reach it. An independent check should reject the private duplicate above and a translation that replaces an outward return with a local reply. These are [obligations for closure elimination](https://github.com/e-wrks/cod-lang/blob/main/design/ComprehendOnDemand.md#先证明消解闭包保留了什么). A general translation and its proof remain research questions.

## Conclusion

CoD¹ draws the line at the lifetime of the supplying invocation. A library can pass a body through several hands, call it twice against the same local state and let it return to its original caller. When the work has to survive that caller, the author must decide which state survives, who owns it and what the next invocation supplies. The two experiments show why each decision matters. They leave open how much work authors save or incur by making the decisions explicit and how much of that work CoD² can derive and verify.
