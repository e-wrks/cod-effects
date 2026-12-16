# OsOP — COP Revisited

Object**s**-Oriented Programming

*What can these objects do together?*

> The plural of “I can” is “we can.”\
> That is a terrible inference rule.

Working paper · [Executable model](examples/OsOP.hs) · [Composition question](https://github.com/e-wrks/cod-effects/issues/27)

## Abstract

What must a typed composition operator promise so that its result can take part in the next composition? We propose that each CoD `action` binding declare or inherit a capability contract. The ordinary case gets sequencing from a library-defined `Monad`. Other operations can require evidence relating several independently authored participants. We call this view **Capability-Oriented Programming** and use the plural in **OsOP** to draw attention to the relationship.

Two actions can agree on every observable detail of one invocation and still require different choices about a second invocation. We give a counterexample, derive a condition for repeated choice, and test a small typed model. The model preserves both predicate retry and parser success across repeated choices without exposing the types of the leaves in the result. How CoD should express these guarantees across a public boundary, and how much of the existing library can acquire them by inference, remain open.

## The extra letter

Two objects walk into a method. Who owns it?

In CoD a third module can introduce them.

Suppose one author supplies a scan and another supplies a manifest entry. An integrating module knows when one matches the other. It can supply `CrossEq[ScannedSeal,ManifestSeal]`. That says something about **this pair**. Even perfect equality implementations for each type against itself would leave the cross-type question open. Conversely, the cross-type operation need not give either type a new member.

In the smaller [CoD example](https://github.com/e-wrks/cod-seed/blob/b27eb80/workloads/level-2/knowhow/seals/Seals.cod), one module declares both types and their equality. A [separate module](https://github.com/e-wrks/cod-seed/blob/b27eb80/workloads/level-2/knowhow/seals/Compare.cod) supplies ordering for the pair. It owns neither type.

The *s* in Object**s**-Oriented Programming is deliberately awkward. It puts a question into what used to be the most comfortable part of the name. Which objects, in which roles, under whose interpretation? The operands can be ordered. Knowing how to compare a scan to an entry need not establish the reverse comparison.

There is ample precedent. [Common Lisp generic functions](https://www.lispworks.com/documentation/HyperSpec/Body/07_f.htm) organize methods around an operation. [Julia](https://docs.julialang.org/en/v1/manual/methods/) selects methods using multiple argument types. [Multi-parameter type classes](https://downloads.haskell.org/ghc/latest/docs/users_guide/exts/multi_param_type_classes.html) express constraints on several types. Our question concerns what the result of a joint operation can promise to the next independently authored caller.

### Two readings of COP

In the object-capability tradition, a capability conveys authority. An object reference can designate the very object on which its holder is authorized to perform operations. [Watson and colleagues](https://www.usenix.org/legacy/events/sec10/tech/full_papers/Watson.pdf#page=16) use *capability-oriented programming* in this tradition.

We briefly considered asking the incumbents to rename their field **Grant-Oriented Programming**. We lack the authority.

The distinction matters even in this paper's smallest example. A program can know exactly how to compose two receivers while holding only readonly access to their owner. It cannot allocate the composite there. Conversely, allocation authority cannot establish an implementation of the operation. The two questions deserve to share a page.

| Question | Evidence needed in this example |
| --- | --- |
| *May I?* | An actual owner, sufficient authority, permitted access and a live loan |
| *Can we?* | A selected operation for these participants, with compatible contracts |
| *Can we do it again?* | A result that satisfies the next operation's requirements |

We use the [proposed CoD definition of capability](https://github.com/e-wrks/cod-lang/blob/161eac0/docs/Glossary.md#capability). It guarantees the availability of specified operations for the participating types in their declared roles, including what a consumer can assume of the results. A CoD [`knowhow`](https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/Calls.md#knowhow-constraints-and-free-operations) names a constraint on types and declares the free operations required of an implementation. Evidence for that constraint can answer a question about joint behavior. It grants no storage or allocation authority.

## An ordinary action already has a job

Consider the [existing CoD client](../applications/monad/shipping.cod).

```cod
action book:[Quote -> BookingOutcome] from (@print) in O = limit
action workflow = request >>= book >>= report
```

Our proposed default for ordinary computations is **Monad**. Let the `monad` library define the `Monad` knowhow, with `(>>=)` among its required free operations, and supply the basic implementation. The author of this expression should be able to keep both lines unchanged.

The default has real content. Prepare the operands once in written order. Construction produces another ready action. The second `>>=` on the same line already exercises that promise. On invocation run the first action, pass its normal result to the next and skip that next call on departure. The [bundled implementation](https://github.com/e-wrks/cod-seed/blob/b27eb80/booter/library/monad/__modu__.cod) stores two selected receivers and distinguishes a bits intermediate from a borrowed one. The [released contract](https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/libraries/Monad.md#operation-families) also accounts for ownership, checked departures and incoming symbols. Moving this operation into a knowhow is a proposal.

Which thing is the monad? In the usual [mathematical reading of Haskell bind](https://www.haskell.org/onlinereport/haskell2010/haskellch6.html#x13-1330006.3.6), the family M supplies a computation at each result type. A ready action plays the role of M A. A unary effectful action plays the role of the continuation from A to M B. The latter consumes its input **when invoked**. The notation below omits modes, effects and owners.

```text
ordinary   M A       × (A → M B)       → M B
CoD        [→ A]     × [A → B]         → [→ B]
```

There is a useful trap here. If the CoD continuation actually **returns another action** as B, the outer computation delivers that action. Running it takes another step. The same client writes `join(select)` in `filing_for_quote`. A revision that flattens this automatically changes a real program.

An ordinary continuation can participate in the protocol without being a ready computation. A Boolean predicate alone supplies no lifting rule at every result type. The library must specify the unit and the intended observations for its laws. In particular, a fresh allocation can fail after an observable effect. The [sequencing analysis](EffectfulLambda.md#what-does-a-monad-author-supply) discusses the resulting qualifications on equational reasoning. Naming a knowhow cannot prove the laws.

There is a design choice even for `pure`. If the only argument is `7:UInt64`, it supplies the result type but leaves the computation family open. An ordinary library unit can give a ready action returning 7. A parser library may want a parser that returns 7 without consuming input. Compare an explicit family argument with a named parser unit. The expression `pure(7:UInt64)` should not change its meaning when someone imports a second library.

## False, twice

Prepare three actions. Each records its number and returns a Boolean. Give them the same owner, invocation requirements and failure ceiling in both readings.

| Action | Marker | Normal result |
| --- | ---: | --- |
| p | 10 | false |
| q | 20 | false |
| r | 30 | true |

```cod
action first = p <|> q
action done = first <|> r
```

As predicates, these computations ask whether any test succeeds. The answer is true after visits 10, 20, 30. As parsers, p accepts a Boolean literal whose value happens to be false. The answer is false after visit 10. Only parser rejection could justify trying q.

There are two distinct failures.

1. **Choose from the invocation contract alone.** A deterministic selector given identical contracts has identical inputs in these two programs. It must make the same choice in both. Even observing the first normal return gives it false and marker 10 both times. One program must be wrong.
2. **Remember the distinction only for the leaves.** The first application can now select correctly. But the second application sees a result of the first. If that result promises only invocation, the selector may lack the proof it just used. The failure has moved one operator to the right.

Both failures appeared in the [earlier comparison](https://github.com/e-wrks/cod-effects/issues/27#issuecomment-7763312822). A broad Boolean fallback retried a successful parse. The positive predicate instance worked for the first pair but failed on the second composition in all three host variants. The installed CoD library already handles that ordinary predicate chain. Preserving it is a compatibility test.

## A rule for the second operator

Write `x : C[T]` to say that a binding presents capability C at normal result T. This is paper notation. In particular it does not put a knowhow application in a CoD storage slot. Assume the operands also satisfy the operation's actual owner, access, invocation and lifetime requirements.

```text
p : Parser[T]    q : Parser[T]             p : Predicate    q : Predicate
──────────────────────────────             ──────────────────────────────
      p <|> q : Parser[T]                        p <|> q : Predicate
```

These are closure rules. In each column, induction on a finite binary tree establishes the capability at every successfully constructed node. A leaf supplies the premise. Each internal node can use the claims for its two children and supplies the same claim to its parent. No application overload for a particular pair of leaf types occurs in this argument.

A separate argument would be needed for associativity. In the [grouping experiment](https://github.com/e-wrks/cod-seed/tree/b27eb80/workloads/level-3/capability-selection#separate-executable-prototype), p tries `ab` followed by `!` and rewinds on failure, q expects `m` and r expects `a` followed by `r`. On input `ab`, `(p <|> q) <|> r` reports `r` at byte 1 and `p <|> (q <|> r)` reports `!` at byte 2. Both parsers finish at cursor 1. A well-typed tree can have observable parentheses.

### What a binding commits to

We propose that every `action` binding, including a formal, stored action field or public result, establish a capability contract by declaration or inference. The contract can support several compatible operations. For a given composition the interpretation must be unambiguous.

* **Ordinary action.** An ordinary action declaration can use the library's basic `Monad` convention. A unary action can serve as a continuation. A ready Boolean action needs a further basis for predicate choice. Successful sequencing alone cannot establish what false means.
* **Specialized action.** A factory promising a parser of T can choose among several concrete parser receivers at run time. Every normal delivery must support that promise. Inferring `action selected = select_rule(config)` retains it, even when the client also writes an invocation signature.
* **Replacement.** Each permitted rebind checks the same promise. A selected parser can be replaced by another compatible parser. A predicate with the same call signature fails that check. Earlier compositions retain the selection they prepared.
* **Generic use.** A parameter can abstract over C. One instantiation can preserve parser choice and another predicate choice. A library that deliberately needs to change the interpretation should expose that conversion. A receiver supporting both readings needs an unambiguous presentation for this call.

The ordinary convention would be unsound as a recovery strategy for lost evidence. A public compiler interface that forgets a parser contract has a defect. Adding an unrelated import must not silently reinterpret all existing Boolean actions. An unresolved question is which existing declarations establish ordinary predicate behavior without requiring a source edit.

The division of labor is useful. Code can use a fixed composition policy while the actual receiver varies. CoD's [prepared dispatch](https://github.com/e-wrks/cod-lang/blob/v0.4.0/design/AheadOfTimeExecutionPreparation.md#concrete-type-evidence-in-abstract-values) can carry concrete evidence where operations need it. A module interpretation still determines which implementations are available. A runtime discriminator alone cannot license a previously unproved use of a public result.

## Keeping a promise in a small model

The [companion program](examples/OsOP.hs) uses Haskell to test the rule for the second operator. It gives a gate and a token reader the **same underlying `IO Bool` computation**. A type parameter k records the policy at the boundary. The result of the model operator keeps k and the normal result a. Its type drops both input receiver types.

```haskell
newtype Action k a = Action { invoke :: IO a }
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

The ordinary case uses `Action Ordinary`. All three families share the underlying `IO` sequencing implementation in this model. Parser choice works at every result type in the model. Predicate choice requires a Boolean result. This is the property to reproduce through CoD's [proposed library requirement](https://github.com/e-wrks/cod-lang/blob/161eac0/spec/libraries/Monad.md#proposed-capabilities-for-composition). Haskell can quantify over m directly. CoD still needs to show how it expresses the relationship through ordinary type parameters and selected operations.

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

The test models only normal completion and a retryable rejection, represented here by a private exception. It does not model parser commitment, diagnostic merging or CoD's scoped rejection mechanism. It also omits obligations on ownership, lexical storage and allocation. The Haskell representation permits an explicit rewrapping. The result concerns inference and selection at the tested calls.

## What would decide the CoD design?

The [private CoD experiment](https://github.com/e-wrks/cod-seed/tree/b27eb80/workloads/level-3/capability-selection#what-ran-in-cod) distinguished overloads with identical input patterns using declared requirements. A method demanding both seal equality and ordering could outrank one demanding equality alone. Incomparable sets remained ambiguous. Its operator probe preserved an imported family and fixity for a marker. Full generic action requirements and multi-premise conditional implementations are still open. A concrete adapter can also fix an interpretation too early, at its own definition.

The following tests separate the language questions from the choice of backend.

1. **Library ownership.** Make `>>=` a required free operation of a library-defined `Monad` and supply an ordinary implementation in `monad`. Keep the [shipment client](../applications/monad/shipping.cod) unchanged. Check the borrowed intermediate and the explicit `join` as well as the simple chain. Give a separate parser implementation a continuation that rejects after progress. Check which party preserves commitment and hints.
2. **Public result.** Have an independently compiled factory return either of two private parsers. Forward its result, store it, rebind it and map it from Boolean to integer. Both sides of another integer choice must work. Reject a predicate on a parser return path. Count the receiver types the caller has to name.
3. **Both kinds of choice.** Use the same imported operator for the two chains above. Reproduce the gate and token traces, the four ordinary parser outcomes and both diagnostics on `ab`. Also pass an action through a signature that intentionally exposes only ordinary sequencing. Identify every source edit needed to recover choice.
4. **Independent authors.** Add a fresh receiver. Compare a nominal protocol, external knowhow evidence and a bridge between them. Keep the client unchanged and exercise an overlap. Account for which module selects the operation, and when. [Earlier three-way comparison](https://github.com/e-wrks/cod-effects/issues/27#issuecomment-7763312822)

The [action proposal](https://github.com/e-wrks/cod-lang/blob/161eac0/spec/Calls.md#proposed-capability-contracts-for-actions) states the mandatory binding rule for an experiment. The [overload proposal](https://github.com/e-wrks/cod-lang/pull/74) addresses selection among eligible methods. A signature for a binary knowhow method must give a generic consumer enough information to type the next application through the requirement itself. Inspecting the implementation of a private factory would evade the question.

## Conclusion

The unit of design in OsOP is an operation together with the promise it makes about its result. The same invocation contract can require incompatible choices. Evidence covering only the original receivers can make the first composition work and leave the next one ill-typed. Carrying the selected policy through the result suffices for repeated choice in our small model.

For CoD we propose ordinary sequencing through a library `Monad` and a capability contract on every action binding. The outstanding test is whether an independently authored library can supply a stronger protocol, preserve it through a hidden receiver and keep the ordinary client's code intact. Representation, lifetime cost and the treatment of existing Boolean actions still need native evidence.

The *s* in OsOP is small. It should still be there after the first operator.
