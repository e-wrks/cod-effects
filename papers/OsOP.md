<a id="osop--capability-oriented-programming-revisited"></a>

# OsOP & COP

Object**s**-Oriented Programming · Capability-Oriented Programming Revisited

**OsOP** asks *what can these objects do together?*\
**COP** asks *which effects may their work require?*

> The plural of “I can” is “we can.”\
> That is a terrible inference rule.

Working paper · [Executable model](examples/OsOP.hs) · [Composition question](https://github.com/e-wrks/cod-effects/issues/27)

## Abstract

What can independently authored objects do together, and what does the result promise to the next caller? **Objects-Oriented Programming (OsOP)** locates their joint operation in a selected `knowhow` implementation. **Capability-Oriented Programming (COP)** bounds the effect symbols that invoking the resulting action may require. In [CoD v0.7.1](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/libraries/Monad.md#capabilities-for-composition) a generic helper can change the result type twice while preserving the nominal cap. A caller with evidence for choice can then compose the result again.

Two parcel comparisons have identical signatures. Calling the wrong one changed 54 of 81 answers. An explicit member reference shares one comparison. A separate prerequisite lets a client rely on the other operations of the head. In a second example a stored action kept its cap while three invocations observed successive installations and returned 103, 107 and 103.

We distinguish what the type of an operation establishes from what its implementation must do. In a typed model two implementations preserve the same static guarantee, produce the same failure and leave the same cursor. One makes an extra call. The [extended version of Effectful Lambda](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#can-an-outer-choice-see-a-cut-inside-bind) follows that question into the execution of a CoD parser. The regular compiler runs cover selected contracts in a program built from source. Interchange between independently compiled producers and consumers remains open.

## The extra letter

Two objects walk into a method. Who owns it?

Neither has to. In CoD a third module can introduce them.

> **OOP gives behavior to objects.**\
> **OsOP makes behavior a joint venture among objects.**\
> **COP puts the venture’s effects on the record.**

A `knowhow` declares the terms of the venture. Its selected implementation owns the joint behavior. Here *owns* means taking responsibility for defining how the participants work together. The participating objects retain their own identities, storage owners and lifetimes.

Suppose one author supplies a scan and another supplies a manifest entry. An integrating module knows when one matches the other. It can supply `CrossEq[ScannedSeal,ManifestSeal]`. That says something about **this pair**. Even perfect equality implementations for each type against itself would leave the cross-type question open. Conversely, the cross-type operation need not give either type a new member.

In the smaller [CoD example](https://github.com/e-wrks/cod-seed/blob/b27eb80/workloads/level-2/knowhow/seals/Seals.cod), one module declares both types and their equality. A [separate module](https://github.com/e-wrks/cod-seed/blob/b27eb80/workloads/level-2/knowhow/seals/Compare.cod) supplies ordering for the pair. It owns neither type.

The *s* in Object**s**-Oriented Programming is deliberately awkward. It puts a question into what used to be the most comfortable part of the name. Which objects, in which roles, under whose interpretation? The operands can be ordered. Knowing how to compare a scan to an entry need not establish the reverse comparison.

There is ample precedent. [Common Lisp generic functions](https://www.lispworks.com/documentation/HyperSpec/Body/07_f.htm) organize methods around an operation. [Julia](https://docs.julialang.org/en/v1/manual/methods/) selects methods using multiple argument types. [Multi-parameter type classes](https://downloads.haskell.org/ghc/latest/docs/users_guide/exts/multi_param_type_classes.html) express constraints on several types. Our question concerns what the result of a joint operation can promise to the next independently authored caller.

### Two joint ventures called cmp

One depot routes heavy parcels. Another routes bulky ones. Neither author should have to consult a registry before calling a comparison `cmp`. Suppose the two authors agree on the operand types, labels, access, result and effects. Can a client still tell their operations apart?

Take [two parcels](https://github.com/e-wrks/cod-lang/blob/v0.7.1/design/ModuleWorlds.md#two-orders-for-the-same-parcels). Parcel a weighs 12 and occupies 3 units of space. Parcel b weighs 8 and occupies 5. With ascending comparisons, the client should get two different answers.

```cod
using "./shipping.cod" { ByWeight, ByVolume }

val heavy <- ByWeight::cmp(a,b)
val bulky <- ByVolume::cmp(a,b)
```

The required results are `GT` and `LT`. Under the [operation identity rule](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Calls.md#knowhow-operation-identity-and-calls) each head declares its own operation family. A client can select them under short names such as `compareWeight` and `compareVolume`. Opening both as `cmp` asks for conflicting bindings. Which overload is most specific within a family matters only after the caller has identified the family.

The [two regular booters](https://github.com/e-wrks/cod-seed/tree/4742652971ef42455ca580e09a8a5e7074334c13/workloads/level-2/declaration-identities) accepted both declaration orders and both implementation orders. The qualified and aliased calls gave `GT` and `LT`, then `LT` and `GT` when the arguments were reversed. A free `cmp` in the client returned `EQ` without changing either answer. Selecting both operations under the short name `cmp` failed at the selection, even in a client that called neither. The [earlier compiler](https://github.com/e-wrks/cod-effects/issues/27#issuecomment-7892402356) had rejected the second declaration in the supplier.

What if the freight office wants to share the weight comparison itself?

```cod
knowhow FreightOrder[T] {
    using ByWeight[T]::cmp
    proc surcharge(x:const T in O) -> UInt64 ∀[const owner O]
}
```

In the [joint selection test](https://github.com/e-wrks/cod-seed/tree/5379b9535a3e2a4e34a5b4a5330bd3a1d5086c18/workloads/level-2/declaration-identities), the supplier published `FreightOrder { cmp }`. Selecting both routes under the short name `cmp` succeeded. The clients got `GT` for a against b and `LT` on reversal, including through renamed re-exports. Adding `ByVolume { cmp }` caused a conflict. Removing the weight implementation left the shared requirement unsatisfied even though the volume implementation had the same signature.

Does the shared comparison entitle a freight helper to weigh a parcel? Give ByWeight a second operation, `weigh`, that reads mass. Make `surcharge` read volume. The caller selects both heads and asks for `charge(a)`.

```cod
proc charge(x:const T in O) -> UInt64 ∀[T, FreightOrder[T], const owner O] {
    return ByWeight::weigh(x)
}
```

For the head above the answer is no. The constraint in this helper must justify its body for T. The client’s knowledge that this particular parcel can be weighed cannot fill that gap. Keep the helper unchanged and add a [mandatory prerequisite](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Calls.md#head-prerequisites-and-implementation-environments) to the declaration.

```cod
export knowhow FreightOrder[T] ∀[ByWeight[T]] {
    using ByWeight[T]::cmp
    export proc surcharge(x:const T in O) -> UInt64 ∀[const owner O]
}
export FreightOrder { cmp }
```

| What FreightOrder declares | Can the client select `FreightOrder::cmp`? | Can the helper call `ByWeight::weigh`? |
| --- | --- | --- |
| The published reference alone | Yes | No |
| The prerequisite alone | No | Yes |
| Both | Yes | Yes |

[Both regular CoD booters](https://github.com/e-wrks/cod-lang/issues/84#issuecomment-7903430114) rejected the first helper application for missing `ByWeight::weigh`. With the prerequisite, charge returned 12 and surcharge returned 3. Requiring both heads explicitly on the helper gave the same pair in either order. The prerequisite alone adds no selector. Even with both declarations, `FreightOrder::weigh` fails.

[The family diagnostic](https://github.com/e-wrks/cod-lang/issues/84#issuecomment-7908442017) identifies the weight comparison by the same UUID through either path. The independently declared volume comparison has its own UUID. To justify a call we must also know how that declaration is available in this module and which implementation the requirements establish. A UUID alone answers neither question.

Both a cap and a knowhow can deliberately share a member through `using`. A cap shares an effect symbol, whose identity determines which installation can answer a request. A knowhow shares an operation family, whose identity determines which joint operation the caller means. [Effectful Lambda](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#can-substitution-change-a-comparison) shows what happens when a rewrite confuses two independent operations with the same name. It changed 54 of 81 results.

## A joint venture with a return customer

An integrator can make a scan comparable with a manifest entry. What can the client do with the answer? In this case, inspect a Boolean. A parser library makes a more ambitious offer. Give it two readers and it will give you a reader you may bring back tomorrow, with a third reader the library author has never seen.

```cod
action first = p <|> q
action done = first <|> r
```

**OsOP.** Who supplies the joint behavior of `p` and `q`? A selected implementation of `Alternative[TextParser]` can do so without either receiver declaring the other as a partner.

**COP.** What might invoking the result ask of its caller? Suppose `first` can read input, reject and trace. The next author must be able to account for those symbols even if today’s reader is silent. Merely assembling the two choices need never read a token.

For the second line, the client still needs evidence for `Alternative[TextParser]`. Hide that evidence and the author loses a line of code. Leave it intact but omit a required trace installation and the client can assemble the choice yet fail the check at invocation.

### Foreground operation, latent effects

Follow the active thread of execution through the first line. In the foreground, the chosen `knowhow` implementation runs the joint operation that builds `first`. In the background, the result’s `cap` bounds its latent effects. A reader may eventually trace a token. No tracing has to take place while these two readers become partners.

Now call `done()`. If a reader traces, that call to the current handler becomes part of the foreground computation. If the first reader succeeds silently, the whole choice can finish without tracing once. The public capability is the same in both runs.

“Background” describes potential. There is no waiting worker, captured handler or scheduled invocation. The operator can also have immediate effects of its own. [Effectful Lambda](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#one-action-two-questions) follows the same distinction through a second application.

<a id="two-readings-of-cop"></a>

### Will the Real COP Please Stand Up?

In the object-capability tradition, a capability conveys authority. An object reference can designate the very object on which its holder is authorized to perform operations. [Watson and colleagues](https://www.usenix.org/legacy/events/sec10/tech/full_papers/Watson.pdf#page=16) use *capability-oriented programming* in this tradition.

We briefly considered asking the incumbents to rename their field **Grant-Oriented Programming**. We lack the authority.

We do, however, have the `knowhow`.

Our opening bid was bold.

> **Keep the authority. We’ll take the acronym.**

Then we remembered which language we were designing.

**Why steal an acronym when you can overload it?**

| COP | Dispatch on the question | Evidence needed in this example |
| --- | --- | --- |
| Traditional COP | *May I?* | An actual owner, sufficient authority, permitted access and a live loan |
| COP in this paper | *What might we need?* | A declared set of effect symbols and coverage of the outstanding requirements at use |

A program can know exactly how to compose two receivers while holding only readonly access to their owner. It cannot allocate the composite there. Conversely, allocation authority cannot establish an implementation of the operation.

In the [CoD glossary](https://github.com/e-wrks/cod-lang/blob/v0.7.1/docs/Glossary.md#capability), a **cap** is a nominal declaration that establishes an incoming environment ceiling for actions under it. Its **capability** is the set of effect symbols those actions may require at invocation. Distinct caps can have identical capabilities. A cap has no instances. A `knowhow` can take cap parameters as well as ordinary type parameters. Its selected implementation supplies evidence for the joint operation. Declaring a cap alone supplies no such evidence, grants no allocation authority and installs no handler.

> **Same acronym. Different arguments. Perfectly legal overloading.**

## One binding, seen from both sides

Return to [the second line](#a-joint-venture-with-a-return-customer). Once we can do something together, *can we do it again?*

[Effectful Lambda starts with the calls](https://github.com/e-wrks/cod-effects/blob/ead65ed/papers/EffectfulLambda.md#one-action-two-questions). It asks which observations a replacement for `first` must preserve. We start at the very same occurrence of `first` in the second line. What guarantee lets the client compose it with r?

The two questions constrain each other. A candidate replacement that runs identically in isolation can leave the second line ill-typed. A replacement that passes every type check can still enter r when the protocol requires it to stop. We will keep the first problem visible through a generic helper and [demonstrate the second](#when-the-right-type-makes-the-wrong-call) with an input of two characters.

The same action can participate in both checks without carrying two runtime payloads. Construction can have effects of its own. Each invocation can deliver a further action whose public capability bounds what the next invocation may ask for.

## What should ordinary sequencing promise?

Consider the [shipment client before the library migration](../applications/monad/shipping.cod).

```cod
action book:[Quote -> BookingOutcome] from (@print) in O = limit
action workflow = request >>= book >>= report
```

The [released library](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/libraries/Monad.md#capabilities-for-composition) publishes `Monad::(>>=)` as `(>>=)` and supplies `Monad[Ordinary]`. Ordinary has an empty ceiling. The shipment above admits output. For that workflow, select a common cap that admits the request and establish sequencing under it. Merely erasing `from (@print)` cannot justify the migration.

The ordinary implementation is a library choice. A [`defaults via` declaration](https://github.com/e-wrks/cod-effects/blob/965443c3fb315b063ffae391565b3bc8f30d1c6a/papers/EffectfulLambda.md#which-demands-may-change) makes a different promise. It supplies a fallback body through a prerequisite. For example, a library can use comparison to implement equality when no ordinary equality applies. Calling `request >>= book` tells us neither that the library used such a declaration nor that the result supports parser choice.

Prepare the operands once in written order. Construction produces a ready action which the second bind can immediately use. On invocation the [ordinary implementation](https://github.com/e-wrks/cod-seed/blob/b35c87ba53500bf78a328e79782f1045bb2a2718/booter/library/monad/__modu__.cod#L10-L37) invokes the producer once. It passes a successfully received result to the continuation and skips the continuation on departure. The public result keeps the cap and receiver owner and admits the union of the checked departures.

There is a further distinction. The [ordinary reference case](https://github.com/e-wrks/cod-seed/blob/d62c26390523230d66e8c246ed2386b2e9f079d3/booter/library/monad/__modu__.cod#L13-L39) lends an existing target. A [reader returning a fresh record](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#what-must-the-next-continuation-accept) needs new lexical slots on every invocation. One participant fills them, another borrows them, and the slots live within that invocation of the joint venture. Under the [invocation contract](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/libraries/Monad.md#invocation-contracts-under-composition), the very same implementation must also let the next participant take the score by value. A provider limited to scalars would leave the first handoff without a partner.

In [two successive choices](examples/DeferredChoices.md), the first participant selects a pricing policy that is itself a composition. The caller can stop there and enlist the selected policy in a new joint venture. A later change of market then affects only the client that asks for the selection again.

Which thing is the monad? In the usual [mathematical reading of Haskell bind](https://www.haskell.org/onlinereport/haskell2010/haskellch6.html#x13-1330006.3.6), M denotes a computation family indexed by result type. A ready action plays the role of M A. A unary effectful action plays the role of the continuation from A to M B. The latter receives its argument **when invoked**. The comparison below omits effects and owners. P stands for the actual formal of the CoD continuation.

```text
ordinary   M A       × (A → M B)       → M B
CoD        [→ A]     × [P → B]         → [→ B]     provided A can supply P
```

Who chooses P? The continuation brings its own terms. In `∃[arg P, A -> P]`, the caller supplies the continuation and the compiler checks the handoff. Two participants can each produce 42 from the same loan of 41. [Only one changes the original counter](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#what-did-the-two-increments-change). The joint venture has to preserve which participant signed up and how it accepts the argument.

There is a useful trap here. If the CoD continuation actually **returns another action** as B, the outer computation delivers that action. Running it takes another step. The same client writes `join(select)` in `filing_for_quote`. A revision that flattens this automatically changes a real program.

An ordinary continuation can participate in the protocol without being a ready computation. A Boolean predicate alone supplies no lifting rule at every result type. The library must specify the unit and the intended observations for its laws. In particular, a fresh allocation can fail after an observable effect. The [companion argument](https://github.com/e-wrks/cod-effects/blob/ead65ed/papers/EffectfulLambda.md#which-bind-has-the-monad-laws) tests two obligations of a proposed substitution. A caller should still be able to compose the result, and the resulting execution must preserve the relevant observations. Naming a knowhow cannot prove the laws.

What if a parser program also needs a constant result? [Importing parser operations](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/libraries/Monad.md#capabilities-for-composition) leaves ordinary `pure` unchanged. A parser author must still establish a parser presentation. The literal 7 gives no evidence for choosing between the two policies.

## False, twice

In the original comparison, the two policies deliberately shared an operator spelling. The fragment below uses that historical notation. Prepare three actions. Each records its number and returns a Boolean. Give them the same owner, invocation requirements and failure ceiling in both readings.

| Action | Marker | Normal result |
| --- | ---: | --- |
| p | 10 | false |
| q | 20 | false |
| r | 30 | true |

```cod
action first = p <|> q
action done = first <|> r
```

As predicates, these computations ask whether any test succeeds. The answer is true after visits 10, 20, 30. As parsers, p succeeds without consuming input and returns the semantic value false. The answer is false after visit 10. Only a retryable rejection could justify trying q. In the [companion CoD control](https://github.com/e-wrks/cod-effects/blob/ead65ed/papers/EffectfulLambda.md#can-the-call-signature-choose-a-policy), the last two observations use the same stored operands under two explicit operations.

A caller can lose the intended operation at either application.

1. **Choose from the invocation contract alone.** A deterministic selector given identical contracts has identical inputs in these two programs. It must make the same choice in both. Even observing the first normal return gives it false and marker 10 both times. One program must be wrong.
2. **Remember the distinction only for the leaves.** The first application can now select correctly. But the second application sees a result of the first. If that result promises only invocation, the selector may lack the proof it just used. The failure has moved one operator to the right.

Both failures appeared in the [earlier comparison](https://github.com/e-wrks/cod-effects/issues/27#issuecomment-7763312822). A broad Boolean fallback retried a successful parse. The positive predicate instance worked for the first pair but failed on the second composition in all three host variants. The [released migration](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/libraries/Monad.md#migration-from-v060) writes the predicate chain as `either(either(p, q), r)` and keeps `<|>` for choice under Alternative.

A third error survives correct selection. In [one private CoD program](https://github.com/e-wrks/cod-seed/blob/15c7a1d9aa56c7bc814dffb3226cdfa423915c3d/workloads/level-3/boolean-retry/Common.cod#L40-L62) the same receiver returned false as a predicate and as a parser. Ordinary `either` entered the second test. Parser choice stopped. Now reuse that prepared choice after a token reader misses. At 15c7a1d the parser entered the fallback after either a successful false or a successful true. The library had [mistaken the previous reader’s rejection for the outcome of this call](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#whose-outcome-did-choice-observe).

[Correcting choice](https://github.com/e-wrks/cod-seed/tree/579ebbdb93eb4bb13dccd51eb993d763e2814bfa/workloads/level-3/boolean-retry/after-miss#why-the-boundary-matters) required no change to the participating objects. The enclosing operation gave each child its own starting outcome. After that correction, [two executions of a bind](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7829056660) agreed even on the visits and still differed on the next diagnostic. The caller can observe what the whole operation remembers about earlier participants.

In the [earlier consumption-sensitive bind](https://github.com/e-wrks/cod-seed/tree/7944c95e36458366d87329c3fd28a293fd51332b/workloads/level-3/boolean-retry/advance#two-points-of-entry), the operation first recorded whether the preceding reader had consumed input. It then gave the next participant a fresh outcome. Reversing those steps allowed a retry when a later failure should have committed. A pure conversion could have no knowledge of that commitment. The [joint venture](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#whose-outcome-did-choice-observe) had to preserve it. Under the [current parser protocol](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/libraries/Monad.md#parser-choice-and-sequencing) ordinary rejection restores the entry checkpoint even after input was consumed. A cut can commit the enclosing arm.

## A rule for the second operator

Write `x : C[T]` to say that a binding has evidence for operation family C at normal result T. This is paper notation. In particular it does not put a knowhow application in a CoD storage slot. Assume the operands also satisfy the operation's actual owner, access, invocation and lifetime requirements.

```text
p : Parser[T]    q : Parser[T]             p : Predicate    q : Predicate
──────────────────────────────             ──────────────────────────────
      p <|> q : Parser[T]                        p <|> q : Predicate
```

These are closure rules for the comparison model. In [CoD](#which-choice-survives-a-result-change) the right column uses `either(p, q)`. In each column, induction on a finite binary tree establishes the operation evidence at every successfully constructed node. A leaf supplies the premise. Each internal node can use the claims for its two children and supplies the same claim to its parent. No application overload for a particular pair of leaf types occurs in this argument. This induction establishes the availability of the next choice. Establishing that its invocation respects the protocol is a further proof obligation.

A separate argument would be needed for associativity. In the [earlier consumption-sensitive grouping experiment](https://github.com/e-wrks/cod-seed/tree/b27eb80/workloads/level-3/capability-selection#separate-executable-prototype), p tries `ab` followed by `!` and rewinds on failure, q expects `m` and r expects `a` followed by `r`. On input `ab`, `(p <|> q) <|> r` reports `r` at byte 1 and `p <|> (q <|> r)` reports `!` at byte 2. Both parsers finish at cursor 1. A well-typed tree can have observable parentheses.

### What a binding commits to

What can we tell about two readers before we know how to call either one?

```cod
Parsing::action frameLength = make InlineFrame(limit) in g
Parsing::action payload = make Body(false) in g
action countedFrame = frameLength >>= payload
```

Read the first line as “declare frameLength under Parsing.” The left margin shows a common promise about effects. The flow of data reveals two different jobs. One takes no arguments and delivers a length. The other needs that length to know how many bytes to take. In the [cap-qualified declaration](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Calls.md#asserting-and-forwarding-a-cap), the author chooses the cap and each receiver determines its own invocation.

Suppose Parsing includes the rejection symbol and has a single implementation of `Monad[Parsing]`. Hide that implementation. The two bindings can stand. The third line loses its justification. Restore the implementation and remove the rejection handler from the eventual run. The author can assemble the grammar again, but calling it with an uncovered rejection requirement fails checking. **OsOP explains what we can build together. COP tells the next caller what to have ready.**

The name frameLength is local. In `Parsing::@reject`, the same qualifier tells us where to look up a member symbol. Declaring an action under Parsing adds no member and installs no handler.

What travels across a module boundary? Suppose a library declares a Parser head with Monad and Alternative prerequisites. Under the [binding rules](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Calls.md#asserting-and-forwarding-a-cap), a public result written `with TextParser` can leave the client to establish the required operations. A result promising `with Parser[TextParser]` additionally publishes the selected Parser evidence and its mandatory prerequisites, subject to visibility. Transparent forwarding must preserve the evidence the client already has.

* **Ordinary action.** A receiver presented under Ordinary can use `Monad[Ordinary]` when that implementation is available. A unary action can serve as a continuation. A ready Boolean action needs a further basis for predicate choice. Successful sequencing alone cannot establish what false means.
* **Specialized action.** A factory promising a parser of T can choose among several concrete parser receivers at run time. Every normal delivery must support that promise. Inferring `action selected = select_rule(config)` retains it, even when the client also writes an invocation signature.
* **Replacement.** Each permitted rebind checks the same promise. A selected parser can be replaced by another compatible parser. A predicate with the same call signature fails that check. Earlier compositions retain the selection they prepared.
* **Generic use.** The declaration `cap M` binds a cap parameter. A generic bind can change the result type while preserving M. A caller with `Alternative[M]` evidence can then use choice on the result. A caller supplying only ordinary sequencing can still compose Boolean results with `either`. A library that deliberately needs to change the interpretation should expose that conversion. A receiver supporting both readings needs an unambiguous presentation for this call.

Treating a missing parser promise as evidence for predicate retry would change the preceding trace. Compare an interface that deliberately offers ordinary sequencing alone with one that promises parser choice and then loses the evidence in forwarding. In the first case the later choice lacks a premise. In the second the implementation has broken its public guarantee. Adding an unrelated import must not silently reinterpret all existing Boolean actions. Count the import and call edits needed to make Boolean retry explicit.

The division of labor is useful. Code can use a fixed composition policy while the actual receiver varies. CoD's [prepared dispatch](https://github.com/e-wrks/cod-lang/blob/v0.4.0/design/AheadOfTimeExecutionPreparation.md#concrete-type-evidence-in-abstract-values) can carry concrete evidence where operations need it. A module interpretation still determines which implementations are available. A runtime discriminator alone cannot license a previously unproved use of a public result.

## Keeping a promise in a small model

The [companion program](examples/OsOP.hs) uses Haskell to test the rule for the second operator. It gives a gate and a token reader the **same underlying `IO Bool` computation**. A type parameter k records the policy at the boundary. The result of the model operator keeps k and the normal result a. Its type drops both input receiver types.

```haskell
newtype Action k a = Action { body :: ReaderT (IORef Int) IO a }
    deriving (Functor, Applicative, Monad)

class Presents r k a | r -> k a where
    present :: r -> Action k a

instance Presents (Action k a) k a where
    present = id

(<|>) :: (Presents l k a, Presents r k a, Policy k a)
      => l -> r -> Action k a
l <|> r = choose (present l) (present r)
```

The two input types can differ. The shared variables k and a require agreement on policy and result. The instance for `Action k a` is the line that earns its keep at the **second** operator. A gate can now follow a pair of gates. Two previously constructed results can occupy the two operand positions. The client adds no pair-specific instances.

The [functional dependency](https://downloads.haskell.org/ghc/9.10.3/docs/users_guide/exts/functional_dependencies.html) fixes one presentation per receiver type in this model. Multiple presentations of the same underlying computation use separate wrappers. This is a convenient restriction for the test. It does not prescribe CoD syntax, a global uniqueness rule for knowhows or a runtime dictionary layout.

### Can a general helper keep a more specific promise?

One caller sees only the ordinary sequencing operations.

```haskell
twice :: Monad m => m a -> (a -> m b) -> (b -> m c) -> m c
twice p k h = p >>= k >>= h
```

With m fixed to `Action Parser`, the result still belongs to `Action Parser`. With m fixed to `Action Predicate`, it stays in that family. The helper never asks for choice. Its caller can choose again because the type of the result retains m. Replacing m in the result by an ordinary computation with the same answer would lose that guarantee.

The ordinary case uses `Action Ordinary`. All three families share the same sequencing implementation. Each invocation supplies one fresh cursor through `ReaderT`. The gate and token use `liftIO` to run the same leaf. The types admit parser choice at every result type and predicate choice at Boolean alone.

Haskell quantifies over the type constructor `m`. In CoD’s [library contract](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/libraries/Monad.md#capabilities-for-composition), `cap M` ranges over nominal caps. The method of `Monad[M]` binds the result types. Both inputs and the resulting action stay under M. A later choice needs its own evidence.

Run from the repository root with GHC 9.10.3.

```sh
runghc -Wall -Werror papers/examples/OsOP.hs
```

| Observation | Result | Visits |
| --- | --- | --- |
| Ordinary bind followed by negation | true | 10, 20 |
| `(p <\|> q) <\|> r` as gates | true | 10, 20, 30 |
| Same expression as tokens | false | 10 |
| Retryable rejection followed by the token pair | false | 40, 10 |
| `(p <\|> q) <\|> (q <\|> r)` as gates | true | 10, 20, 20, 30 |
| Same pair of pairs as tokens | false | 10 |
| Gate pair through `twice` with two units, then choice | true | 10, 20, 30 |
| Token pair through the same helper, then choice | false | 10 |
| Map the token pair to an integer, then choose with 7 | 0 | 10 |

For a negative control, append one extra line to the body of `main`, substituting each expression below for `EXPR` in turn.

```haskell
    invoke (EXPR) >> pure ()
```

* `gates <|> Token c`, `tokens <|> Gate c` and `Gate a <|> Token c` failed at the disagreement between policies.
* `invoke gates <|> Gate c` and `a <|> c` lacked a presentation of bare `IO Bool`. An ordinary computation with a perfectly good bind did not thereby acquire a choice policy.
* `start <|> start` lacked predicate or parser choice for `Action Ordinary Bool`. The mapped parser retained its policy, but `mapped <|> Token c` failed because the new result is an integer.
* `(fromEnum <$> gates) <|> (fromEnum <$> gates)` failed because the two integer results no longer support predicate choice. Retaining the family through a transformation does not grant every operation at the new type.

The first nine checks exercise normal completion and retryable rejection. The representation permits explicit rewrapping. These observations concern the tested calls and the evidence the type checker can recover. The next six checks distinguish retry at the entry checkpoint from retry at the failed cursor.

### When the right type makes the wrong call

Keep `twice` and its type unchanged. On `ab`, read `a`, then expect `r`. The fallback expects `a`. The [companion reference](https://github.com/e-wrks/cod-effects/blob/ead65ed/papers/examples/CommittedBind.hs) uses Megaparsec. Here the tiny model uses a mutable cursor and an exception to represent rejection. All the following computations have type `Action Parser Char`. Record every call as its marker and entry offset. The log survives rollback.

| Input | Boundary | Answer | Cursor | Visits |
| --- | --- | --- | ---: | --- |
| `ar` | Default choice | `r` | 2 | (10,0), (20,1) |
| `bb` | Default choice | Failure | 0 | (10,0), (30,0) |
| `ab` | Historical consumption rule | Failure | 1 | (10,0), (20,1) |
| `ab` | Retry without restoration | Failure | 1 | (10,0), (20,1), **(30,1)** |
| `ab` | Default choice | `a` | 1 | (10,0), (20,1), (30,0) |
| `ax` | Default choice, require z after the fallback a | Failure | 0 | (10,0), (20,1), (30,0), (40,1) |

All three computations on `ab` preserve the family through both binds. The last one enters the fallback at 0 and reads the expected a. The other two leave the same cursor after failure, yet one has made an extra call. In the final test the right arm itself consumes before rejecting. The caller gets its original cursor back even after the last arm. The [Megaparsec comparison](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#the-family-survives-does-commitment) needs `try` on the left to obtain the successful retry.

The [choice rule](https://github.com/e-wrks/cod-lang/blob/0d5c019547da692303443c3df606b473fae533f3/spec/libraries/Parser.md#backtracking-at-choice) belongs to the operation. The tiny model restores just its cursor. A real parser must also restore the visible grammar and publication state, keep error evidence and respect checked departures and cleanup.

Even the visits can agree while the next caller sees a difference. On input `z`, let two parsers expect `x` and `w`, then let a third succeed with zero. Require `y` after the choice. In a [private CoD comparison](https://github.com/e-wrks/cod-seed/tree/cc0b75692084bdeae59f0f1b138e40faa5c742b5/workloads/level-3/choice-exits#the-next-token), all three parsers ran once and the cursor stayed at 0. Without a label the next failure expected `x`, `w` and `y`. An empty label around the last two parsers hid only `w`. Around the whole choice it hid both earlier expectations. The joint operation has to preserve which participant can still contribute a hint. The [inner label](https://github.com/e-wrks/cod-seed/blob/cc0b75692084bdeae59f0f1b138e40faa5c742b5/workloads/level-3/choice-exits/Label.inc#L7-L15) required rebuilding a pair on entry. These runs covered nonthrowing inputs. [Effectful Lambda](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#what-remains-to-do-after-a-successful-child) examines checked exits and the cost of retiring a participant too early.

## Which choice survives a result change?

The [indexed host experiment](https://github.com/e-wrks/cod-seed/tree/e7ba8814/workloads/level-3/action-contracts/index) gave each family a condition on results. Its `recover` needed both `Parser m` and `Admits m a`. Dropping the second premise left the type checker unable to justify the choice. Restricting the parser class to families admitting every result lets the client assume Parser alone. The cost of keeping a Boolean-only instance of the same operation then shows up in the declaration of Parser itself.

The [CoD contract](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/libraries/Monad.md#capabilities-for-composition) puts the universal quantifier on the method of `Alternative[M]`. Choose any A in the signature's domain. Choosing between two compatible ready actions under M that yield A must produce a ready action under M that also yields A. At the next use A can be different. This is the aspect of [Haskell's Alternative](https://downloads.haskell.org/~ghc/9.14.1.20260916/docs/libraries/base-4.22.1.0/Control-Applicative.html) under test. We defer its Applicative hierarchy and a generic empty operation.

```cod
action approved = either(customer, supervisor)
action eligible = both(item, approved)

action parsed = p <|> q
action number = to_number <$> parsed
action answer = number <|> default_number
```

The first pair uses ordinary Boolean combinators. The second group assumes two compatible parsers yielding Boolean and a fallback parser yielding an integer. Let p successfully read false and let the mapper produce zero. Neither choice should retry. The counterexample to keep is a selector that mistakes this false for rejection. A parser can also fail after consuming input, which has no counterpart in the Boolean decision alone.

The Boolean edit changed one import and one call. The 31 shipment outputs matched, but that entry never asks for approval. In [the separate test](https://github.com/e-wrks/cod-seed/tree/15c7a1d9aa56c7bc814dffb3226cdfa423915c3d/workloads/level-3/boolean-retry#observations) a saved rule consulted team 3 even after the desk selected team 9. Both teams read the current duty. Looking up the replacement on the second call changed 16 of 64 traces while preserving every answer. This is why the comparison records who participated.

The private parser client supports [two changes of result](https://github.com/e-wrks/cod-seed/blob/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind/Reader.cod#L93-L109) through one imported `twice` followed by choice. Neither a separate Predicate head nor a type-level result admission test is needed in that client.

## Which participant knows the environment?

The author of a tracing reader has never met the author of bind. Who should be able to admit the reader?

Assume the module declares a private free symbol `@input_rule`. The following [cap declarations](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Source.md#cap-declarations-and-binders) put the rejection destination and the tracing procedure in separate caps.

```cod
export cap Parsing {
    using @input_rule,
    export here @reject() -> ⊥,
}
export cap Tracing { export proc @trace(offset:UInt64) }
export cap TextParser extends Parsing, Tracing {}
export cap Replay {
    using @input_rule,
    using Parsing::@reject,
    using Tracing::@trace,
}
export cap Ordinary;
```

Which parts of the environment can a client provide directly? The [public member table](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Modules.md#selecting-cap-members) of TextParser exposes rejection and tracing. The module supplies its private input binding around a callback. All three identities still count at invocation. This lets a library control the lifetime of a borrowed input without making its internal binding part of the client's vocabulary.

Give TextParser implementations of `Monad[TextParser]`, `Alternative[TextParser]` and `Parser[TextParser]`. Which implementation gets to say whether a new action can use trace? Under [the cap declaration rules](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Calls.md#cap-declarations-and-parameters), none of them. They all work with the same ceiling. Switching the body of attempt or adding an unrelated implementation leaves admission alone. We keep the [implementation-level alternative](https://github.com/e-wrks/cod-effects/blob/3a216d650ad85b4903732c9e2be8f623d2ae66b0/papers/OsOP.md#which-participant-knows-the-environment) as the historical comparison.

### Same effects, different joint operations

For a second experiment remove the direct implementations. Suppose Parsing supplies the sole applicable implementation of `Alternative` and its prerequisites. TextParser can inherit it through `extends`. Replay uses every one of the same symbols. It still needs its own evidence for choice. With a default selection such as `default { Parsing { @reject }, TextParser {..} }`, both paths bring in the same rejection destination. Opening a short name changes neither the available implementations nor the active handler.

The inherited choice must take TextParser actions and return a TextParser action. A parent that handles input and rejection has yet to cover tracing. The [invocation test](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#which-installation-reaches-an-inherited-action) observes that remaining obligation at the point of use.

Suppose two parents inherit the same implementation. Our [selection rule](https://github.com/e-wrks/cod-lang/blob/1fec4812edf6df01536b18d0313f18aeca6809c5/spec/Calls.md#inheriting-knowhow-implementations-through-caps) counts it once under the same substitution. A descendant can specialize an ancestor’s implementation. Give each incomparable parent its own choice and the child must resolve the conflict, for instance by supplying its own. Reversing the parents cannot settle which reader runs.

### The cost of a wider ceiling

How far can we test the distinction without a parser? In a [private comparison](https://github.com/e-wrks/cod-seed/tree/4ed6c8999bf6a4f5c10a48b75309d996c349aab2/workloads/level-3/cap-admission#two-checks), the same constant receiver qualified for both Ordinary and Pricing. It returned 115 in either role. A call through the Pricing formal still required the published factor. A call through Ordinary ran before any factor was installed. Two caps with equal ceilings also remained distinct at a field and a formal. The [sample and bill](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#when-is-a-symbol-required) test the cost of promising that interface. Which joint operations it supports remains a further question.

What happens when both participants pass through one helper? In the [forwarding trial](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#can-the-same-helper-return-either-computation), each call retained the cap of its argument. The charge procedure accepted a returned Retail quote. Passing the returned selection to the Pricing bill still failed even though the two caps allowed exactly the same symbols. Sharing the implementation of keep gives a client no grounds to exchange the two roles. At [a single selector call](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#which-arguments-have-to-agree), a repeated cap parameter makes agreement a condition of the joint operation. The caller can still observe which participant the policy chose.

Now hold the invocation fixed and change the cap. Suppose f is a receiver with one call method. It takes no arguments, returns false and has no incoming requirements. Present that same receiver twice under different caps.

```cod
TextParser::action p = f
Ordinary::action q = f
action parsed = p <|> fallback
action tested = either(q, alternative)
```

With the requisite evidence and supplies, invoke each result. The parser succeeds on false and leaves fallback alone. The ordinary Boolean test enters alternative. Neither the receiver nor its call method had to join two nominal hierarchies. Matching an empty environment with both declarations could never choose between them. An already promised operation cannot silently change its meaning.

There is a price for leaving room for the tracing reader. A [client knowing only TextParser](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#when-is-a-symbol-required) must cover all three symbols at invocation, even for f. It can discharge a use locally. Constructing or storing an action alone does not invoke it. Ordinary operation bodies still infer their own needs under family-wide checking. A supply at the site of construction may have disappeared by the time the reader runs.

Now consider `knowhow Parser[cap M] ∀[Monad[M], Alternative[M]]`. A helper constrained only by Monad may sequence twice. The caller with Parser evidence can still choose at the intermediate or final result. Proofs of Monad and Alternative alone do not establish Parser. In the [released library](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/libraries/Monad.md#capabilities-for-composition), M is fixed across both binds and the result types belong to the method.

A [private CoD implementation](https://github.com/e-wrks/cod-seed/tree/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind) ran both binds through one imported generic `twice` with `Monad[M]` alone, including the result-changing case.

The [next caller](https://github.com/e-wrks/cod-seed/blob/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind/Reader.cod#L93-L109) put `twice` between two choices. Who could ask for choice? The caller had the evidence. A [helper](https://github.com/e-wrks/cod-seed/blob/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind/Choose.cod) that tried to choose with only Monad failed even when its caller could choose. Who remembered that a reader had consumed input? The [parser implementation](https://github.com/e-wrks/cod-seed/blob/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind/Boundary.inc#L17-L21) did. Only its binds entered `advance`. When the same helper sequenced ordinary actions, neither bind did. [Effectful Lambda](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#the-family-survives-does-commitment) follows the calls and the remaining adapter costs.

A receiver can also acquire a size method. How many extra choices does that give us? None. A new conformance matters only when it contributes to the operation at hand.

[Mandatory prerequisites](https://github.com/e-wrks/cod-lang/blob/1e811d2ec507596a1f96f0c30c42cb3f17128e0f/design/CapabilitySelection.md#selection-under-one-cap) can establish that a method requiring Parser is more specific than one requiring Monad. The [scanner comparison](https://github.com/e-wrks/cod-lang/blob/7656c5a508ddeff3bcbcbe76de97d26a646bd73d/design/CapabilitySelection.md#does-the-fallback-change-rank) illustrates why a fallback implementation gives no such guarantee. With serial numbers we can obtain seal equality by default. A scanner that knows how to compare seals directly need never disclose a serial number. Requiring equality alone therefore promises the caller no serial operation. In our parser example, a generic caller can rely on Monad because Parser explicitly requires it.

<a id="how-does-a-capability-reach-execution"></a>

## How does a joint operation reach execution?

A `knowhow` head states what the participants must be able to do. The selected implementation owns their joint behavior. What must survive compilation? The analogy with an OO method helps here. The compiler checks a particular implementation and prepares the operations a program can call. When a target is known, the call site itself can embody that decision. When several targets remain possible, the running image needs enough information to reach the right one.

We gave [two separately checked uses in one fused program](https://github.com/e-wrks/cod-lang/blob/dc74bcb/design/CapabilitySelection.md#which-operation-must-the-image-execute) the **same hidden receiver, locator and invocation entry**. One promised an operation that prefers the first operand, the other one that prefers the second. We gave `fresh` the result 43 and neither preference. The [private CoD program](https://github.com/e-wrks/cod-seed/tree/67d54f2/workloads/level-3/action-invocation-and-dispatch#which-implementation-runs) gave these results after forwarding, replacement and movement.

| Demand | First preference | Second preference |
| --- | ---: | ---: |
| Invoke the saved selection | 17 | 17 |
| Invoke the result of `prefer(saved, fresh)` | 17 | 43 |
| Invoke the result of `prefer(fresh, saved)` | 43 | 17 |

Which slot said “take the first”? The [observer](https://github.com/e-wrks/cod-seed/blob/67d54f2/workloads/level-3/action-invocation-and-dispatch/dispatch/observations.txt) saw locator 48 and tag 1 in every original slot. A fresh read of the replacement gave 31 on each side. Exchanging just the [two preference bodies](https://github.com/e-wrks/cod-seed/blob/67d54f2/workloads/level-3/action-invocation-and-dispatch/dispatch/prepare.sh#L11-L19) reversed the last two rows while leaving the first unchanged. A single demand combining the incompatible promises failed in both orders.

The distinction was in the [prepared calls](https://github.com/e-wrks/cod-lang/blob/e898577/spec/Calls.md#prepared-capability-operations). Each demand had enough evidence to specialize the operation. Its operands still needed invocation dispatch. The run used four 16-byte slots, a 40-byte image table and 23 regional requests totalling 328 bytes apart from the growth arrays. It needed no extra lookup for the choice of operation.

The [graph boundary](https://github.com/e-wrks/cod-lang/blob/2361ac9/spec/Regions.md#executable-identity-in-graph-nodes) matters. Lexical and regional graph nodes store executable identities as tags. A native entry can live in a register or stack slot outside the graph. A later image opening a saved graph must resolve its durable identities against compatible entries in its own type table. [Earlier reloads](https://github.com/e-wrks/cod-seed/tree/28ee9ae/workloads/level-3/fused-action-evidence#direct-tags-and-durable-interpretation) distinguish nominal selections across reordered builds. They leave open whether two different operation promises on the same invocation need distinct stored identities.

[The stronger reload case](https://github.com/e-wrks/cod-seed/blob/67d54f2/workloads/level-3/action-invocation-and-dispatch/dispatch/Durable.cod#L16) stopped at construction at 16:24, before publication. A decisive test would give an independent reader both preferences after reload and ask it to compose again. Vary the [owners supplied on each invocation](https://github.com/e-wrks/cod-effects/blob/54cd925/papers/EffectfulLambda.md#which-owners-belong-to-an-invocation) independently. The venture can outlive a particular input loan.

A [private bind](https://github.com/e-wrks/cod-seed/blob/d23483376451b60abf0fc1d8a7ef1f222ab74376/workloads/level-3/action-intermediate/Forward.cod#L18-L37) under Ordinary passed an entire Pricing action to a participant and received it back. The caller could invoke the returned action under its own factor. Could the caller now use another bind? A [further step](https://github.com/e-wrks/cod-seed/blob/d23483376451b60abf0fc1d8a7ef1f222ab74376/workloads/level-3/action-intermediate/cases.py#L98-L105) adding one to the price needed a Monad implementation for Pricing. With that implementation in scope it gave 1151. The [distinction between invoking and composing](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7831584188) survived the first joint venture. The caller needed the operation evidence of the action it received. The experiment used nominal markers and left enforcement of the proposed cap ceiling open.

<a id="what-would-decide-the-cod-design"></a>

## What survives in the regular compiler?

A [pricing plan](https://github.com/e-wrks/cod-seed/blob/b35c87ba53500bf78a328e79782f1045bb2a2718/workloads/level-2/cap-operations/Later.cod) isolates the caller’s obligation. Fee inherits the ordinary sequencing implementation. It also permits a request for a price adjustment. The first participant reads it and the second adds 100.

```cod
cap Fee extends Ordinary { val @fee:UInt64 }
Fee::functor readNote() -> UInt64 { return Fee::@fee }
data Body { extra:UInt64 }
const proc Body.(())(n:UInt64) -> UInt64 { return n + self.extra }
data Plan[owner G] { action read:[-> UInt64] with Fee in G }
```

The factory has no fee installed. It prepares the receivers in the grammar owner and stores the result under Fee.

```cod
Fee::action message = make Body in g { extra <- 100:UInt64 }
action note = readNote >>= message
plan = make Plan in g { read = note }
```

The factory returns the owner with the plan as its root. The next client invokes the same plan three times.

```cod
own region g:Grammar <- prepare();
effect Fee::@fee <- 3:UInt64
behave @print(g.plan.read());
{{ effect Fee::@fee <- 7:UInt64; behave @print(g.plan.read()) }};
behave @print(g.plan.read())
```

The answers were **103, 107, 103**. Capturing the first installation would give 103 on the second call. Keeping the nested one would give 107 on the third. [Removing the outer installation](https://github.com/e-wrks/cod-seed/blob/b35c87ba53500bf78a328e79782f1045bb2a2718/workloads/level-2/cap-operations/infix.py#L154-L196) left the last call uncovered even when the first participant returned a constant. The caller owes the published ceiling. A variant that only assembled the plan needed no supply.

The [generic helper](https://github.com/e-wrks/cod-seed/blob/b35c87ba53500bf78a328e79782f1045bb2a2718/workloads/level-3/bind-passability/Twice.cod) gives the operation another test. Its declaration requires `Monad[M]`. M belongs to the helper. Each use of `>>=` instantiates the operation’s result parameters afresh. The first must deliver A to k’s formal P and the second must deliver B to h’s formal Q.

```cod
export proc twice(
    action x:[-> A] with M throwing X in G,
    ∃[arg P, A -> P] action k:[P -> B] with M throwing Y in G,
    ∃[arg Q, B -> Q] action h:[Q -> C] with M throwing Z in G)
    -> action[-> C] with M throwing X | Y | Z in G
    ∀[cap M, view A, view B, view C, X, Y, Z, Monad[M], owner G] {
    return (x >>= k) >>= h
}
```

In the [mixed case](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#what-must-the-next-continuation-accept), k borrows a fresh Hit and h takes a UInt64 by value. Change the common cap to Fee and let h add the live adjustment after scaling. The [three calls](https://github.com/e-wrks/cod-seed/blob/b35c87ba53500bf78a328e79782f1045bb2a2718/workloads/level-2/cap-operations/infix.py#L221-L252) gave 1153, 757 and 753. Both the prepared receiver’s state and the installed fee matter. Keeping the final receiver silent about the fee gave 1150, 750 and 750 and still required coverage. Replacing only h’s cap with a different cap that adds no symbols failed even with the result unused.

What about another operation on the result? The [regular grammar](https://github.com/e-wrks/cod-seed/blob/b35c87ba53500bf78a328e79782f1045bb2a2718/workloads/level-3/parser-authoring/Crossing.cod) uses an exported Parsing cap with a private context and a public rejection destination. Its local Trace cap extends Parsing. The author writes `action step = start >>= finish` followed by `action rule = step <|> fallback`. The parser library supplies [both implementations](https://github.com/e-wrks/cod-seed/blob/b35c87ba53500bf78a328e79782f1045bb2a2718/booter/library/pcl/Rules.cod). The [observed entries](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#can-an-outer-choice-see-a-cut-inside-bind) distinguish success with false, committed rejection and retry. This caller tests a bind followed by choice. The earlier private experiment tested a different sequence, two changes of result type followed by choice.

## Conclusion

**OsOP** locates the joint operation. Distinct heads can give the same parcels two different orderings. A head can explicitly reference one family without requiring the whole source head. A prerequisite can supply the stronger evidence without adding a name. Preserving that distinction lets a rewrite keep the intended operation even when the caller uses the same spelling for another one.

**COP** states what the next invocation may require. In the regular compiler a helper with only Monad evidence passed a view to one continuation and a value to the next while preserving the caller’s cap. The stored plan required coverage for the fee even when silent. An actual request reached the installation in force at invocation. A caller with Alternative evidence can also choose under the retained cap. Which child runs is a question for the selected implementation. Our typed model admitted an extra call that [the parser protocol](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#can-an-outer-choice-see-a-cut-inside-bind) would forbid.

These observations establish composition for the exercised callers. The compiler had access to the participating sources. A stronger experiment would keep a producer binary fixed, return either of two private parsers and let a separately compiled client map the result and choose again using only the published interface. The client must retain every promised operation and make exactly the permitted calls. A general proof of those behaviors remains open.

The *s* in OsOP gives us a joint venture. The *C* in COP tells us which effects to expect when it opens for business.
