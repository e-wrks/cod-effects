# Closures Are a Poor Man’s Objects

**Direct Lexical Access is all you need**

## Abstract

**Control never escapes. State can.** When state escapes, represent it with objects the machine can track and use directly.

Why ask a programmer to name the objects behind a reusable calculation when a closure can express it in one line? Consider a fare search. Tomorrow’s search must see corrections to the selected tariff, start a fresh total and use the fee set by the operator on duty. A correct price today tells us little about which of those promises will hold tomorrow.

CoD¹ lets a library borrow a caller’s live state through a `here` callback. The caller can see from the interface that the library cannot keep the body for tomorrow. For work that survives, CoD¹ asks the author to make the retained state and its owner explicit. What does that extra work buy? Following one stored reference explains why a saved search missed a correction. Tracing one operation exposes a duplicate adjustment even when every price agrees with the approved calculation. These are the checks a reviewer needs before deciding what to change.

## Which call has to stay alive?

A fare search visits 80 and then 95. The caller wants a running total. The library knows how to enumerate fares. Why should it have to know how the caller keeps accounts?

The caller could allocate a counter object, give the library a reference and arrange for the counter to stay live. But the caller already has a place for the sum, and the last addition must happen before the caller delivers its answer. If the library can promise to finish with the body in time, the caller can keep the counter local.

```cod
default UInt64

proc total() -> UInt64 {
    val sum <- 0
    defer { behave @print(3) }
    return relay((fare) => {{
        sum <-:+ fare
        return sum
    }})
}
```

This is the familiar use of a closure. The author writes a body next to the variable it uses, then hands the body to someone else. Both visits must update **the same slot in this invocation of `total`**. A fresh copy initialized to zero for each visit would yield 95 on the second visit. A global accumulator could mix two searches.

