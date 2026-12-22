# Closures Are a Poor Man’s Objects

**Direct Lexical Access is all you need**

## Abstract

**Control never escapes. State can.** When state escapes, represent it with objects the machine can track and use directly.

In CoD¹, a `here` callback can return from the invocation that supplied it. It cannot keep that return destination alive after the invocation ends. We show how direct lexical access lets a library forward the body and call it twice without a closure value, even after the forwarding call has retired.

What can the library keep for the next call? State can outlive the supplier when an explicit owner keeps it alive. Objects encapsulate state, a joint operation defines how the participants work together, and the caller supplies the dynamic bindings their contract requires. In one experiment, doubling a stored amount and applying the same operation twice give identical answers. Observing the calls distinguishes the two programs. We argue that a CoD¹ implementation should expose these decisions independently.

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

## Where OOP, OsOP and COP meet

The tariff example settles which object a later search should consult. It leaves two questions open. Who says how to combine the tariff with another operation? Who connects that operation to the environment of a particular search?

Consider a price made up of a configured amount and the fee in force when the client asks. A factory knows the amount today. It has no fee installed. The client wants to keep the calculation and run it under several fee schedules. Here are the participants in [Later.cod](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/cap-operations/Later.cod).

```cod
cap Fee extends Ordinary { val @fee:UInt64 }
Fee::functor readNote() -> UInt64 { return Fee::@fee }
data Body { extra:UInt64 }
const proc Body.(())(n:UInt64) -> UInt64 { return n + self.extra }
data Plan[owner G] { action read:[-> UInt64] with Fee in G }
```

The factory connects them in a region g.

```cod
Fee::action message = make Body in g { extra <- 100:UInt64 }
action note = readNote >>= message
plan = make Plan in g { read = note }
```

### OOP encapsulates state

The `Body` receiver holds 100. Its call operator adds `self.extra` to the number it receives. The factory returns the region g with the plan as its root. The typed action field `read` retains an edge to the composed receiver in that owner. Reading the field gives the client a fresh lexical view. The local names `message` and `note` can disappear when the factory returns.

**Object-Oriented Programming (OOP)** gives the author a place to put the amount and the operation that knows how to use it. That local behavior matters. It lets someone who understands the amount change its representation without having to define how a fee reader runs. [Callable selection and storage](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#callable-selection-and-storage)

### OsOP expresses the joint behavior

Who decided that the fee reader runs first? The author of `readNote >>= message` chose sequencing. The `knowhow` declaration for `Monad` defines the operation `>>=`. The cap `Fee` inherits the implementation from `Ordinary`. That implementation builds a receiver that calls the first action once and, on success, passes its result to the second. A failure of the first skips the second. The implementation keeps the result under `Fee` so the client can compose it again with the appropriate evidence.

**Objects-Oriented Programming (OsOP)** puts the rule for working together where an author can talk about both participants. Neither participant needs a method naming the other. The library can implement their joint behavior as a method of the receiver it builds. So the boundary is visible even inside a single object. Its fields say which two actions it retains. The selected implementation says when each action runs and how the first result reaches the second. [Composition under a cap](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/libraries/Monad.md#capabilities-for-composition)

### COP connects the calculation to this invocation

The client installs `Fee::@fee` at 3, calls the plan, installs 7 in a nested scope, calls again, then calls once more outside that scope. The answers are **103, 107, 103**. Each invocation enters the same composition. Its first step reads the active installation.

**Capability-Oriented Programming (COP)** gives the two sides of this connection separate jobs. The nominal cap `Fee` bounds which effect symbols the action may require. The caller must cover that ceiling. Dynamic installation determines which binding a request reaches. Inheriting a sequencing implementation supplies no fee. Installing a fee supplies no sequencing implementation. [Invocation requirements](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#head-prerequisites-and-implementation-environments) · [OsOP & COP](OsOP.md#what-survives-in-the-regular-compiler)

### Two ways to get 203

Which decision changed if the first price rises from 103 to 203? From the root of [cod-seed at the tested revision](https://github.com/e-wrks/cod-seed/tree/47b5362961be71025755dbc3dc0d28f429e4940a), run `build/checked/bin/cod-booter --run workloads/level-2/cap-operations/Later.cod`. We made each edit independently, starting from the original program.

| Edit | Prices under the three calls | Inputs to `Body` on the first call |
| --- | --- | --- |
| Original | 103, 107, 103 | 3 |
| Set `extra` to 200 | 203, 207, 203 | 3 |
| Compose `(readNote >>= message) >>= message` with the original 100 | 203, 207, 203 | 3, 103 |
| Change only the nested installation from 7 to 9 | 103, 109, 103 | 3 |

We obtained the prices from the uninstrumented programs. To observe the last column, include `using @print` alongside `val @fee:UInt64` in `Fee` and insert `behave @print(n)` before the addition in `Body.(())`. The first call in the two middle rows then prints `3 203` and `3 103 203` respectively, including the final price. The observer adds a requirement to both variants. The original price alone could never tell a reviewer whether the second call occurred.

A second pair of edits tests what the client owes. Remove the outer installation and the first call, leaving the nested call and the call after restoration. The checker rejected the uncovered last call even when we changed `readNote` to return a constant. In the original program, declaring `cap Equal extends Fee {}` and changing the declaration of `readNote` from `Fee::functor` to `Equal::functor` left the two operands under different caps. The checker rejected `>>=` even with all the original installations in place. The [compiler workload](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/cap-operations/infix.py) includes both controls.

### What the next caller supplies

Return to `total`. A search can keep its pricing plan, choose how often to apply an adjustment and run under another fee schedule. None of those choices keeps yesterday’s `sum` or its return destination alive. Each search supplies a fresh `here` body. If two searches must contribute to one running account, that account needs an owner and a rule for updating it. That is a change to the application contract.

Suppose a library offered to “save the environment” of the search. It would have to keep the selected tariff, preserve the chosen sequence of adjustments, leave the fee open to the next caller and let the current total expire. A blanket rule to copy everything or share everything gets at least one of these wrong. CoD¹ makes the author express each dependency at the point where its contract is known.

## The converse belongs to CoD²

The [CoD charter](https://github.com/e-wrks/cod-lang/blob/main/design/Manifesto.md#2-领域语义是一等对象) takes both sides of the [old exchange about objects and closures](https://people.csail.mit.edu/gregs/ll1-discuss-archive-html/msg03277.html) seriously. [Objects Are a Poor Man’s Closures](ObjectsAreAPoorMansClosures.md) asks which of these implementation decisions a domain author should have to make.

## Conclusion

A `here` callback lets a library borrow the caller’s live state and control destinations. Forwarding preserves that relationship only while the supplier and the required owners remain live. For work that survives the supplier, CoD¹ makes the retained state, joint operation and incoming requirements separately visible. An edit to a shared tariff exposes a mistaken copy. Counting calls distinguishes a changed receiver from a changed composition even when all three prices agree. These cases motivate the design. They leave open the cost to authors and how much of that work CoD² can derive and verify.