CoD¹ calls the mechanism [direct lexical access](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#direct-lexical-access). Here is the rest of the call chain in [HereLifetime.cod](examples/HereLifetime.cod).

```cod
proc relay(here visit(fare:UInt64) -> UInt64) -> UInt64 {
    defer { behave @print(1) }
    effect return scan(visit)
}

proc scan(here visit(fare:UInt64) -> UInt64) -> UInt64 {
    defer { behave @print(2) }
    behave @print(visit(80))
    return visit(95)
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

The original experiment used the [checked CoD booter](https://github.com/e-wrks/cod-seed/tree/47b5362961be71025755dbc3dc0d28f429e4940a) on Linux x86-64. We reproduced the traces and rejections on a development build with [`default UInt64`](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Source.md#numeric-inference-and-text-literals) in the fare programs. From the repository root, check each variant separately and run the accepted ones.

```sh
cod-booter --check-declarations papers/examples/HereLifetime.cod
cod-booter --run papers/examples/HereLifetime.cod
```

The last variant failed declaration checking with “cannot prove this call can enter after cleanup of the transferring invocation”. Leaving both calls as transfers also failed, even after replacing the addition and return in the body with just `return fare`. The diagnostic establishes refusal of this transfer. It cannot tell us whether the checker distinguished the particular read of `sum`. The contract rules out the original transfer independently.

The single-brace case shows why keeping the bits of `sum` would solve only half the problem. Suppose the scanner queued the body and returned. After `total` delivered its answer, where would `return sum` deliver a replacement? Even a separately allocated cell cannot supply a second live return destination. Changing to double braces makes the return local to the callback. It leaves the lifetime of `sum` unchanged. [Two live destinations](EffectfulLambda.md#one-operation-two-live-destinations)

## Is this a closure?

A [closure](https://github.com/e-wrks/cod-lang/blob/main/docs/Glossary.md#closure) pairs code with bindings from its defining environment. If the question is how `scan` can run somebody else’s code against somebody else’s `sum`, **`here` is CoD¹’s solution to that closure problem**. The caller supplies the body and the live context in which its names and exits have meaning. If the question is what value `scan` received that it can put away for tomorrow, the answer is none. CoD¹ excludes closure values.

Imagine a library upgrade that starts queuing visitors to run after the scanner returns. How would the author of `total` discover the change? A promise buried in the original loop would send the author back to read the replacement. The `here visit` parameter makes the lifetime promise part of the interface. The library can change the loop, forward the visitor or retire an intermediary. To offer delivery after the supplier returns, it needs a different interface. The caller gets a chance to decide what the queue may keep.

There is a limit to what the caller learns. A `here` parameter alone allows zero, one or several calls. A scanner that omits the second seat can respect every lifetime rule and still give the wrong total. The promise to visit each seat exactly once belongs to the scanner. [Direct lexical access](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#direct-lexical-access)

### Why leave closure values out?

A language with closures can give a parameter a nonescaping contract too. That would solve the immediate problem just as well. A language with escaping closures also gives the booking desk an attractive way to package a search for tomorrow. The author can write the predicate once, close it over the selected tariff and hand it to a client.

Now suppose the desk must identify every search affected by a correction **before** publishing it. Calling a predicate on sample fares tells us which prices it accepts today. Even trying every fare cannot distinguish two rules that currently read equal ceilings from different places. An opaque object has the same limitation.

The desk needs to inspect the dependency. It already has to track which catalog records refer to the same tariff, who can change it and how long each reference is valid. If a saved search records its selection as an ordinary typed edge, the same inspection can include the search. A second way to retain an environment would have to make those dependencies equally accessible to the editor. CoD¹ keeps one way to represent them and lets `here` handle the cases that need no saved environment. [CoD¹ language model](https://github.com/e-wrks/cod-lang/blob/main/design/CallableViewsAndCaptures.md#language-model-no-closure-abstraction)

## The next caller really does arrive tomorrow

The booking desk asks for a saved search that follows corrections to the tariff selected today, even if the desk switches to another tariff. A customer holding a fixed quote has a different promise. Their ceiling must survive a correction unchanged. A third customer asks for the limit in force when they travel. All three predicates can accept exactly the same fares today.

Where would a reviewer look to find out which promise a saved search makes? Start with what [the builder](examples/FarePolicy.cod) puts in the catalog.

```cod
slot = make Tariff in g { maximum <- 100 }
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

Both versions compiled and ran. The first disagreement occurs at the fifth number of the second group, which changes from `0` to `8095`. The experiment observes sharing through a write. It cannot establish general graph identity from outputs alone.

Suppose the desk finds that the saved search still offers 80. A reviewer can follow `live.tariff` and ask whether the correction and the search reached the same object. Finding a private duplicate explains the stale offer without inspecting the traversal. The fixed quote is supposed to keep the old ceiling. A repair that changed every snapshot to a live reference would break a promise to the second customer.

A closure can make the same distinctions by capturing the value, the selected object or a way to look up the current limit. CoD¹ pays for named receivers and construction code so that the desk can inspect those relationships with the same operations it uses for the rest of the catalog. For a rule used only during one scan, that cost would buy little. Direct lexical access covers that case.

## Where OOP, OsOP and COP meet

The desk now requires **one adjustment per ticket**. The adjustment is 100 and the operator’s fee is 3. A ticket costs 103. After a revision, the price rises to 203. Did someone approve a new adjustment of 200, or did the system apply the old one twice? A third possibility is that the operator changed the fee to 103.

Those explanations call for different remedies. The first sends us to the stored rate, the second to the calculation and the third to the operator on duty. What would allow the desk to investigate each without reconstructing the whole search?

In [Later.cod](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/cap-operations/Later.cod), a factory knows the adjustment before any operator installs a fee. The same plan must serve several fee schedules.

```cod
cap Fee extends Ordinary { val @fee:UInt64 }
Fee::functor readNote() -> UInt64 { return Fee::@fee }
data Body { extra:UInt64 }
const proc Body.(())(n:UInt64) -> UInt64 { return n + self.extra }
data Plan[owner G] { action read:[-> UInt64] with Fee in G }
```

The factory connects them in a region g.

```cod
Fee::action message = make Body in g { extra <- 100 }
action note = readNote >>= message
plan = make Plan in g { read = note }
```

### OOP encapsulates state

To check the rate, follow the plan to the `Body` receiver. The field `extra` holds 100. Its call operator adds that amount to its input. This is the local job of **Object-Oriented Programming (OOP)**. An author can explain the adjustment using one object and its operation, without knowing how the operator obtains a fee.

The factory returns the region g. The plan’s typed action field `read` retains an edge to the composed receiver in that owner. The client can reach the same calculation after the factory’s local names `message` and `note` have disappeared. The owner answers how long the calculation is available. A field containing 100 still leaves open how many times the calculation uses it. [Callable selection and storage](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#callable-selection-and-storage)

### OsOP expresses the joint behavior

To check for a duplicate adjustment, follow the composition. In `readNote >>= message`, the author chooses to read the fee first and pass it to the adjustment. A second `>>= message` would apply the same receiver again. A reviewer who counted objects would still find just one `Body`.

**Objects-Oriented Programming (OsOP)** lets a third author supply the rule for working together. The `Monad` declaration names `>>=`. The implementation that `Fee` inherits from `Ordinary` builds a receiver that invokes the first action once, passes its successful result to the second and skips the second on failure. The library can implement this rule as a method of the receiver it builds. The fee reader can then serve another calculation, and the adjustment can accept another source, without either author adding a method for each new pairing. [Composition under a cap](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/libraries/Monad.md#capabilities-for-composition)

### COP connects the calculation to this invocation

To check the third explanation, ask which fee was in force for that ticket. Saving the first operator’s fee in the plan would leave the next shift charging the old rate. Rebuilding every plan at each shift change would make every user of the fee responsible for keeping it current.

**Capability-Oriented Programming (COP)** lets the client change the supply once around the work of that shift. The cap `Fee` bounds which effect symbols the action may require. The caller must cover that ceiling. When the reader asks for `Fee::@fee`, it reaches the active installation. The client installed 3, used 7 in a nested scope and called again after that scope ended. One plan gave **103, 107, 103**. A stale fee would be visible on the second or third call. [Invocation requirements](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#head-prerequisites-and-implementation-environments) · [OsOP & COP](OsOP.md#what-survives-in-the-regular-compiler)

### Three ways to get 203

Can a second price settle the dispute? We tried each change independently, then priced a ticket under a different fee and again after restoring the outer fee. The development build reproduced the [earlier build’s](https://github.com/e-wrks/cod-seed/tree/47b5362961be71025755dbc3dc0d28f429e4940a) results for the first three rows. We added the outer fee change on the development build. To reproduce the rows, run `build/checked/bin/cod-booter --run workloads/level-2/cap-operations/Later.cod` from a matching `cod-seed` checkout.

| Edit | Prices under the three calls | Inputs to `Body` on the first call |
| --- | --- | --- |
| Original | 103, 107, 103 | 3 |
| Set `extra` to 200 | 203, 207, 203 | 3 |
| Compose `(readNote >>= message) >>= message` with the original 100 | 203, 207, 203 | 3, 103 |
| Change the outer fee from 3 to 103 | 203, 107, 203 | 103 |

With the nested fee fixed at 7, the price of 107 identifies the change that affected only the outer fee. The other two changes both give 207. Repeating the same price check under another fee would still leave them tied.

To count adjustments, we added `using @print` to `Fee` and inserted `behave @print(n)` before the addition in `Body.(())`. This adds an effect requirement to the instrumented programs. We recorded the prices before adding this observer. On the first ticket the higher rate now prints `3 203` and the repeated adjustment prints `3 103 203`, including the final price. The extra 103 is the second input to `Body`. That call violates the desk’s rule even though the customer pays the approved total. Changing the amount again would leave the duplicate in place.

A second pair of edits tests what the client owes. Remove the outer installation and the first call, leaving the nested call and the call after restoration. The checker rejected the uncovered last call even when we changed `readNote` to return a constant. In the original program, declaring `cap Equal extends Fee {}` and changing the declaration of `readNote` from `Fee::functor` to `Equal::functor` left the two operands under different caps. The checker rejected `>>=` even with all the original installations in place. The [compiler workload](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/cap-operations/infix.py) includes both controls.

### What the next caller supplies

Return to `total`. A search can keep its pricing plan, choose how often to apply an adjustment and run under another fee schedule. None of those choices keeps yesterday’s `sum` or its return destination alive. Each search supplies a fresh `here` body. If two searches must contribute to one running account, that account needs an owner and a rule for updating it. That is a change to the application contract.

Suppose a library offered to “save the environment” of the search. It would have to keep the selected tariff, preserve the chosen sequence of adjustments, leave the fee open to the next caller and let the current total expire. A blanket rule to copy everything or share everything gets at least one of these wrong. CoD¹ makes the author express each dependency at the point where its contract is known.

## The converse belongs to CoD²

The [CoD charter](https://github.com/e-wrks/cod-lang/blob/main/design/Manifesto.md#2-领域语义是一等对象) takes both sides of the [old exchange about objects and closures](https://people.csail.mit.edu/gregs/ll1-discuss-archive-html/msg03277.html) seriously. [Objects Are a Poor Man’s Closures](ObjectsAreAPoorMansClosures.md) asks which of these implementation decisions a domain author should have to make.

## Conclusion

The strongest reason to draw this boundary is what a caller can check before accepting a change. A library can replace its scanning loop while the `here` contract protects the lifetime of the caller’s local state. A desk can follow a tariff correction through a stored edge, count applications of an adjustment and change the operator’s fee without rebuilding the plan. Each check answers a question the final price alone leaves open.

Explicit receivers cost declarations and construction work. A closure with explicit capture choices could preserve the same behavior. The case for CoD¹ rests on reusing the object model that its readers and editors already need. The experiments identify mistakes a reviewer can distinguish. Whether reviewers find them faster is still open. Give one group a closure implementation and another the explicit objects. Ask both to fix the missed correction and the duplicate adjustment while preserving the fixed quote. Compare the time to a correct repair and the number of unrelated operations each group had to inspect.
