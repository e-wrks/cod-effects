<a id="effectful-lambda--what-can-one-action-library-share"></a>

# Effectful Lambda — The Ultimate Union of Values and Invaluables

## Abstract

What must λ-application preserve when a program needs both a counter reading and the ability to change the counter? The reading is a value. We call the mutable slot an *Invaluable* because a description of its contents cannot take its place in an interaction. A network inbox and a robot controller's serial port illustrate the same distinction. Reusing a saved message cannot consume the next one. Copying command bytes cannot deliver them to a robot.

In call-by-value β-reduction, the body receives the evaluated argument. We ask what that argument must retain. For ordinary sequencing in CoD we propose evaluating the producer once, receiving its result in fresh lexical bindings and passing it according to the continuation's declared parameter contract. A single result can preserve a saved reading alongside a loan of the live slot. A result can also carry an action whose invocation the consumer controls. The selected operation and the handler reached at use both matter.

In a CoD experiment, two increments returned 42 in both runs. The original counter ended at 42 when the caller retained a loan and 41 when it took a copy. In a parser experiment, replacing the sequencing protocol with ordinary nested calls allowed an incorrect retry. These observations motivate testing a rewrite through the next interaction a caller can make. We also examine delimited control at a fixed answer type. A general operational correspondence remains open.

## What makes an entity an Invaluable?

Consider a network inbox. A program can save a message, pass it to two consumers and let each inspect it many times. It can also pass both consumers access to the inbox. Now the first consumer can change what the second receives.

We use *Invaluable* for an entity whose role in a computation depends on continued interaction with it. A value describing the entity in isolation cannot, in general, take its place. A mutable slot can have another writer. An inbox can have another reader. A serial port connects a program to a particular controller. In each case, someone outside the expression being rewritten can observe the difference.

A reference or a handle can itself be a value. Copying a handle, when permitted, can give two clients access to **one** inbox. Copying the pending messages into two private queues gives each client a different inbox. A mathematical model can represent all of these arrangements with values by making the shared state and the transitions explicit. The distinction concerns which substitutions preserve the program's behavior.

### Two acknowledgments and one more read

Assume a first-in, first-out inbox `q` containing `ACK, ACK, END`, with no other arrivals or readers during the example. Let `take(q)` remove and return the oldest message. Evaluate pairs left to right. Compare these two applications in a call-by-value calculus with that operation.

```text
(λm. (m, m))         (take(q))
(λr. (r(), r()))     (λ(). take(q))
```

| Evaluated argument | Pair returned | Messages consumed | Next read from q |
| --- | --- | ---: | --- |
| One message | (ACK, ACK) | 1 | ACK |
| An action that receives a message | (ACK, ACK) | 2 | END |

Both applications evaluate their argument once. In the first, β-reduction substitutes the message. In the second, it substitutes the action. Each application of that action reaches the same inbox. Replacing the second receive with a saved answer preserves the pair and changes the next read. Conversely, substituting the unevaluated `take(q)` for both occurrences of `m` introduces an extra receive. The two equal acknowledgments make the error invisible to a test that stops at the pair.

### Which controller received the command?

Suppose a test rig and a robot controller each accept the same command bytes and report the same byte count. An action constructed under the test rig's handler is invoked later under the robot's handler. If its contract selects the current handler at invocation, the robot's port must receive the command. Capturing the earlier handler would send it to the test rig. A caller comparing only the byte counts would miss the change. For an action explicitly bound to one port, the corresponding obligation is to preserve that selection for its permitted lifetime.

These are thought experiments. The inbox distinguishes how many interactions occur. The port distinguishes where one interaction occurs. The [counter experiment](#what-does-β-reduction-substitute) below distinguishes a saved observation from access to the target after cleanup.

The **union** in the title is the ability to compose all three uses through ordinary application. A caller can supply a value, lend access to an Invaluable or pass a computation that will interact with one later. In the [CoD proposal](https://github.com/e-wrks/cod-lang/blob/v0.5.0/spec/Calls.md#proposed-capability-contracts-for-actions), the parameter determines how the argument may be used. As [OsOP & COP](OsOP.md) explains, a `cap` bounds the effect symbols an invocation may require, and a `knowhow` implementation supplies a joint operation. The caller still needs a live target and the appropriate authority for each use. *Invaluable* is a term for this paper's argument. It introduces no new CoD kind.

## One action, two questions

```cod
action first = p <|> q
action done = first <|> r
```

What does `first()` do? What entitles the second line to use `first` as an operand? The second question arises even if the program never calls `first()` directly. The first question returns when the program invokes `done()`. In particular, the selected choice protocol determines whether the body of r runs.

This is a distinction between observations of the same binding. Construction and invocation are events in time. Both events can involve both aspects. A constructor must respect ownership and preserve evidence for later operations. An invocation must realize the behavior those operations promised.

In the [foreground and background reading](OsOP.md#foreground-operation-latent-effects), the chosen `knowhow` implementation runs the composition in the foreground. The resulting action’s `cap` bounds the effects still latent in it. Suppose we assemble `done` under one trace handler and invoke it under another, with no intervening installation. If a reader traces, it must reach the second handler. If the operator itself traces while assembling the choice, that trace belongs to the first handler. Substituting the evaluated action for a parameter must preserve both observations, even when moving a trace would leave the parser’s answer unchanged.

The [released callable rules](https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/Calls.md#callable-selection-and-storage) give us a baseline for running examples. The [candidate action contract](https://github.com/e-wrks/cod-lang/blob/1cbc9fdd4333540ef7635aa0025435fee6708ac4/spec/Calls.md#proposed-capability-contracts-for-actions) is an experiment. This paper can be wrong about what a call needs to preserve. Its companion can be wrong about which operations and effect bounds suffice. A useful test lets one account expose an omission in the other.

## What does β-reduction substitute?

Suppose a caller wants the old counter reading and a loan through which it can read the current one. Both come from one evaluation. Which part of the answer may change before the caller uses it?

Start with the [call-by-value rule for the λ-calculus](https://www.cs.cornell.edu/courses/cs4110/2024sp/lectures/lecture14.pdf#page=1). Once the operand has evaluated to a value `v`, the step `(λa. e) v → e[a := v]` substitutes `v` for the free occurrences of `a` in `e`, avoiding capture. Two occurrences can use the same result of evaluation. The operand is evaluated even if the body ignores it.

Here is the [CoD counter example](https://github.com/e-wrks/cod-lang/blob/1cbc9fdd4333540ef7635aa0025435fee6708ac4/design/ActionReceiverConstraints.md#what-does-fresh-reception-initialize) in the proposed declaration spelling. Start n at 17.

```cod
view Observation[owner N] {
    val saved:UInt64,
    const ref live:const UInt64 in N,
}

proc observe(n:UInt64 in N) -> Observation[N] ∀[const owner N] {
    defer { (n <- 42:UInt64):void }
    return { n -> saved, n -> live }
}
```

For this example extend the reference calculus with a store. Let ℓ designate the live counter and let `d` describe the delivered bindings `{saved = 17, live = ℓ}`, with readonly access through live. Write `e` for `pair(a.saved, load(a.live))`. The pair records two observations. The following is a prediction in mathematical notation.

```text
term                              counter at ℓ
    (λa. e) (observe ℓ)               17
→*  (λa. e) d                         42
→βᵥ pair(d.saved, load(d.live))       42
→*  pair(17, 42)                      42
```

The first `→*` includes preparation of the saved bits and selection of the target, followed by cleanup and successful delivery. Only then does the β-step apply. Taking both readings at delivery would lose 17. Freezing the target's contents during preparation would lose 42. Substituting the expression `observe ℓ` twice could repeat its effects. Conversely, `(λa. 0) (observe ℓ)` still leaves 42 in the counter. Rewriting that application directly to zero would erase the write. If cleanup cancels delivery, neither application reaches the β-step.

The [first installed controls](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7841897617) ran the two components separately. The record with a direct loan of a UInt64 passed declaration and provider checks but stopped in hosted execution. A [second control](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7842277702) puts that counter in a regional Cell and lends the Cell. One invocation now delivers both the saved 17 and a loan through which the caller reads 42. After another write the same two fields give 17 and 51.

What if the body ignores its argument? Keep `view a := observe(n)`, print zero and then inspect the Cell. The installed program gave 0 and 42. Delete only the reception and it gave 0 and 17. Conversely, make cleanup increment the counter. Two uses of the original result observe one increment to 18. Evaluating the producer again for the second use advanced the same counter to 19. The [two increments](#what-did-the-two-increments-change) below test a different mistake. Substituting a copy for a selected target preserved both return values while changing the final store.

For an already constructed Ordinary composition, let x and k denote the selected actions. Model its invocation as `(λa. k(a)) (x())`. The argument can itself be a [selected action](#where-can-the-caller-stop). Evaluating x once can deliver that selection to k, which may discard it or invoke it under a later supply. The [proposal for bind](#what-must-the-next-continuation-accept) makes the intervening reception and argument check explicit. Other protocols can have additional work, as the [parser's commitment rule](#the-family-survives-does-commitment) demonstrates.

### Can substitution change a comparison?

The two [parcel policies](OsOP.md#two-joint-ventures-called-cmp) deliberately agree on the types, the spelling `cmp` and the absence of effects. Consider this helper under the [operation identity proposal](https://github.com/e-wrks/cod-lang/blob/0371df9b3ce71d7e7c01dbb4f419283f58bf12e4/spec/Calls.md#knowhow-operation-identity-and-calls).

```cod
# weight.cod
using "ordering" Ordering
using "./shipping.cod" ByWeight { cmp }

export proc weight(a:const T in L, b:const T in R) -> Ordering
    ∀[T, ByWeight[T], const owner L, const owner R] {
    return cmp(a,b)
}
```

The caller selects a different comparison under the same short name. It also selects the weight head carrying the required implementation.

```cod
using "./weight.cod" weight
using "./shipping.cod" { ByWeight, ByVolume { cmp } }

val first <- weight(a,b)
val second <- cmp(a,b)
```

Assume the arguments have been evaluated once and the two loans are live. For the [example parcels](https://github.com/e-wrks/cod-lang/blob/0371df9b3ce71d7e7c01dbb4f419283f58bf12e4/design/ModuleWorlds.md#two-orders-for-the-same-parcels), predict `GT` then `LT`. Replacing the first call with the text `cmp(a,b)` and resolving it again at the use site predicts `LT` twice.

To see the β step, let `w` denote the operation already resolved for ByWeight with the selected evidence. In the body of `λx. λy. w(x,y)`, substituting the two argument values leaves `w` untouched. The caller’s local meaning of `cmp` plays no role in that substitution. Renaming a binder avoids variable capture. Preserving the resolved family and its implementation also prevents the rewrite from changing a free reference.

How often would the answer expose that mistake? In a finite model let each parcel’s mass and volume range independently over 1, 2 and 3. Of the 81 ordered pairs, each comparison gives each of `LT`, `EQ` and `GT` on 27 pairs. The two orders agree on 27 pairs. Rebinding the first call to the volume comparison changes the answer on the other 54. This count tests the example’s ability to distinguish the rewrites. Compiler behavior under the proposed syntax remains untested.

A useful positive control replaces the call inside the helper with `ByWeight::cmp(a,b)`. Both versions should agree even when the caller reverses its selections. A [shared member](https://github.com/e-wrks/cod-lang/blob/0371df9b3ce71d7e7c01dbb4f419283f58bf12e4/spec/Calls.md#sharing-an-operation-by-using) permits the same comparison through FreightOrder with the same evidence. It gives no proof of an unrelated operation on the source head. This test concerns the meaning of a rewrite. It requires no particular runtime representation of evidence.

## What does a monad author supply?

In the [shipment client](../applications/monad/shipping.cod), `request >>= book >>= report` uses sequencing twice. In the first pair, `first` produces a quote and `next` accepts it. The bundled library constructs a receiver in the actual owner of the operands. Its call method is short.

```cod
const proc (>>=)[A, B, X1, X2, F1, F2].(())() -> B
    throwing X1 | X2 from F1 | F2 {
    return self.next(self.first())
}
```

The exception parameters denote checked ceilings and the `from` parameters denote sets of canonical symbols. Quotation and reporting both use `@print`, so the union requires it once. Running the shipment can still print several times. `QuoteUnavailable` prevents entry into booking and reporting. The receiver selections are prepared during construction, while the caller installs today's tariff and reporting destination when running the workflow. A fresh composition creates an instance of a library-defined type. Ordinary compilation checks its concrete member and call contract. A shared entry can operate on the typed fields. [Freight declarations](../applications/monad/surface/freight.cod) · [Audit declarations](../applications/monad/surface/audit.cod)

Our [library proposal](https://github.com/e-wrks/cod-lang/blob/0371df9b3ce71d7e7c01dbb4f419283f58bf12e4/spec/libraries/Monad.md#proposed-capabilities-for-composition) asks whether a `Monad` knowhow can publish its required operation `Monad::(>>=)` under the short spelling `(>>=)`, with `monad` supplying the ordinary implementation. A method body explains the first pair's execution. The public result of that operation has to justify the next `>>=` even for a generic caller that cannot see this body. A parser continuation gives us a way to test whether ordinary sequencing preserves enough information.

### Which bind has the monad laws?

For this comparison, model a ready `action[-> A] throwing X from F in O` as a computation in a fixed family, analogous to Haskell’s `m a`. A normal invocation produces A. X bounds checked departures, F names the dynamic bindings needed to run it, and O identifies the receiver’s owner. For instance, a Haskell desk might accept `IO Quote` and bind its result inside `IO`. The CoD desk accepts the quote action and calls it under today’s tariff. Write `M A` for this family of computations, suppressing the indices when they are fixed or tracked by the stated union rule. A continuation of type `A → M B` chooses *which computation* comes next. In `filing_for_quote`, a low quote selects an already issued report ID, while a high quote selects a fresh filing. Calling `request >>= policy` returns the selected action. Calling `join(request >>= policy)` also runs it. For this argument, let `bind(p,k)` stand for this latter library expression. Write η(a) for the unit in the equations. Its invocation yields the already selected value a. The quote example realizes it by storing an independent branded number in a `pure[ReportId]` receiver. In the draft, `pure` names a library type in that position. At the head of `pure f(...) -> T { ... }` the same word introduces the planned pure-function declaration. [Pure-function declaration](https://github.com/e-wrks/cod-lang/blob/main/design/ConstFunctionsAndTailCalls.md#declaration-surface) [Quote-dependent continuation](../applications/monad/shipping.cod) · [Monad signature and laws](https://www.haskell.org/onlinereport/haskell2010/haskellch6.html#x13-1330006.3.6)

Observe a run by its normal result or departure, ordered business effects and observable cleanup, starting with the same live state, supplies and replies. For left identity, reading `a` from a prepared unit leads to one selection by `k(a)` and one invocation of its answer. For right identity, a failure of `p` skips the unit, and a successful `p` followed by a successful unit returns the original value. For associativity expand both sides: run `p`, select and run `k` on its result, then select and run `h` on that result. Each first departure cuts off the same suffix. This argument requires the same visible preparation at each step, including any selection or allocation *inside* a continuation. A law may compare successfully prepared computations with matching resource behavior; it cannot move a fallible allocation across an observable effect. In particular, on the right-identity side constructing the unit receiver can still fail to allocate **after** `p` has issued a report. Successfully constructing the two outer receivers does not rule out that difference. One can compare within a fixed upper effect contract, or track the accumulated requirements by union across a sequence. A conventional fixed-contract monad proof must specify which comparison it uses.

**What can a caller substitute?** The equations above compare executions. To rewrite a subexpression inside a larger program we also need its replacement to support the operations the surrounding context demands. For example, `join(request >>= policy)` could yield the same number as an explicit call today while its proposed replacement loses a guarantee needed by a later mapper. Check the same well-typed client on both sides, including its next composition. Rejection of that client is a failure of substitutability even before a trace can be compared.

The [four parser outcomes](AlgebraicEffectsIsAllYouNeed.md#the-cod-parser-as-an-application-of-the-parsing-hlvm) impose an additional obligation. A sequence that consumes input before a later empty failure must report a committed failure. This raises two questions. Can the library recognize which composition rule the operands require? Can a shared sequencing body preserve the observations required by that rule?

## Can the call signature choose a policy?

The [CoD control](examples/ReceiverChoice.cod) gives `Predicate` and `Accepted` the same call method body. The first receiver in each pair prints 10 and returns false. The second prints 20 and returns true. Both pairs live in the same owner g. Both have the invocation contract `action[-> bool] from (@print) in g` with no checked exceptions. The calls do no parsing work. The parser adapter treats each ordinary return as a successful parse of empty input.

```cod
action received = forward(left)
const ref pair = make Pair in g { first = received; second = right }
action forwarded = pair.first <|> pair.second

assert !deny()
assert !pair.first()
```

The two direct calls isolate invocation. The last two rows below hold the stored operands fixed. One expression uses the bundled Boolean operation. The other calls `parse(pair)`, whose adapter retains the result of the selected action and reports empty success to `pcl`. The driver checks the result and, for the parser, the empty outcome and cursor zero.

| Observation in execution order | Trace | Result |
| --- | --- | --- |
| Invoke the first predicate | 10 | false |
| Invoke the forwarded rule in the first field | 10 | false |
| Boolean choice on the predicates | 10, 20 | true |
| Boolean choice on the original accepted rules | 10, 20 | true |
| Boolean choice on the two fields | 10, 20 | true |
| Parser choice on the same two fields | 10 | false |

Suppose a deterministic selector sees only the two invocation contracts in one fixed module interpretation. Its inputs for the predicate pair and the accepted pair have identical invocation signatures. Any test of membership in the incoming symbol sets also gives equal answers. Yet the required second-call counts are one and zero. The first return and trace prefix agree as well. An implementation must obtain another fact, for instance an explicit policy argument, a distinct wrapper or a constraint on the receiver. This example does not establish that any one of those designs is necessary.

Run `bash papers/examples/ReceiverChoice.sh ../cod-seed`. The two installed booters repeated the nine markers above. The [script](examples/ReceiverChoice.sh) accepts a second argument naming the booter. With `../cod-seed/build/checked/bin/cod-booter --probe` as the last two arguments it also gives Pair a call operator forwarding to `parse(self)` and binds that receiver to a new action. The inferred and explicitly checked bindings still stop with operand code 186. This is a compiler limit on that spelling. The explicit operation tests what runs. It does not establish automatic choice through an action binding.

The [earlier seven-marker control](https://github.com/e-wrks/cod-effects/blob/c024eba/papers/examples/ReceiverChoice.cod) omitted the two direct observations and constructed the third Boolean choice from the locals before reading the fields. The revised control reads those same fields in both choices.

The [working rule for named instance methods](https://github.com/e-wrks/cod-lang/blob/cc2ddbb/spec/Calls.md#named-instance-dispatch) lets two abstract requirements use one concrete method. That rule explains how clients can share an implementation of a named operation. Even with the same implementation for reading a Boolean, the client composing two readings still needs a policy for deciding whether to read again. The free operator `(<|>)` has its own selection problem.

### What must survive another composition?

[OsOP and COP](OsOP.md#a-joint-venture-with-a-return-customer) ask complementary questions here. Who supplies the joint operation on q and r? Which effects can the next invocation require? In the [candidate contract](https://github.com/e-wrks/cod-lang/blob/1fc847da48a8e17a11e86f0e011b4a5e6e19aebe/spec/Calls.md#asserting-and-forwarding-a-cap), M is a declared cap and G the receiver owner. The cap identifies the computation family and bounds the symbols that invoking its actions may require. A cap alone supplies no operation. The previous examples use installed signatures.

```cod
action pair = q <|> r
action checked:[-> bool] in G = q <|> r
action typed:[-> bool] with M in G = q <|> r
```

Declare `cap M` and require `Parser[M]` in the enclosing generic clause. The assertion `with M` checks that established cap. It never introduces a new parameter. Try p with each of the three results. The second declaration checks the invocation contract and preserves the inferred family. The third checks M as well. The earlier [`on Choice[Q,R]` experiment](https://github.com/e-wrks/cod-lang/blob/161eac0d8d34ccb057af1a6a30311db651bc0dca/design/ActionReceiverConstraints.md) exposed the two receiver types. A generic operation should still establish what its caller can do next when the producer hides both.

### Which owners belong to an invocation?

A grammar can exist before its inputs and outlive its scratch sessions. Give an ordinary procedure, a direct receiver call and a stored action the same job. Each reads source in S, builds scratch state in P and publishes a tree in N. The receiver is fixed in G. Parsing names the cap already declared for this reader. The [proposed action signature](https://github.com/e-wrks/cod-lang/blob/4d66362117c28760f29685544f34bcd9c045976e/design/ActionReceiverConstraints.md#one-grammar-fresh-owners-on-each-call) binds the owners of each session separately.

```cod
action parse:[
    view Context[S,P,N] -> Parsed[S,N]
    ∀[const owner S, owner P, owner N]
] with Parsing in G = reader

view first := parse(one)
view second := parse(two) where [s2 -> S, p2 -> P, n2 -> N]
```

The [declaration clause](https://github.com/e-wrks/cod-lang/blob/ea49095e0877fc0f3da9f057043194ee78b6670c/spec/Calls.md#declaration-and-call-clauses) `∀[…]` binds S, P and N for each invocation. The ASCII spelling is `forall […]`. The first call infers them from the context. The second uses `where […]` to supply them explicitly. Close each P before reading the corresponding source interval and root. Reenter the same action with the other context while the first result is pending. A valid result has fresh lexical slots and retains the original loans into S and N. Storing the first context in the grammar or borrowing a root from P would violate that contract.

The [first choice experiment](https://github.com/e-wrks/cod-seed/tree/75424c6/workloads/level-3/action-syntax-and-pcl) carried a Boolean, an integer or a nominal node index in a single payload word. The [later private reader](https://github.com/e-wrks/cod-seed/tree/67d54f2/workloads/level-3/action-invocation-and-dispatch#which-owner-supplies-a-result) returned a six-word Parsed through the ordinary result destination. After each P closed, [two calls](https://github.com/e-wrks/cod-seed/blob/67d54f2/workloads/level-3/action-invocation-and-dispatch/invocation/Independent.cod) still distinguished their sources and roots. A [third call](https://github.com/e-wrks/cod-lang/blob/95f67e2/design/ParameterUnification.md#a-reader-with-fresh-owners) paired the second source with the first session and tree. It returned [1,2). Both earlier copies retained [0,1). The first root now ended at 2.

The [imported relay](https://github.com/e-wrks/cod-seed/tree/67d54f2/workloads/level-3/action-invocation-and-dispatch#how-much-can-a-relay-promise) recognized one identity body. A library that stores or applies the action needs to know more. In the [structural proposal](https://github.com/e-wrks/cod-lang/blob/e898577/spec/Calls.md#structural-parameters-for-an-invocation), the invocation declares three owner roles. One ordinary input depends on all three. The result depends on the first and third. The question is whether a helper can preserve those relationships without importing the application's record types. Try replacing a stored reader before any call. A replacement exchanging two otherwise identical root loans in its result contract should fail even if the first client supplies one arena for both. [Field comparison](https://github.com/e-wrks/cod-lang/blob/e898577/design/ActionReceiverConstraints.md#replacing-a-reader-before-the-first-call)

### Can one call justify a replacement?

A successful call shows that a reader served **these** owners. Replacing a reader before its first invocation asks whether it can serve **every** permitted choice. We can isolate the difference without an action or a parser.

Take [`compare_pair(shipping.parcel, warehouse.limit)`](https://github.com/e-wrks/cod-seed/blob/7bc0ded/workloads/level-3/scoped-unification/Both.cod#L27). The [helper](https://github.com/e-wrks/cod-seed/blob/7bc0ded/workloads/level-3/scoped-unification/Infer.cod) calls `relation(a,b)`. Name resolution gives us `cross_cmp` and its head `CrossComparable` under the spellings `relation` and `Relative`. Resolving an alias preserves an identity. It unfolds no definition.

* **Matching** solves for the helper's parameters against known inputs. A and B match Parcel and Limit. U and V match shipping and warehouse. Applying the known **substitution** instantiates the signature. **Unification** can instead have unknowns on both sides, as in `(?A,Limit) = (Parcel,?B)`. Only flexible metavariables may be solved. [Unification and substitutions](https://www.cs.cmu.edu/afs/cs/Web/People/fp/courses/lp/lectures/06-unif.pdf#page=4)
* **Argument compatibility** asks whether the caller can supply the two readonly loans. **Constraint resolution** asks what supplies `CrossComparable[Parcel,Limit]`. **Overload resolution** asks which methods apply and which, if any, wins. These are separate [judgments](https://github.com/e-wrks/cod-lang/blob/ae9b61ecb8939acba95f95d553457a84fd7d4e83/docs/Glossary.md#generic-calls-and-implementations) even if one traversal answers several of them.
* **Implementation checking** asks whether the operation can meet the public promise. Write C(X,Y) for its fixed contract with the parcel in X and the limit in Y. Keep required L and R rigid and open the implementation's independent roles as flexible. Compare [skolemization in polymorphic subsumption](https://www.microsoft.com/en-us/research/wp-content/uploads/2016/02/putting.pdf#page=18).

```text
required   ∀L.∀R.C(L,R)      rename in order   ∀X.∀Y.C(X,Y)
offered    ∀T.∀S.C(S,T)      rename in order   ∀X.∀Y.C(Y,X)
```

**α-renaming** preserves the binder of each occurrence. The swapped occurrences rule out **α-equivalence**. Uses give the [binder correspondence](https://github.com/e-wrks/cod-lang/blob/35edfa8172163dffe7e5465e264360dec4642c00/design/ParameterUnification.md#what-may-the-checker-solve) L ↔ S, R ↔ T. A **binder permutation** supplies the private list `[R,L]` for public `[L,R]`, leaving exposed positions, labels and ordinary arguments intact. With just one private role S, `?S = L` leaves `L = R` unproved. A shared store may satisfy that equation at one call. It cannot justify admitting the implementation.

Apply the same test to the proposed reader. Its fixed receiver owner G stays in scope while we vary S, P and N. For **capture-avoiding substitution**, suppose the actual for G is named S. In `∀S. Read(G,S)`, first rename the inner S to a fresh U. We get `∀U. Read(S,U)`, leaving the receiver fixed and the source free to vary. Exchanging two result dependencies while keeping the input fixed changes which target can be returned. The [private binding check](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7804081875) detected that exchange even with no call. The field declaration itself still stopped. This gives us a test for storage without prescribing a solver.

### What remains to do after a successful child?

The proposed ordinary `(<|>)` takes two ready computations. The [unary reader](https://github.com/e-wrks/cod-seed/blob/67d54f2/workloads/level-3/action-invocation-and-dispatch/invocation/Mini.cod) still needs a context. Its rejection by choice is expected. A [seven-line adapter](https://github.com/e-wrks/cod-seed/blob/67d54f2/workloads/level-3/action-invocation-and-dispatch/invocation/Bridge.cod) obtains the context inside a niladic leaf. The adapted choice succeeds with an integer. Its application publishes the view separately. Even with zero ordinary inputs and an integer result, [two different checked exception types](https://github.com/e-wrks/cod-seed/blob/67d54f2/workloads/level-3/action-invocation-and-dispatch/limits/TwoErrors.cod) stopped construction at 16:23. Each self-pair worked.

The [later private compiler](https://github.com/e-wrks/cod-seed/tree/cc0b75692084bdeae59f0f1b138e40faa5c742b5/workloads/level-3/choice-exits#one-site-two-possible-departures) retained the union of checked departures through a second choice. Both mixed orders constructed before any parser ran. In either grouping, [one call](https://github.com/e-wrks/cod-seed/blob/cc0b75692084bdeae59f0f1b138e40faa5c742b5/workloads/level-3/choice-exits/Mixed.cod#L81-L85) reached the Syntax handler when the first parser threw and the Build handler when the second threw after an empty rejection. Omitting either handler failed at that call. The [operation](https://github.com/e-wrks/cod-seed/blob/cc0b75692084bdeae59f0f1b138e40faa5c742b5/workloads/level-3/action-syntax-and-pcl/pcl/Alternative.cod) still collected each successful value in a local cell.

Can a ready parser return its fresh view directly through the caller's destination? Consider a left miss expecting `x` at offset 0 on input `z`. Let the right succeed with zero. Follow the choice by a test for `y`. If the right consumed nothing, [the earlier expectation](https://github.com/e-wrks/cod-seed/blob/67d54f2/booter/library/pcl/Choice.cod#L220-L260) should join `y` at 0. If it consumed `z`, only `y` should remain at 1. The payload alone cannot decide which diagnostic to produce.

In a [separate scalar experiment](https://github.com/e-wrks/cod-seed/blob/cc0b75692084bdeae59f0f1b138e40faa5c742b5/workloads/level-3/choice-exits/Pending.inc#L32-L53), `return right()` left the wrapper alive to merge the hint under `if returning ()`. A direct [tail transfer](https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/ResultsAndCleanup.md#explicit-tail-transfer) retired the wrapper first. The right parser returned the same zero at the same cursor, but the following failure lost `x`. When [cleanup failed](https://github.com/e-wrks/cod-seed/tree/cc0b75692084bdeae59f0f1b138e40faa5c742b5/workloads/level-3/choice-exits#pending-return), both paths preserved the caller's previous value. Only the ordinary call had already entered the right parser. Returning a fresh view this way remains an open test. Any transfer must leave the diagnostic work with a surviving participant.

### Whose outcome did choice observe?

Let p return false without touching the parser session. Let fallback print 30 and return true. The [private client](https://github.com/e-wrks/cod-seed/blob/15c7a1d9aa56c7bc814dffb3226cdfa423915c3d/workloads/level-3/boolean-retry/Common.cod#L40-L62) starts with an empty success. On input `y`, invoke `parsed` and then `retried` in this variation. The reader x expects `x` and rejects without consuming.

```cod
action parsed = p <|> fallback
action retried = x <|> parsed
```

At 15c7a1d the direct call to parsed returned false as expected. Invoking retried printed 30, returned true and left an empty failure at offset 0. [Choice](https://github.com/e-wrks/cod-seed/blob/15c7a1d9aa56c7bc814dffb3226cdfa423915c3d/booter/library/pcl/Choice.cod#L220-L248) restored the cursor and hints before retry. The session still held the failure of x when p returned. The earlier [empty success control](https://github.com/e-wrks/cod-seed/blob/15c7a1d9aa56c7bc814dffb3226cdfa423915c3d/workloads/level-3/shared-bind/Reader.cod#L27-L31) explicitly wrote its outcome. Replacing that step with a pure return exposed the same error before two binds. Both continuations were skipped.

The [private library at 579ebbd](https://github.com/e-wrks/cod-seed/tree/579ebbdb93eb4bb13dccd51eb993d763e2814bfa/workloads/level-3/boolean-retry/after-miss#why-the-boundary-matters) gave each entered child an initial empty success, leaving the checkpoint and hints to the enclosing choice. With the same compiler the second call now returned false at 0 without printing 30. The enclosing choice could still contribute x to the next diagnostic.

The next difference was visible only in the expected tokens. In the [two-bind client](https://github.com/e-wrks/cod-seed/blob/579ebbdb93eb4bb13dccd51eb993d763e2814bfa/workloads/level-3/shared-bind/Reader.cod#L37-L47), read `ar`, then try an optional x at 2 before the final conversion to Boolean. Require y afterwards. The conversion consumes nothing. In [two runs](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7829056660) at 579ebbd, removing its explicit success write preserved every visit, the cursor and the committed failure. The caller lost x from the expected set.

Why should a conversion that consumes no input need an outcome of its own? [Sequencing](https://github.com/e-wrks/cod-seed/blob/579ebbdb93eb4bb13dccd51eb993d763e2814bfa/booter/library/pcl/Choice.cod#L75-L121) saves live hints before invoking the next reader. It can carry them through an empty success. When the conversion inherited the preceding reader’s consumption, sequencing discarded x. Preserving the earlier consumption and recognizing an empty step are both necessary.

The caller can observe the order of these steps. In a [private comparison with one compiler executable](https://github.com/e-wrks/cod-seed/tree/7944c95e36458366d87329c3fd28a293fd51332b/workloads/level-3/boolean-retry/advance#two-points-of-entry), a reader expecting x missed on `r`. Starting an independent bind with empty success let both continuations run after the pure reader returned false. On `ar`, the conversion still lost x. Giving the continuation its own empty success too early erased the preceding consumption and admitted a fallback on `ar`. The successful correction saved the earlier consumption and hints before starting the continuation. The diagnostic kept both x and y at 2 and the failure remained committed.

Now read a, try optional x and optional w, pass through two pure steps and require y. In [independent runs](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7829501329), input `a` left all three tokens expected at 1. On `ax`, only w and y remained at 2. On `aw`, only y remained at 2. The same pure steps preserved exactly the hints still live at their entry. A [checked exception](https://github.com/e-wrks/cod-seed/tree/7944c95e36458366d87329c3fd28a293fd51332b/workloads/level-3/boolean-retry/advance#exception-observations) raises a separate question. Both libraries reached the same handler and withheld the result, yet left different outcomes in the surviving parser session.

### When is a symbol required?

In the [native control](https://github.com/e-wrks/cod-seed/blob/6407c8df/workloads/level-3/action-capabilities/native/Commit.cod) the grammar exists before a run installs `@input_rule`. Its later invocation reads the current view. How much must the client be ready to supply when the reader arrives from another author?

```cod
export cap Parsing {
    using @input_rule,
    here @reject() -> ⊥,
}
export cap Tracing { proc @trace(offset:UInt64) }
export cap TextParser extends Parsing, Tracing {}

proc run(action p:[-> bool] with TextParser in G) -> bool
    ∀[const owner G] {
    return p()
}
```

Here `@input_rule` already exists as a free symbol. With only this public promise, run must account for all three symbols. Even a constant false receiver may reach run through that interface. No current operation need use trace. A later reader can need it without a change to the bind or choice implementations. This is the cost of an [environment ceiling on the cap](https://github.com/e-wrks/cod-lang/blob/1fc847da48a8e17a11e86f0e011b4a5e6e19aebe/spec/Calls.md#cap-declarations-and-parameters).

Remove Tracing from the parent list. The constant and a reader needing only `@input_rule` still qualify. A reader reaching `@trace` through a helper fails admission. Install the trace handler locally around that use and admission succeeds. Move the use into a factory instead. A later installation around invocation cannot cover the earlier call. Conversely, creating or storing the reader alone does not incur its future invocation requirements.

Infer ordinary requirements for the actual factory and knowhow operation bodies. Preserve [family-wide checking](https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/Calls.md#incoming-bindings-and-checked-departures) after definite local discharge, including methods that will not run on this input. The [earlier design](https://github.com/e-wrks/cod-effects/blob/3a216d650ad85b4903732c9e2be8f623d2ae66b0/papers/EffectfulLambda.md#when-is-a-symbol-required) put a list on an implementation. Several implementations can serve a single cap. None should change the admission rule for the others.

#### Which installation reaches an inherited action?

Take the [two families with identical capabilities](OsOP.md#same-effects-different-joint-operations). TextParser inherits Parsing’s implementation of choice. Replay includes the same rejection symbol through `using Parsing::@reject`. Either family can reach a handler installed for that symbol. Only TextParser can rely on that inheritance to build a choice. Check the operation at the child cap, including the result’s obligation to account for tracing.

Here is a smaller [proposed test](https://github.com/e-wrks/cod-lang/blob/1fc847da48a8e17a11e86f0e011b4a5e6e19aebe/design/ActionReceiverConstraints.md#what-does-a-sub-cap-inherit) for substituting an action into a consumer. Assume `saved` reads the state declared by BaseCap. Service inherits it and Monitor includes it. Audit declares an independent symbol of the same name.

```cod
effect Service::@state <- 17:Int64
effect Audit::@state <- 42:Int64
return saved()
```

Predict 17. Substitute `Monitor::@state` for the first installation and the answer should stay 17. Delete it and the caller still owes BaseCap’s state. A rewrite that resolves by the spelling `@state` could accept that last program and give 42. A rewrite that runs the action at capture could read a previous installation. In the λ comparison, substitute the evaluated selection and keep the dynamic read at invocation. These are predictions for member symbols.

#### What did the local trials establish?

A [private CoD trial](https://github.com/e-wrks/cod-seed/tree/4ed6c8999bf6a4f5c10a48b75309d996c349aab2/workloads/level-3/cap-admission#two-checks) tests this distinction with two local caps and one value symbol. A sample promises an empty environment. It calls a price through a field whose cap permits a factor. The sample installs two and gets 230. The customer then calls the same price through a formal under ten and gets 1150. Remove just the sample’s installation. The checker rejects its presentation under the empty cap even when the customer supplies ten and discards the sample. The [earlier nominal version](https://github.com/e-wrks/cod-seed/tree/4ed6c8999bf6a4f5c10a48b75309d996c349aab2/workloads/level-3/cap-admission#historical-comparison-and-measured-cost) gave 1150 twice when both were invoked.

Widen the price ceiling to permit an audit adjustment. Even before the price reads it, each call through the declared interface requires the adjustment. Local zero and customer one leave the two answers unchanged. Adding the read changes only the bill to 1151. The trial covers niladic actions returning UInt64 in one owner. The exported parser interface above remains open.

There are two independent ways to lose the intended behavior.

1. **At construction**, the inner factory may return a signature with insufficient evidence for the next choice. Test an imported result and a field reloaded after replacement. The receiving library must have enough public evidence for every allowed selection or reject the demand. A private optimization cannot supply a missing interface guarantee.
2. **At invocation**, a correctly selected receiver may still share its checkpoint with its parent. On `ab`, [a shared checkpoint](AuthoringComposableParsers.md#when-does-a-group-have-its-own-diagnostic) produced the expectation `r` at 1 for both trees. Giving the outer choice a completed right operand recovered `!` at 2. Test both grouping orders, including a reused pair after a fresh run. The application should supply neither checkpoint nor retry order outside the expression.

The second problem persists under perfect type inference. Conversely, a library can fix it with an explicit combinator before it has any new type system support.

#### Can the same helper return either computation?

The sample and its price can each pass through [the same local procedure](https://github.com/e-wrks/cod-seed/blob/7ab1efc22be8e726275d6669b0883768ada5957e/workloads/level-3/cap-forwarding/Quote.cod#L19-L22).

```cod
proc keep(action p:[-> UInt64] with M in G)
    -> action[-> UInt64] with M in G ∀[cap M, const owner G] {
    return p
}
```

The [private caller](https://github.com/e-wrks/cod-seed/tree/7ab1efc22be8e726275d6669b0883768ada5957e/workloads/level-3/cap-forwarding#what-determines-the-price) kept the original quote, replaced the sample's field with a quote at 75 and changed the original price to 119. It then passed the sample through keep. Preview gave 150 before the customer supplied a factor. At ten, billing the saved and fresh quotes gave 1190 and 750. A constant price still required the factor through the Pricing interface.

One attempt combined the requirements of all calls to keep. It charged the preview for the customer's factor. Preserving the substitution at each use let [one procedure serve all four calls](https://github.com/e-wrks/cod-seed/tree/7ab1efc22be8e726275d6669b0883768ada5957e/workloads/level-3/cap-forwarding#cost-of-forwarding). The same body worked at Ordinary and Pricing without invoking either argument.

#### Which arguments have to agree?

A [second private caller](https://github.com/e-wrks/cod-seed/tree/c5b4b2bcf47a0f6ad924d95e0738753eae705f95/workloads/level-3/cap-agreement#what-the-two-procedures-check) forwarded two offers to a selector whose two parameters shared M. Both actions had to establish the same cap. Two distinct caps with equal ceilings failed that test even when the caller had already decided which offer to use. In the generic wrapper, declaring the inputs under independent caps made the inner call invalid. Passing the first input twice worked under that very declaration, including when the unused second argument had a different cap.

The selector [consulted the current policy](https://github.com/e-wrks/cod-seed/tree/c5b4b2bcf47a0f6ad924d95e0738753eae705f95/workloads/level-3/cap-agreement#selection-time-and-billing-time) and returned one action. It never called a price. The saved choices later gave 1190 for the original and 800 for the discount. Reversing the two inputs exchanged the answers. Sharing a cap allows the caller to demand the same interface from either participant. It leaves each method free to calculate its own price.

#### What if the selector is itself an action?

A [generic selector](https://github.com/e-wrks/cod-lang/blob/660ce7d05d288e28d3e7370e033d175751d85ae4/design/ActionReceiverConstraints.md#can-a-generic-helper-invoke-just-one-layer) takes an action with cap M that returns an action with cap N. Its body consists of `return offers()`. The call incurs M's requirements. The customer receives a selection with N's requirements for later invocation. Identifying the two caps would lose the distinction between a customer who can choose an offer and one who can already place the order.

In an [installed comparison](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7839368328), the customer first supplied a tier, selected an offer, changed the catalog and selected again. The seller then raised the first receiver's price to 119. Supplying two units gave 238 for the saved selection and 150 for the new one. The first selection retained its receiver across the catalog edit and read that receiver's updated price. The customer could stop after either selection without supplying units.

That program built a selector with `>>=` and invoked it locally. The installed compiler stopped on the written nested formal. The [private generic helper](https://github.com/e-wrks/cod-seed/tree/7b7f1921693f42d11591927972e1b21864cfa0e2/workloads/level-3/nested-caps#results-from-the-private-compiler) ran the two calls and preserved their separate requirements. A single cap parameter repeated at both layers rejected two distinct caps even when their ceilings matched. A [remaining limit](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7841208508) appears when either cap is written directly in the nested formal.

#### What does a live order retain?

The saved price remembers which receiver to call. A live order must remember how to select a receiver. In the [installed join comparison](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7840609348), the first live order gave 230. After the same catalog and price edits, the saved price gave 238 and the live order gave 150. At three units they gave 357 and 225. Only the live order read the tier again.

The [private Checkout comparison](https://github.com/e-wrks/cod-seed/tree/46d2c6f941d965f9771a3e8006844e338129f360/workloads/level-3/joined-cap#native-results) stored the selector and performed both calls on each invocation. Reversing the seller's policy alone changed the first live charge to 150, just as it did with join. A receiver that copied the seller's original test still charged 230. It had agreed on every answer before the change.

The [explicit Invoice cap](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7842231158) permits tier and units. Adding audit to the declaration made both direct and generic calls require audit even when neither method read it. With a real audit read, alternating the calls under three, seven and the restored three gave 233, 237 and 233. With the earlier explicit lists and no audit supply, the direct call had given 230 while a helper with the same list required audit.

#### What must the customer supply?

What if the helper invokes its parameter? In a [two-charge order](https://github.com/e-wrks/cod-lang/blob/f804509de80e8bfca838dd45327d621e674508ce/design/ActionReceiverConstraints.md#what-must-a-generic-caller-supply), the first invocation has a local item quantity and the second a local box count. An item followed by freight needs no customer supply. Freight followed by an item needs both. The two orders contain exactly the same receivers and installations. A check that combines the two sets too early cannot tell these cases apart. The [invocation rule](https://github.com/e-wrks/cod-lang/blob/f804509de80e8bfca838dd45327d621e674508ce/spec/Calls.md#head-prerequisites-and-implementation-environments) matches each use with its own supplies before combining the remaining obligations.

A [private booter](https://github.com/e-wrks/cod-seed/tree/216b763f7d1e09f498b4ed12d70fa360f3c123e9/workloads/level-3/cap-invocation#customer-matrix) ran one generic order and one generic charge. The item and freight pair gave 47. Reversing them under five units and four boxes gave 79. Two items needed only units and gave 49. Two freight charges needed only boxes and gave 77.

Let the receiver methods return their rates without reading quantities. Keep the declared ceilings. The first two orders now return the same number, 18. Their supply requirements still differ. Across the four orders and four customer environments, the same nine cases pass with either pair of receiver bodies. Change charge itself to return 17 without invoking its argument. All four orders now give 34 with no customer supplies. The difference between invoking a constant computation and merely carrying it survives the generic call.

The [generic client](https://github.com/e-wrks/cod-seed/tree/216b763f7d1e09f498b4ed12d70fa360f3c123e9/workloads/level-3/cap-invocation#costs-and-bounds) used 5,571 bytes of object code. Separate concrete helpers used 8,659. Both requested 16 regional bytes for two receivers. The comparison covers local niladic actions returning UInt64.

[Reentering charge from a composite](examples/BundledOrders.md#can-the-outer-call-promise-an-empty-environment) worked with that same compiler. The composite can promise an empty environment when it supplies every use of its children. [Sharing a child](examples/BundledOrders.md#what-does-sharing-save) reduces the number of receivers needed to represent a computation. Each invocation can still observe different quantities.

#### Does covering the same requirements make two compositions interchangeable?

In this example a [synchronous rejection](https://github.com/e-wrks/cod-seed/tree/7d6f2ab971e9192cc1b3c57954ea9ac09451af6f/workloads/level-3/cap-handler#native-comparison) returns from the activation that installed its handler. In the private trial, the same generic helper ran a saved probe under successive installations. A miss returned 41 from the wrapper. A successful zero reached its addition and gave one. Changing the wrapper's tag made the next miss return 43. Invoking the original probe directly reached the restored outer destination and returned 99. The wrapper read its tag into a local on each entry.

Now let the probe also read a token. [Two wrappers](https://github.com/e-wrks/cod-lang/blob/1ff0aa0ede399ae1926e9c6bf06fe0a48b6d3994/design/ActionReceiverConstraints.md#does-handler-order-matter) divide the work. Feed supplies the token and adds ten on normal return. Guard supplies the rejection destination and adds one on normal return. Each wrapper leaves one requirement for its caller. Either nesting covers both requirements.

Both the [concrete comparison](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7837938026) and [one generic implementation of each helper](https://github.com/e-wrks/cod-seed/tree/a2499c01953e3f646fa9a67876f66f202e4d7102/workloads/level-3/handler-order#what-ran-on-the-private-booter) gave eleven in either order on zero. When the probe rejected, an inner guard returned 41 to feed, which added ten. An outer guard returned 41 to its own caller, bypassing both additions. Even setting the increment in feed to zero left an observable difference. The two cleanups ran in opposite orders. A cap ceiling can establish that an invocation has the required supplies. Exchanging the two wrappers would require a separate argument about control flow and cleanup.

The change of environment is observable during the exit itself. Set the surrounding token to five and let feed install nine. Both rejection bodies read nine. Guard's cleanup read nine inside feed and five outside it. In the latter case feed had already restored the previous binding. The extra reads required an ambient token from the client only when guard was outside feed.

#### When does the fallback run?

In the [fallback example](https://github.com/e-wrks/cod-lang/blob/1ff0aa0ede399ae1926e9c6bf06fe0a48b6d3994/design/ActionReceiverConstraints.md#which-token-reaches-the-fallback), the failing probe reports nine to a synchronous handler. The handler passes that value to a callback supplied by the live caller. The callback invokes a second saved action that reads the current token. Encode the reported token and the new reading as `100 * reported + current`.

The installed comparison with explicit incoming lists gave **909** for `return nextStep(at)` and **905** for `effect return nextStep(at)`. Ordinary return ran the replacement under nine. [Explicit transfer](https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/ResultsAndCleanup.md#explicit-tail-transfer) prepared nine, ran cleanup, restored five and then entered the callback. When cleanup returned 42 instead, both callers received 42. Only the ordinary call entered the replacement. The saved action and the prepared number carry different information across the same exit.

The [private checker](https://github.com/e-wrks/cod-seed/tree/430e2c75cbe85a6b9fc163c73eb3d5fc0de81d5e/workloads/level-3/fallback-entry#supply-at-the-callback-entry) accepted the ordinary callback with no outer five. The transferred call still required it. A first covered ordinary call did not discharge the requirements of a later transfer. In the [argument preparation control](https://github.com/e-wrks/cod-lang/blob/660ce7d05d288e28d3e7370e033d175751d85ae4/design/ActionReceiverConstraints.md#which-token-reaches-the-fallback), preparing the argument printed a marker even on the cancelled path. A caller observing just the final 42 would miss both the preparation effect and the difference in callback entry.

### Is choice closed under composition?

Fix a grammar owner, compatible run and input conventions, and a semantic result type T. Write `Parser[T]` for the class of computations that meet the parser protocol under those conditions. **Closure under choice** means that choosing between any two members produces another member, usable on either side of another choice. The invocation must account for both children's incoming requirements and checked departures. This statement assumes successful construction. It says nothing about whether regrouping changes a diagnostic.

```cod
action left = p <|> q
action right = q <|> r
action rule = left <|> right
```

The two inner choices require a way to combine leaves. The last line requires a way to combine the two **results**. Here q occurs twice. On the `ab` input the corresponding reference visits four leaves, commits at 1 and reports `r` at 1. Each occurrence runs once. For the three-leaf inputs the left and right groupings still disagree on the expected token. Closure permits both programs. Associativity would require agreement under the observations being compared.

The [private compiler experiment](https://github.com/e-wrks/cod-seed/blob/c339295/workloads/level-3/action-receivers/README.md#what-authors-still-pay) used ordinary local `choose` overloads. The standard operator remained unchanged. The same expression selected predicate retry (10, 20) or successful parser false (10) from the receiver types. Independent invocation checkpoints preserved both three-leaf diagnostics after naming the intermediate. Removing the public receiver guarantee still permitted invocation, but the consumer could no longer prove a receiver-specific use.

| Change to the caller | Additional support in the experiment |
| --- | --- |
| Allow both groupings over Step and Choice | Three six-line factories cover Step–Step, Step–Choice and Choice–Step. |
| Combine two completed choices | A fourth six-line definition covers Choice–Choice. |
| Map the left leaf and keep Step–Step available | The trial needed a twelve-line wrapper and two bindings. It replaced Step–Step with Mapped–Step. Keeping both would cost another six-line factory. |
| Receive a named result from another module | A renamed result worked in a 73-line client supplying its own overloads. Selecting both imported factories under one name failed in both declaration orders. |

The count of four factories is an observation for these two receiver types. Even if a fully expanded receiver type grows with every leaf, the stored tree can retain two callable fields per binary node. Neither a change in execution time nor a bound on code size follows from the written type. The open question is whether a client can import one operation and add a new parser without enumerating its possible siblings.

### Which guarantee survives a public result?

Compare `with TextParser` and `with Parser[TextParser]` on the same factory result. The applied promise requires a unique implementation of the canonical head in this interpretation. It publishes the evidence, including Monad and Alternative prerequisites, subject to ordinary visibility. A concrete cap-only result can leave those proofs to the client. In either case check the receiver, modes, access, owner, lifetime and departures independently.

```cod
action changed = twice(x, to_number, to_bit)
action done = changed <|> fallback
```

The [same helper](https://github.com/e-wrks/cod-lang/blob/1cbc9fdd4333540ef7635aa0025435fee6708ac4/design/ActionReceiverConstraints.md#the-single-parameter-test) uses only `Monad[M]`. Fix M to TextParser at the call. Let x succeed with false, to_number map it to `0:UInt64` and to_bit map zero to false. The client with Parser evidence can still choose after both binds. Each continuation must run once and fallback must stay idle. Now assume the client has no independent choice evidence. Weaken the producer’s public promise to the cap alone. The second line must fail there. An implementation that inspects the producer's private body to recover the missing proof would make the experiment inconclusive.

The [earlier receiver comparisons](https://github.com/e-wrks/cod-lang/blob/fd6e1bf/design/CapabilitySelection.md#earlier-receiver-comparisons) tested three interpretations of `Parser[T] → Parser[T] → Parser[T]`. Here T is the semantic result of a successful parse. The receiver types L and R may differ. In the candidate `knowhow` designs, `Parses[L,T]` denotes evidence for an operation on L. It cannot itself be a field holding a parser.

Test a consumer compiled against the public signature of `select_rule`. Its provider can choose either of two parsers at run time. Both meet the same invocation contract. Retain the chosen action, map it from T to U, and combine it with an independently supplied parser of U. The client's grammar should be the same in all three trials.

```cod
action selected = select_rule(config)
action translated = selected <&> convert
action answer = translated <|> fallback
```

| Proposed guarantee | What might establish the next use | A result that would limit the design |
| --- | --- | --- |
| Nominal abstract `Parser[T]` | The producer promises a receiver conforming to the named protocol. The mapped receiver conforms at U. | The consumer needs the private concrete receiver to reach an operation. |
| Independent `Parses[L,T]` proofs | A conditional implementation supplies the operation for each composite of eligible children. An adapter can supply it for an unrelated leaf. | The proof depends on an unexposed L, so a hidden choice can be invoked but cannot participate in a later composition. |
| Both | A constrained implementation uses the nominal operations, and an external implementation can cover a receiver without that parent. | A direct implementation and the one based on conformance compete. The consumer cannot establish a unique interpretation. |

In a second consumer, compose two results under the public `Alternative` requirement itself. Vary whether the required operation declares the callable result alone or also its receiver guarantee. Keep the implementation fixed. Repeating the test after adding a new leaf distinguishes evidence carried by a public operation from a set of special cases known when the client was written. Record which signatures, adapters, proofs and compiled bodies change. The three designs are proposed comparisons. None of the earlier concrete pairings establishes this general result.

### Can requirements distinguish overloads?

The [selection experiment](https://github.com/e-wrks/cod-lang/issues/73) separates the general question from callable syntax. The [seal driver](examples/CapabilitySelection.sh) gives two methods the same positional inputs and varies only what their authors require. E denotes a seal-specific equality head and C an independent ordering head on the same pair of types. The client's order import is renamed. Each method returns a distinct marker, so even a constant body reveals the chosen implementation. The method requesting both knowhow applications is written EC.

| Offered methods | Visible E only, proposed | Visible E and C, proposed |
| --- | --- | --- |
| E, EC | E | EC |
| E, C | E | Ambiguous |
| E, C, EC | E | EC |

If evidence only admits a method, E and EC tie when both apply. Giving precedence to a strict superset of the declared requirements picks EC. The last four controls add D, ordering with the arguments reversed. For E versus CD with all three proofs available, counting requirements picks CD. Inclusion leaves the two methods incomparable. Reversing a comparison is an independent requirement here. Neither ordering head establishes the seal-specific E.

Run `bash papers/examples/CapabilitySelection.sh ../cod-seed` with the [61a41fc](https://github.com/e-wrks/cod-seed/tree/61a41fc) checked booter. Of 22 inputs, the equality-only method ran in both interpretations and each direction of ordering ran independently. One order-only call reported missing evidence. Both compiler commands reported a profile limit on the other 17 inputs, including both source orders. The script's optional second argument selects a compiler. A third argument `candidate` checks the proposed results instead. The [subsequent private compiler](https://github.com/e-wrks/cod-lang/issues/73#issuecomment-7763290400) matched those 22 predictions, including four ambiguities and two missing prerequisites. The tested subset could use one selected operation at a time. The full conditional implementations needed by the public action operator remained outside it.

The [prerequisite trial](https://github.com/e-wrks/cod-lang/blob/f15c630a67bdf4490348cb49e947bd506e176cff/design/CapabilitySelection.md#selection-with-a-single-computation-family) distinguishes two methods with identical input patterns. Given that Parser requires Monad, adding Parser to a signature already requiring Monad makes it more specific. Adding Monad to one already requiring Parser changes nothing. A fallback can prove eligibility without giving the method a stronger signature. The [private experiment](https://github.com/e-wrks/cod-seed/blob/e7ba8814/workloads/level-3/action-contracts/README.md#environment-and-ranking) supplied the expanded sets externally. A [later native comparison](https://github.com/e-wrks/cod-seed/tree/54bf281/workloads/level-3/generic-action-architecture#selection-audit) derived the transitive requirements for unary heads and selected the stronger method in both orders. The general case remains open.

For the [new comparison](https://github.com/e-wrks/cod-lang/blob/4d66362117c28760f29685544f34bcd9c045976e/spec/libraries/Monad.md#choice-and-sequencing-in-the-trial), write `either(p, q)` when the caller wants Boolean retry. In the parser case require `Alternative[M]` for `p <|> q` and retain M and the caller’s choice evidence after a normal result changes type. Count edits to the old clients. The preceding Boolean operator calls are controls for the released behavior. An unrelated conformance on the receiver must leave each selection alone.

### Which demands may change?

Use the [ordering library](https://github.com/e-wrks/cod-lang/blob/ea49095e0877fc0f3da9f057043194ee78b6670c/spec/libraries/Ordering.md#relations-between-the-four-heads) for this comparison. The [relay's own heads](https://github.com/e-wrks/cod-seed/blob/7bc0ded/workloads/level-2/knowhow/Vocabulary.cod) have no such rules.

```cod
knowhow CrossComparable[T,T] reduces to Comparable[T] ∀[T] {
    cross_cmp = cmp
}

knowhow Eq[T] defaults via Comparable[T] ∀[T] {
    proc (==)(a:const T in L, b:const T in R) -> bool
        ∀[const owner L, const owner R] {
        return cmp(a,b) == EQ
    }
}
```

The first declaration is a **constraint reduction**. Matching the diagonal redirects the demand before ordinary selection. The binary head becomes unary with one distinct pattern variable throughout. This pattern is *non-left-linear*. Both occurrences of T must match the same type identity. We cannot solve independent A and B to be equal just to fire the rule. If later substitution could change the answer, the demand stays pending. A rewrite need not reduce expression size. The [acyclic graph of declared relations](https://github.com/e-wrks/cod-lang/blob/ae9b61ecb8939acba95f95d553457a84fd7d4e83/spec/Calls.md#knowhow-relations) supplies a decreasing order on heads for those steps.

The second declaration supplies a **fallback implementation** or **derivation**. It owns an equality body that uses a single prerequisite. Resolve ordinary equality first. Only when none applies can the fallback supply equality. Ambiguity, a failed check or a departure cannot trigger another attempt. [`defaults via`](https://github.com/e-wrks/cod-lang/pull/79) is the chosen working spelling. The [earlier library](https://github.com/e-wrks/cod-seed/blob/1259b0c/booter/library/cod/operators/Vocabulary.cod#L10) spells it `derives from`.

Why does this matter for composition? If a method asks only for Eq, we may be able to supply it through Comparable today and directly tomorrow. Counting that proof as a declared requirement would let the same method change rank when the proof changed. The [scanner comparison](https://github.com/e-wrks/cod-lang/blob/7656c5a508ddeff3bcbcbe76de97d26a646bd73d/design/CapabilitySelection.md#does-the-fallback-change-rank) tests exactly this prediction. At invocation the already selected parser operation may try q after p rejects. It never reruns overload resolution.

### How far can the existing sequencing method go?

The [dependent reader](https://github.com/e-wrks/cod-seed/blob/66b1941/workloads/level-2/callback-transfers/Mapping.cod) composes `count >>= body` and `counted <&> is_empty`. One enclosing rejection handler prevents the mapper from running on a rejected count or short body. The [entry observer](https://github.com/e-wrks/cod-seed/blob/66b1941/workloads/level-2/callback-transfers/check.sh#L119-L127) saw exactly 2, 0 and 4. This is positive evidence for sharing the sequencing method when rejection can leave the invocation directly.

### What does a bound argument contribute?

In a counted parser the upper byte limit can be known when assembling the grammar. The size is still in the input. [BoundPayload.cod](examples/BoundPayload.cod) separates those two times using the [released binding operation](https://github.com/e-wrks/cod-lang/blob/v0.4.0/spec/libraries/Monad.md#binding-one-argument).

```cod
val limit <- 3:UInt64
action frame = size >>= take \ limit
limit <- 1:UInt64
```

The grouping is `size >>= (take \ limit)`. The residual action has one input. Binding saves 3. Each invocation reads the decimal in the current input and passes its value to that residual. The three-byte fixtures all start with a valid decimal. A shortened payload tests the dependent reader. The decimal assertion is a fixture precondition.

Run `../cod-seed/build/checked/bin/cod-booter --run papers/examples/BoundPayload.cod` from this repository. Both installed stages at [1259b0c](https://github.com/e-wrks/cod-seed/commit/1259b0c) checked the source and printed 3, 3, 2. On `2xx` the reader consumed the two payload bytes. On `3xx` it reported a consumed failure at byte 3. A fresh input `1xx` then stopped at byte 2. Naming the residual before the bind gave the same results. In a separate call, `take \ limit \ 2:UInt64` started directly at byte zero and stopped at two. Binding the action `size` itself into the integer slot failed. Removing the input installation also failed, even though construction needs no such binding.

Explicit leading argument binding therefore suffices for this dependency in the installed profile. The test does not establish generic operation evidence for the residual. In the [next grammar](https://github.com/e-wrks/cod-lang/blob/91efb1e/design/ActionReceiverConstraints.md#one-grammar-across-the-library-boundary), require a separately compiled parser bind, ordinary rejection on a malformed length and no entry into the payload reader on that path. Compare the whole production, including any adapters. Keep automatic currying and general applicative application separate.

### The family survives. Does commitment?

The [Megaparsec control](examples/CommittedBind.hs) uses exactly the generic helper in the [OsOP & COP model](https://github.com/e-wrks/cod-effects/blob/ad900fb/papers/OsOP.md#can-a-general-helper-keep-a-more-specific-promise). The helper sees only `Monad`. The caller uses choice on its result.

```haskell
twice :: Monad m => m a -> (a -> m b) -> (b -> m c) -> m c
twice p k h = p >>= k >>= h
```

The left operand is `twice (letter 10 'a') (\_ -> letter 20 'r') pure`. The fallback is `letter 30 'a'`. Record each visit outside parser rollback as a pair of marker and entry offset. Run `runghc -Wall -Werror -package=megaparsec-9.8.3 papers/examples/CommittedBind.hs`. With GHC 9.10.3 we observed the following.

| Input and choice | Answer | Final cursor | Visits |
| --- | --- | ---: | --- |
| `ar`, ordinary | `r` | 2 | (10,0), (20,1) |
| `ab`, ordinary | failure at 1 | 1 | (10,0), (20,1) |
| `ab`, `try` around the entire left | `a` | 1 | (10,0), (20,1), (30,0) |

The last two rows have the same final cursor. Only the last permits retry, and the fallback must start at zero. A comparison of the cursor alone would miss both obligations. A type that still supports choice after `twice` makes both expressions available. The library must also implement the difference between them.

In a [private CoD trial](https://github.com/e-wrks/cod-seed/tree/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind#what-the-compiler-executes), a single imported `twice` used only `Monad[M]`. Its [caller](https://github.com/e-wrks/cod-seed/blob/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind/Reader.cod#L93-L108) placed a choice on each side of the helper. On input `r` two readers missed. The fallback consumed r at 0. Change the second reader to succeed empty with false. Now the first continuation consumed r at 0 and delivered zero. The second returned false at 1 and the fallback stayed idle. In both runs the cursor finished at 1.

The [parser bind](https://github.com/e-wrks/cod-seed/blob/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind/Bind.inc#L7-L24) calls a [library procedure](https://github.com/e-wrks/cod-seed/blob/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind/Boundary.inc#L17-L21) that guards each step against rejection and preserves consumption across the continuation. On `ab`, [ordinary nesting](https://github.com/e-wrks/cod-seed/blob/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind/verify.py#L74-L75) lost commitment even with synchronous rejection. The outer choice restored its entry and the fallback consumed a at 0. The correct trace stops after the miss on r at 1. Passing a failed reader's placeholder scalar to the next step changed [68 of 96 traces](https://github.com/e-wrks/cod-seed/tree/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind#where-rejection-stops). These are distinct failures. Preventing the unwanted call leaves the library responsible for carrying earlier progress across a later miss.

The [attempted cases](https://github.com/e-wrks/cod-seed/tree/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind#scope-of-the-96-observations) used 43 lines of test support with both choices prepared. A 20-line wrapper invoked the outer choice explicitly. Both recovered the correct entry position. The experiment used the earlier nominal markers, scalar intermediates and local delivery cells. [A borrowed record](https://github.com/e-wrks/cod-seed/tree/ea04010609c25506a8b3513188453942e012c473/workloads/level-3/shared-bind#evidence-lifetime-and-limits) still blocked the generic bind. Test a parser-valued continuation requiring `join` separately.

### Where can the caller stop?

There is another way to increase depth. Keep the public invocation type fixed and let a receiver call two smaller computations. In [a loop-built order](examples/BundledOrders.md), every iteration stores the previous selection in a new bundle. Assembly through 64 layers ran no price calculation. A single call then entered the nested computations. At depth two, successive quantities of five, nine and five gave 102, 146 and 102. The same plan observed an edit to both product rates and gave 162. This example uses concrete incoming lists on the installed checked booter.

In the [two-market example](examples/DeferredChoices.md), a selector returns a ready pricing policy. Calling just the selector fixes the market. Tier and quantity can be supplied later, even after the market installation has expired. One client composes the saved policy with a fee. The other uses `join` to repeat the selection on demand. Under identical supplies the two clients computed 1151 and 751. Preserving an action through a return has an observable consequence even before we consider how to represent its cap.

Could a generic bind pass a selected action through a continuation without running it? In [a private CoD trial](https://github.com/e-wrks/cod-seed/blob/d23483376451b60abf0fc1d8a7ef1f222ab74376/workloads/level-3/action-intermediate/Forward.cod#L18-L37), the same action occupied both intermediate and final result positions. Discarding it required no price factor. In [another run](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7831584188), the continuation invoked its argument under factor 2, got 230 and returned the selection. Its caller invoked it again under factor 10 and got 1150. Both calls used the same receiver. Removing the later supply failed checking even though the continuation had supplied the first call.

An earlier [private build](https://github.com/e-wrks/cod-seed/tree/d23483376451b60abf0fc1d8a7ef1f222ab74376/workloads/level-3/action-intermediate#what-each-compiler-establishes) lost that obligation through `join` and returned zero on a missing supply. The corrected checker preserved the requirement when passing the action and checked its supply at invocation. These trials use nominal declarations and inferred requirements. The [empty cap comparison](#when-is-a-symbol-required) checks a local receiver calling a field. Admission of a continuation passed to the generic bind remains open.

The [two-stage comparison](examples/DeferredChoices.md#what-did-the-private-compiler-preserve) exposed a checking error. The earlier inferred compiler lost a returned plan’s incoming requirements and accepted calls with missing supplies. Both private corrections passed eight generic returns of the same selector. The [three-stage caller](examples/ThreeStops.md) asks a different question. Can one catalog let the client commit to the market now, the quote later and the quantity only at the final call?

The [private three-stage trial](examples/ThreeStops.md#does-one-catalog-suffice) lets the caller stop at either selection. Each return preserves a receiver and the requirements of the next invocation. Saving the quote after one join exposes an error that a fully supplied order conceals. An early build returned zero when the caller omitted quantity at the last call. The correction rejects that call and still accepts the caller that saves the quote without invoking it. This establishes the distinction for inferred requirements on local niladic actions sharing one owner.

### What must the next continuation accept?

A reader delivers a saved offset and a loan of one tree. Its cleanup switches the reader to another tree. The next action needs the offset as it was at return and the selected tree as it is now. In a [private ordinary bind](https://github.com/e-wrks/cod-seed/tree/d62c26390523230d66e8c246ed2386b2e9f079d3/workloads/level-3/view-bind#native-paths), the producer initialized three lexical words. The continuation borrowed the record synchronously. Save a first result, run the bind, change the first tree and inspect the saved result, then run the bind again. The three scores were [75, 119, 75](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7830339878). The middle score combines 100 for the first tree, ten times the saved offset 1 and the current field 9.

The trial required a [change of formal mode](https://github.com/e-wrks/cod-seed/blob/d62c26390523230d66e8c246ed2386b2e9f079d3/workloads/level-3/view-bind/cases.py#L134-L138) in three places. That declaration then rejected the ordinary scalar client. A single caller needs both modes in `(read >>= score) >>= scale`. The first continuation borrows a fresh Hit. The second takes the score by value.

The [design decision](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7841770330) puts the obligation on one implementation of `Monad[M]`. A provider supporting only scalar arguments cannot meet it. Asking for extra evidence at the first step would move the distinction into each generic caller. The [proposed method](https://github.com/e-wrks/cod-lang/blob/1cbc9fdd4333540ef7635aa0025435fee6708ac4/spec/libraries/Monad.md#proposed-capabilities-for-composition) instead separates the result that arrives from the argument the continuation requires.

```cod
export knowhow Monad[cap M] {
    export proc (>>=)(
        action x:[-> A] with M throwing X in G,
        ∃[arg P, A -> P] action k:[P -> B] with M throwing Y in G)
        -> action[-> B] with M throwing X | Y in G
        ∀[view A, view B, X, Y, owner G]
}
```

At construction, k supplies P through its actual signature. P describes one complete formal, including mode, access, owner dependencies and any callable contract. The [passability check](https://github.com/e-wrks/cod-lang/blob/1cbc9fdd4333540ef7635aa0025435fee6708ac4/spec/Calls.md#passability-at-an-action-parameter) asks whether every delivery admitted by A can supply P under ordinary argument rules. The caller cannot choose P separately. Storing k preserves that particular formal. A second continuation has its own witness.

At invocation, the Ordinary receiver can express the handoff in two lines.

```cod
view a:A := self.first()
return self.next(a)
```

The [view kind](https://github.com/e-wrks/cod-lang/blob/1cbc9fdd4333540ef7635aa0025435fee6708ac4/spec/Storage.md#results-admitted-by-the-view-kind) admits results that can be received without losing their declared modes. CoD's `:=` introduces [fresh lexical bindings](https://github.com/e-wrks/cod-lang/blob/1cbc9fdd4333540ef7635aa0025435fee6708ac4/spec/ResultsAndCleanup.md#reception-under-a-view-binder) from one invocation. In the [β-reduction example](#what-does-β-reduction-substitute), the mathematical notation `e[a := d]` describes how the body uses that delivery. Two occurrences of `a` can refer to the same bindings without copying a lexical record. At `self.next(a)`, the formal P determines whether the continuation reads bits, borrows a target or lexical record, or receives a callable selection. The proof `A -> P` licenses that application. It neither evaluates a term nor extends the lifetime of a borrowed slot.

For the counter, a loan of the surviving target can escape. A loan of the snapshot slot must fail. The [local safety argument](https://github.com/e-wrks/cod-lang/blob/1cbc9fdd4333540ef7635aa0025435fee6708ac4/design/ActionReceiverConstraints.md#which-loan-survives-the-bind) assumes ordinary checking tracks each dependency through every exit.

#### What did the two increments change?

Start a counter at 41. A producer lends it with writable access. One continuation increments a local value. Another increments the target it receives. Both can take the same source, yet their formals differ. In an [installed ordinary control](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7841897617) we called them in that order and inspected the counter after each call.

| Reception | First answer | Counter | Second answer | Counter |
| --- | ---: | ---: | ---: | ---: |
| Retain the loan | 42 | 41 | 42 | 42 |
| Take a local copy instead | 42 | 41 | 42 | 41 |

The copy changed the second target without changing either answer. With a readonly producer the value call still worked and the writable call failed checking. In the [two-continuation proposal](https://github.com/e-wrks/cod-lang/blob/1cbc9fdd4333540ef7635aa0025435fee6708ac4/design/ActionReceiverConstraints.md#can-two-continuations-take-different-arguments), the independent checks are `A -> P` and `A -> Q`. Choosing the value branch at every observed execution cannot justify the other branch.

In [the mixed chain](https://github.com/e-wrks/cod-lang/blob/f9c15b3a2fafc3b86823b075056a208f5e943e4b/design/ActionReceiverConstraints.md#can-one-monad-handle-a-view-and-a-value-in-the-same-chain), `twice(read, score, scale)` checks `Hit[G]` against `view const Hit[G]`, then `UInt64` against the value formal. An [ordinary comparison](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7842277702) produced 1150 then 750 with explicit calls. Its producer received the selected tree as an additional argument. Each tree carried a distinct number. The answers alone could therefore come from a snapshot.

In a [private trial](https://github.com/e-wrks/cod-seed/tree/5810ea34495626eadd4460033afa156d87d520c3/workloads/level-3/bind-passability), one Ordinary implementation stored the selected actions and evaluated `self.next(self.first())` at each step. Construction entered no child. The chain gave 1150 then 750. Failure in producer cleanup preserved 41 and skipped both continuations. To test identity, set the observed fields of both trees to five. After moving the backing, changing only the comparison target changed the scaled score of the same saved Hit from 150 to 1150. A substitution that preserved only the observed field value would miss this distinction.

The [review](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7843806832) covers a private encoding of the argument relation. The exact ∃ declaration, named generic reception and writable loan handoff remain open. A [second test](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7843812872) holds the producer and final result types fixed. The same UInt8 delivery can supply a UInt8 or a UInt64 parameter. That UInt64 continuation also processes a batch larger than a byte. Changing its formal to match the first producer would lose the second use.

For [the next experiment](https://github.com/e-wrks/cod-effects/issues/27), keep the existing client and the explicit-call comparator. Measure changes to complete grammar productions separately from library support. Record prepared receiver counts, retained storage, per-run allocations and compile cost as the chain grows. A new implementation must preserve the receiver selected before a rebind, authority and cleanup on construction failure, and dynamic restoration across rejection, reentry and a real exception. Hold the producer interface fixed and vary which receiver it returns. Compare an explicit reference result, a callable-only result and a receiver-constrained action. These are proposed tests.

## How does a pure function compose with an effectful expression?

The source signature determines what is left for the caller to supply. For an existing value, two functions compose directly. In the example, `filing_batch` maps a report ID to a batch and `shelf_for_batch` maps that batch to a shelf.

```cod
(shelf_for_batch · filing_batch)(id)
```

For unary functions, `(g · f)(x)` computes `g(f(x))`. The same operator can compose a function with a unary action. If `reporting` needs a booking outcome, the composite still accepts that argument. For an action that already has all its inputs, mapping transforms the normal result of the niladic invocation. [Operation families](https://github.com/e-wrks/cod-lang/blob/c4f6aaf536adbeb35b9870224290439e82a8a620/spec/libraries/Monad.md#operation-families)

```cod
# One argument remains at invocation.
action shelved = (shelf_for_batch · filing_batch) · reporting

# All inputs are already selected.
action ready = shipment(request, limit, report) <&> filing_batch <&> shelf_for_batch
```

Calling `shelved(outcome)` or `ready()` on a successful path issues one report and computes its shelf. Only the second action has to obtain a quote. If quotation fails, the original exception reaches the caller and neither mapper runs. A normal report ID of 171080 gives shelf 17. [Action definitions](../applications/monad/shipping.cod) · [Filing functions](../applications/monad/audit.cod)

**What happens when the source returns false?** A [Boolean control](https://github.com/e-wrks/cod-seed/blob/53bc42559a6080b0a913eafbac897a4085a90994/workloads/level-2/monad-action-mapping/__main__.cod) selects the same source for `source <&> map_decision` and `both(source, policy)`. The source prints 10 on each call and returns false. The [mapper](https://github.com/e-wrks/cod-seed/blob/53bc42559a6080b0a913eafbac897a4085a90994/workloads/level-2/monad-action-mapping/ReadyMapper.cod) assigns 41 to false. The policy would print 50 and return true. After a preparation marker of 1 the observed trace is `10 41 10 0`. The first invocation passes false to the mapper. The second skips the policy. The distinction comes from the [two library bodies](https://github.com/e-wrks/cod-seed/blob/53bc42559a6080b0a913eafbac897a4085a90994/booter/library/monad/__modu__.cod). The type of the source alone cannot decide what to do with its result.

**What can be substituted?** For a ready action `p` and total, observationally pure functions `f` and `g`, compare `p <&> f <&> g` with `p <&> (g · f)`. Once prepared with the same selections, each calls `p` once and applies `f` then `g` on success. The [explicit-call comparator](../applications/monad/demo.cod) checks the analogous two-stage and composed transformations on a unary reporting receiver. Each evaluation issues one report and yields shelf 17. Preparation can still distinguish the constructions. Even an identity map can exhaust its owner after the original receiver has been prepared. [Mapping laws and budget observations](../applications/monad/protocol.md#functor-and-the-mapped-receiver-type)

## When can the surrounding expression itself be a value?

A pure mapper determines what to do with **one** normal result. An effect can also give the surrounding context a choice about **how many** results to use. Let `E[x]` stand for the part of an expression that files an outcome `x` and returns its batch. A policy can decline, try one outcome, or try two and keep the greater batch. The quote precedes the choice. Duplicating the entire expression would duplicate the quote. Reusing just E gives the policy two independent answers to compare.

In the ordinary-CoD program the caller writes E as a `here` body. At either pointer width the two-shot case prints `21 33 271 33 172 271`. There is one quote (21), two filings (33), and a separate return to the policy for each batch (271 and 172). The final 271 is the policy’s answer. This is a procedural observation of a compositional distinction: replacing the whole expression by a second evaluation changes the trace even when the final batch agrees. [Executable example](../applications/monad/demo.cod)

In the lambda calculus account, a delimiter identifies how much of E to capture. `shift` makes that delimited evaluation context available as a function. In a separate hypothesis about direct-style control, the compiler would expose the corresponding remainder as an `action[A -> R] … in O`. The author could pass it as a value, map over its result, or call it twice. The type names the input and the answer. The receiver and its owner explain what can be retained. The invocation contract identifies what a later caller must supply. The capture site and its delimiter must still determine which context becomes that receiver. A reader who sees only the action type cannot infer that boundary. [Action protocol](../applications/monad/protocol.md#the-invocation-contract)

We can put the two accounts side by side at the decision point. In calculus notation the author writes `reset(let x = shift k. policy(k) in file(x))`. The `let` tells us that `file` is the pending context. The `reset` tells us where that context ends. In a CoD program with an explicit remainder the policy can instead be handed a value with the readable contract `action[BookingOutcome -> FilingBatch] from (@report_base, @print) in O`. It may map a pure shelf rule over that value or apply it to each candidate outcome. To give the *direct-style* CoD author the same facility, the compiler must capture precisely the indicated context and restore its boundary on every resumption. That last condition matters even when every input and answer has the same type.

## Which equivalence could we establish?

We use **reduction** for a directed step and **normalization** for reaching a specified normal form. **Conversion** allows the chosen equations in either direction. A claim of **definitional equality** must specify what the system equates by definition. For the proposed generic helper the following distinctions matter. The formulas are mathematical notation.

| Expression or judgment | What changes |
| --- | --- |
| `(λx.e) v → e[x := v]` | Call-by-value β substitutes the evaluated argument into the body, avoiding capture. |
| `A -> P` in `∃[arg P, A -> P]` | A static judgment checks whether the continuation can accept each permitted delivery. There is no reduction step here. |
| `(ΛA.e)[T] → e[A := T]` | Type application to a polymorphic term in System F still produces a term. |
| Given `f : ∀A.τ`, infer `f[T] : τ[A := T]` | ∀-elimination instantiates the type without needing the body of f. |
| `(λA:Type. Pair[A,A]) T → Pair[T,T]` | Type-operator β in System Fω computes a type. |

The [System F typing rule](https://www.cl.cam.ac.uk/teaching/1718/L28/01-lambda-notes.pdf#page=13) helps explain explicit arguments. It leaves inference open. A dependent result in the reader motivates asking what type structure is needed. It does not by itself require [general type operators](https://pauillac.inria.fr/~remy/mpri/cours-fomega.pdf#page=11).

In the [sequencing laws](#which-bind-has-the-monad-laws) η names the monadic unit. Here **η-equivalence** compares f with the wrapper `λx. f x`. Even when x is absent from the free variables of f, constructing the wrapper can consume the last space in its owner. To justify eliminating the wrapper, compare receiver binding, effects, cleanup and the next allocation.

Start with call-by-value `shift/reset`, one kind of delimiter that can nest, and a fixed answer type R. Let D mark a delimiter and E the evaluation context between the operation and its nearest D. The reference calculus specifies the following reduction. These names are mathematical notation.

```text
D[E[shift h]]  →  D[h(k)]
k(v)           =  D[E[v]]
D[value]       →  value
```

This equation explains three observable behaviors. The handler may return without running E. Each call to k starts at the same hole with its supplied value and returns an answer to that call site. Reinstalling D around E matters when E captures again. A second decision in the resumed filing must find the reinstated boundary. A direct application of a saved function tests only part of the equation. [Biernacka, Biernacki and Danvy, *An Operational Foundation for Delimited Continuations in the CPS Hierarchy*](https://arxiv.org/abs/cs/0508048)

For a hole accepting A, the candidate CoD view is `action[A -> R] … in O`. In a fused module world, the compiler could represent the pending caller operations as concrete receiver ADTs with typed fields for their live inputs. At the decision it would expose the frames up to D, including pending work in callers above the library containing the decision. A reusable suffix can share immutable control structure. Each invocation needs its own progress; live mutable business data continues to follow the owner’s ordinary aliasing rules. The compiler knows the possible frame *types*. Recursion and input data still determine how many frame *instances* are live.

The first proof target is an operational correspondence in both directions for the fixed-answer fragment. Translate a delimited capture into such a receiver, and read back each generated frame as its evaluation context. Each capture, resumption and return should preserve its types and the sequence of visible operations up to internal dispatch steps. Compare fragments with the same lifetime and state rules. For finite CoD owner budgets, include source-visible construction and refusal on both sides. An unrestricted lambda calculus with unobservable allocation would answer a different question. Typed encodings between delimited control, monadic reflection and effect handlers depend on the particular calculi and type systems. [Forster, Kammar, Lindley and Pretnar, *On the Expressive Power of User-Defined Effects*](https://doi.org/10.1017/S0956796819000121)

### Which part does a loop exit realize?

Consider a game inside an application event loop. One button ends the game with score 42. Another closes the window. Both are dispatched through the same helper. The CoD forms install `@endGame:here (GameResult) -> ⊥` in the game and `@quitApp:here () -> ⊥` in the application. Their single-brace bodies immediately return from their respective supplying activations. The score is the *game's answer*. At the call to `behave @endGame(42)`, the helper receives no value. [Scoped exit contract](https://github.com/e-wrks/cod-lang/blob/c4f6aaf536adbeb35b9870224290439e82a8a620/spec/Calls.md#bottom-returning-here-symbols)

Start with the abortive fragment. Write `prompt_p(t)` for a tagged delimiter whose handler returns its argument, and `abort_p(v)` for an exit carrying an evaluated payload. In the following rule, E is a synchronous evaluation context containing no intervening prompt with tag p. It can contain differently tagged prompts. K is the context outside the selected prompt.

```text
K[prompt_p(E[abort_p(v)])]  →  K[v]
```

For a single delimiter this is the `shift` reduction above with a handler that ignores k and returns v. Tags make it possible to distinguish the application prompt from the game prompt. Match each active `prompt_p` with a call to a CoD procedure that installs p and immediately returns the exit payload on invocation. Its ordinary return must also agree with the prompt's normal answer. A call inside E that needs to abort invokes the symbol. Under this translation each intervening ordinary call adds one pending frame on either side. A nested installation of p hides the preceding p on both sides. A nested installation of q leaves p selected. Thus at an exit the same suffix is discarded and the same K receives v. Conversely, for programs built by these clauses, reading the installing activations as prompts and the two exit bodies as aborts reconstructs that step. This local correspondence assumes live, well-bracketed installations, no replay, an immediate outward return, and successful payload preparation and cleanup. The checked bottom type alone also admits throwing and divergence. [Tagged prompts and aborts in the Racket reference](https://docs.racket-lang.org/reference/cont.html)

| A deep helper requests | Predicted observation with a cleanup marker in each loop |
| --- | --- |
| End the inner of two games with 42 | Inner cleanup, outer game receives 42. A second end-game request reaches the restored outer installation. |
| Quit the application from inside a game | Game cleanup, then application cleanup. The pending scoreboard update is skipped. |

The [executable reference](examples/ScopedLoopExits.hs) uses GHC’s tagged prompts for these two selections. The nested game prints `inner 42`, then the restored outer game delivers `score 43`, followed by `after app`. Window close prints only `after app`. The program checks these traces independently of CoD and also checks the two-resumption result below. Run it with `ghc -Wall -Werror ScopedLoopExits.hs -o scoped-loop-exits && ./scoped-loop-exits` from `papers/examples/` using GHC 9.10.3.

Cleanup is an additional CoD observation. A comparison that records it must equip the reference context with the same ordered cleanup actions. A failure escaping cleanup is a different outcome and falls outside the successful reduction. The [CoD loop tests](https://github.com/e-wrks/cod-effects/issues/5) exercised both exits, ordered cleanup and a cleanup failure replacing a pending score. They cover the abortive case.

In this fragment the suspended suffix is used **zero times**. For a separating example, `D[1 + shift (λk. k(2) + k(3))]` has answer 7. The two invocations of k return 3 and 4 to the handler. The immediate loop exit exposes no k with which to do that. The paper's construction using explicit frames can be evaluated separately on resumption, delimiter reinstatement and higher-order answers. Full equivalence still requires the two-way argument for that larger fragment.

### A machine for the fixed-answer fragment

Use two sequences. K contains the pending ordinary operations up to the current delimiter. M contains the suspended outer segments, including where each invocation should return its answer. For a hole of type A, write `K : A ⇒ R` when plugging in an A completes that segment with an R. The empty segment has type `R ⇒ R`. A stored resumption holds only the selected K. An invocation supplies a new return destination in M. In a pure, single-delimiter, fixed-R world, the four control transitions are:

| Event | Next operation | Current segment | Outer segments |
| --- | --- | --- | --- |
| Enter D around body b | Evaluate b | empty | Push the current K on M |
| Capture with handler h under D | Evaluate h with the saved K as its argument | empty | Keep M |
| Invoke saved S with v, from caller segment C | Deliver v to the first frame of S | S | Push C on the current M |
| Finish an empty segment with r | Deliver r to the popped segment, or finish at the outermost return | popped segment | Remaining M |

Ordinary evaluation pushes a frame for pending work and pops it when its input arrives. Only capture inside an active delimiter is admitted. A resumption keeps S intact across calls. Its concrete ADT can share a read-only list of frame descriptions; execution advances a per-call cursor. Storing M alongside S and restoring both on each invocation would send the answer to the original caller and lose the policy’s comparison of its two answers.

**Why these transitions correspond to the equation.** Read a segment back by plugging the current expression into each frame, innermost first. Read M back by wrapping the completed inner expression in D before plugging it into the next outer segment. An ordinary evaluation frame then decodes to one ordinary evaluation context. Entering D changes the decomposition of the same term. At capture, the source replaces precisely those frames in K by the value `λv. D[E[v]]` and evaluates the handler under D. At invocation, pushing C gives exactly `C[D[E[v]]]` inside the caller’s enclosing delimiters. Finishing the segment accounts for the reduction `D[r] → r`. Conversely, decompose a closed, well-typed source redex at its nearest delimiter: its inner frames identify K, and the remaining nested contexts identify M. The matching machine step is determined up to ordinary frame bookkeeping. This gives a simulation argument for the four control rules, assuming the usual call-by-value correspondence for ordinary expressions. It covers readback of compiler-generated frames. A claim about *arbitrary* CoD clients observing the representation or the owner’s capacity would require a stronger theorem.

Two hand reductions distinguish choices that the shipping trace alone leaves open. The following is calculus notation. Integer addition evaluates its operands left to right.

```text
D[let x = shift k. (k(1) + k(2))
  in x + (shift j. 10)]
```

Here `k(v) = D[v + (shift j. 10)]`. The inner decision discards the pending addition, so each invocation returns 10 to the first handler. The result is **20**. If invocation merely splices the frames into the handler’s computation, the first inner decision can also discard the addition waiting to invoke k a second time. That machine returns **10**. An implementation that runs a stored suffix twice can still fail this test.

```text
f = D[let x = shift k. (λn. (k(n))(1))
      in (λm. x + m)]
(f(3), f(8))
```

Choose the fixed answer type R to be `Int → Int`. Each `k(n)` returns the function `λm. n + m` into its *current* invocation. The pair is **(4, 9)**, after the original handler has returned. No answer-type change is needed. A live `here` supplier covers the earlier shipping run. This term needs its saved receiver to survive the activation that created it. In the CoD interpretation the receiver must be retained in a suitable live O, with every retained field valid there. The lexical action through which it is called may be freshly borrowed from that receiver.

### What does explicit tail transfer prove?

On the first call to k in `k(2) + k(3)`, the handler still owes a second call and an addition. A generated executor can retire the procedure that starts the first call **once it has saved that pending work**. The working CoD specification gives [`effect return`](https://github.com/e-wrks/cod-lang/blob/c4f6aaf536adbeb35b9870224290439e82a8a620/spec/ResultsAndCleanup.md#explicit-tail-transfer) a precise role here. It prepares the call, runs cleanup, restores local installations and, if the transfer survives, retires the activation before entering the selected target. An accepted chain uses bounded control stack.

**A local correspondence.** Fix the machine above, with answer R. Represent its states by typed data in a live owner and let each generated procedure deliver R to the same final destination. Assume faithful representations of values and frames, successful and observationally silent dispatch and cleanup, and identical observable allocation behavior. Every value needed after a transfer must survive it. In particular, no state borrows a departing local. Write `C :: M` for pushing the current caller segment C on the outer stack.

```text
machine    Invoke(S, v, C, M)  →  Deliver(v, S, C :: M)
executor   invoke(S, v, C, M)  =  effect return deliver(v, S, push(C, M))
```

Here `push` constructs the explicit state before the activation retires. The executor’s return destination stays fixed. The *simulated* destination for this invocation of S is C. S remains available for another invocation. When S finishes with r, the machine pops C and continues with r there. A capture inside S sees its own segment up to the reinstated delimiter. This is the distinction between a context and a meta-context in [Biernacka, Biernacki and Danvy, Figure 8](https://arxiv.org/pdf/cs/0508048#page=14).

Relate each machine state to entry at its generated procedure with those state components. For the displayed step, preparing the target preserves S and v and installs C at the head of the new M. Retirement contributes no observation under the hypotheses. Entry at `deliver` therefore reestablishes the relation. Entering D similarly saves K on M and starts with an empty segment. Capture gives K to the handler and starts it with an empty segment on the *same* M. Delivering to an empty segment pops M or returns the final r.

Conversely, inspect the branch taken at a generated entry and read back the arguments at the next entry. Each of the four branches determines the corresponding machine transition. In particular, the new head of M in the displayed step must be the caller at **invocation**, even if S was saved with a different outer stack. Assuming the ordinary expression steps correspond, induction on finite runs gives matching answers and traces up to the internal dispatch steps. This argument assumes the source frames have already been identified. It gives no way to extract an unknown frame from the middle of an ordinary procedure.

**Reading the transfer as delimited control.** Use a separate delimiter around one executor step. Its fixed answer is `Done(R) | Next(State)`. F is the evaluation context up to the nearest driver delimiter. The simulated program’s K and M are data in the prepared successor s′.

```text
D[F[shift (λignored. Next(s′))]]  →  D[Next(s′)]  →  Next(s′)
D[Done(r)]                       →  Done(r)
```

Outside D, the driver starts a fresh step on s′ or delivers r. The driver uses its own captured context **zero times**, even when the simulated program uses a saved segment twice. For example, F can simply wrap an ordinary answer in `Done`. The tagged answer here belongs to the driver alone. This construction leaves the simulated program’s answer type fixed. A claim about space on the reference side additionally requires a loop or proper tail calls in the driver.

The [executable comparison](examples/TailTransfer.hs) runs the two integer terms against Haskell `shift/reset` and the explicit machine with this driver. Two faulty variants isolate the obligations.

| Term | Direct reference | Push C on M | Drop C | Splice C after S |
| --- | ---: | ---: | ---: | ---: |
| Two uses of the addition context | 7 | 7 | 3 | 7 |
| Capture during resumption | 20 | 20 | 10 | 10 |

Dropping C loses the second invocation. Splicing happens to work for ordinary addition. In the nested case the inner capture can then discard the caller’s pending addition as well.

Run `runghc papers/examples/TailTransfer.hs` from the repository root. The program also compares the direct reference with the machine that pushes C for every term of height at most three over three leaves (1, the two-use handler and the abort returning 10), unary reset and binary addition. Each term runs under an outer reset. With leaves at height zero the counts satisfy `n(0) = 3` and `n(h+1) = 3 + n(h) + n(h)²`. All 59,295 answers agreed with GHC 9.10.3. These are integer reference calculations. The CoD implementation, stack measurements and higher-order answer case remain to be demonstrated.

### What can the library do on its own?

If a filing program is already data, the library has a route to delimited control in its own language. Let a decision node describe the requested choice, a sequencing node hold the pending stage, and a policy node mark a boundary. The interpreter advances through those nodes. On a choice it hands the pending segment to the policy as a callable receiver. An application can compose library vocabulary with the proposed `>>=` and invoke the result. The interpreter has every frame that the construction above requires as long as **every operation that can capture is represented in that vocabulary**. A leaf may still call an ordinary CoD procedure to perform a completed external effect.

Move just the choice into an ordinary procedure that computes `filing_batch(record_booking(order, choose(quote)))`. Its caller can see the procedure’s result and declared effects. An interpreter outside the leaf cannot derive the two pending calls from that interface. The direct-style claim requires the compiler to transform participating procedures, or the procedure author to expose the remainder explicitly. This distinction is testable with the same policy and archive: put the choice first in the composed action graph, then inside a separately authored helper, and compare both against the explicit caller from the executable. A whole-world translation is a plausible implementation. Establishing that it works would still leave the separate question of a *local*, type-preserving translation available to a library author.

### From the calculus to an application contract

The machine suggests a narrow language boundary. A library could declare that a particular operation, such as choosing a filing outcome, offers its caller’s remainder to a policy installed for that decision. The provider receives a typed action for the remainder. An ordinary read of `@report_base` only needs the current value. Likewise an ordinary `throwing` declaration describes a possible checked exit. Neither declaration identifies a capture point or its delimiter. Source spelling for marking the participating operation and installing its boundary is open. Fused-world preparation can discover the intervening CoD call paths, including a helper unaware of the policy’s implementation. A foreign frame needs its own cooperative control protocol before it could participate in capture.

Two CoD cases should drive the design.

- **Dynamic bindings on resumption.** The policy installs destination B before calling the saved action. If the suffix reads a free `@report_base`, the ordinary action contract supplies B. Now put an installation of destination A *inside* D around the capture point. The captured dynamic extent would need to reestablish A for the corresponding part of the suffix, then restore B when the call returns or throws. Move A just *outside* D and repeat. The two placements distinguish a captured dynamic binding from an incoming `from` requirement. Which dynamic installations can be retained past their supplying scope depends on their storage and lifetime.
- **Cleanup and ownership.** A booking may have an exclusive resource with one remaining release. Calling a suffix twice must preserve that obligation. First admit captures over independent bits and repeatable operations on live shared targets. Then distinguish acquiring a fresh resource *after* resumption (one acquisition and cleanup per invocation) from holding one *before* capture. A spent holder or an expired `here` activation cannot be recreated by another call. A restricted one-shot view, a scoped multi-shot view, or a diagnostic at capture are alternatives for particular inputs. The choice for general CoD remains open. The [charter](https://github.com/e-wrks/cod-lang/blob/main/design/Manifesto.md#62-续延与持久执行边界) calls for explicit decisions on resumption and resource ownership.

An additional counterexample concerns **who pays for a saved segment**. A source capture with no observable allocation could succeed even when O has no remaining capacity. Materializing it as a new, charged ADT in O could instead raise a capacity error before the handler chooses zero shots. To claim equivalence at finite budgets, either make the construction part of both programs’ semantics or establish that the proposed private representation has equivalent observable resource behavior. Ordinary `<$>` composition already has an observable allocation in the prototype. Applying the same rule to implicit capture is a design decision. This is independent of how many times the saved segment can be called. [Budget discriminator](../applications/monad/protocol.md#functor-and-the-mapped-receiver-type)

### Beyond one fixed answer type

| Generalization | A case that distinguishes it | What the action account would need |
| --- | --- | --- |
| Multiple prompt identities | In `D_p[100 + D_q[10 + shift_p k. 7]]` both prompts return an integer. Capturing to p and discarding its suffix returns **7**. Stopping at the nearer q gives **107**. | Split at the matching prompt identity, package intervening delimiters along with their segments, and reinstall them in order on resumption. A nominal effect family shared by two installations cannot distinguish fresh prompt instances on its own. |
| Answer-type modification | `D[3 + (shift k. k)]` returns a function. Applying it to 4 yields **7**. The arithmetic context ordinarily completes with an integer. | The capture-site judgment must relate the answer expected before capture to the answer delivered by the handler. Alternatives include tracking both answer types or translating to typed, generative prompts. The signature of the returned action alone cannot type the surrounding change. [Kobori, Kameyama and Kiselyov](https://arxiv.org/abs/1606.06379) |
| Shared mutable state across shots | A retained counter starts at 0. A suffix that increments it and returns its value yields **1, then 2** when invoked twice on the same target. | Share the checked original target and its owner. Keep the control state of the two invocations independent. Snapshot or transactional replay would produce a different observation. |
| Exclusive cleanup across an escaping capture | File once, resume again, and observe releases of a handle acquired before capture. A closure over an expired lexical binding fails even on the first later call. | Establish whether the captured obligation can be shared, transferred once, or must keep resumption within a live scope. Zero shots must also settle custody. A limit on call count alone leaves abandonment unresolved. |

The fixed-answer construction is a candidate implementation for reusable control in one live owner. The multi-prompt and answer-changing rows are possible extensions of the *control language*. Cleanup, dynamic extent and budgets determine which corresponding programs could be admitted in CoD. Publishing a saved computation for another Actor or restarting it after a process exit adds deployment and resource-rebinding obligations beyond the same-process calculus. [Typed prompts and subcontinuations](https://scholarworks.iu.edu/dspace/items/3027673c-21dc-436a-856c-8570a7168009) · [Program and execution-instance separation](https://github.com/e-wrks/cod-lang/blob/main/design/Manifesto.md#32-程序执行实例与环境分离)

## When does an action need a tail-call guarantee?

A [warehouse fallback](AlgebraicEffectsIsAllYouNeed.md#the-instruction-is-a-regional-functor) has no remaining business operation after a decline. With an order and fallback receiver that survive the current call, an executor can write `effect return fallback(order)`. Even a million consecutive declines require bounded additional control stack, including adapters and failure forwarding. The warehouse list already occupies space. A two-shot filing policy also needs space for pending work such as C above. The guarantee bounds the stack used to dispatch these states. It says nothing about the size of K and M.

**A counterexample to an unrestricted rewrite.** Suppose an outer scope supplies 1 for `@mode`, a relay installs 2, and its callback computes ten times its argument plus the active mode. Both `return k(@mode)` and `effect return k(@mode)` prepare 2. The ordinary call computes 22. The transfer restores 1 before entry and computes 21. Even with no symbol read, a deferred `if returning ()` can observe an ordinary prepared result and misses a pending transfer. Bare `if returning` matches both. A replacement return can suppress entry altogether. A model that observes these effects must include them in the transition or prove them absent. [Cleanup example](https://github.com/e-wrks/cod-lang/blob/c4f6aaf536adbeb35b9870224290439e82a8a620/design/ExceptionControl.md#cleanup-before-a-continuation) · [Implicit TCO research plan](https://github.com/e-wrks/cod-lang/blob/c4f6aaf536adbeb35b9870224290439e82a8a620/design/ConstFunctionsAndTailCalls.md#tco-and-the-callable-abi)

An implementation test should alternate fallback methods under a fixed stack limit. With a cleanup marker at each node, explicit transfers should emit markers in traversal order before entering each successor. Ordinary recursive calls with pending cleanup should emit them in reverse order on unwind. Force a failure in the last warehouse and a separate failure during an earlier cleanup. In the latter case, an unhandled failure prevents the next request.

## What would establish the thesis?

For Ordinary, compare a call of an already constructed composite with [one explicit reception and one application](#what-must-the-next-continuation-accept) using the same selected operands. Hold the initial store, live owners and supplies fixed. Compare the number and order of entries, effects and cleanup, the result or departure, and the state a client can subsequently observe. Then try the next operation under the same public contract. A lost loan or an extra invocation refutes the proposed correspondence even if the printed answers agree. Moving construction into this comparison also requires accounting for reservation and failure.

The [bundled client](../applications/monad/shipment.cod) exercises imported sequencing, mapping and selection of a further action with `join`. The [explicit-call comparator](../applications/monad/__main__.cod) supplies independent observations of effect order and allocation refusal. These runs establish behavior for the selected instances. To test separate compilation, hold the compiled library fixed, add a new compatible action and check both a successful call and rejection of a missing required binding. [Evidence and compiler work](../applications/monad/protocol.md#implementing-the-library)

For the further control claim, translate a typed, fixed-answer `shift/reset` term to action receivers and read the generated control states back as terms. The nested-capture case must give 20, and a resumption that returns a function must still give 4 and 9 to its two later callers. A translation that matches the filing trace but fails either case loses a distinction the source language can express. The machine above explains these results for its stated fragment. CoD’s dynamic bindings, finite owner budgets and exclusive cleanup each add observations that a broader correspondence must preserve.

For clarity, ask a reader of the source to locate the boundary, identify what can be reused and predict the answer to each use. In the shelf example the types let the reader separate a pure rule from issuing a fresh report. In the filing example an explicit action parameter could name the rest of the computation and its answer type. The nested example still demands an account of where each answer returns. A meaningful comparison would give readers equivalent expressions in both vocabularies and compare their predictions and explanations. The working examples supply the questions and their expected answers. How readers actually fare remains an empirical question.

### What would change the model?

A client that can make every required call but loses its next operation challenges the proposed account of a callable interface. A program that retains the right operation yet enters marker 30 after a committed failure challenges the account of its implementation. If one public guarantee predicts both, compare it with explicit receiver declarations for the same hidden producer. If the two accounts can be separated without losing any observation, the claim that one action must carry both deserves revision.

## How other CoD papers use this result

The first production HLVM workload is the installed frontend opening external `cod.grammar` on the bundled `pcl.cod` engine. A grammar author connects supported rules and the engine supplies the parser's control protocol. The [HLVM paper](AlgebraicEffectsIsAllYouNeed.md#the-cod-parser-as-an-application-of-the-parsing-hlvm) applies the same admission argument to warehouse and editorial programs.

The owner O and a retained target have the meanings developed in [Coarse-Grained Ownership](https://github.com/e-wrks/cod-mem-mgmt/blob/main/papers/CoarseGrainedOwnership.md). [Composing Operations with Different Lifetimes](ComposingAcrossLifetimes.md) then distinguishes a snapshot, a live receiver and policy supplied by the current caller. This paper uses those distinctions to ask what belongs in an automatically generated remainder and what must be supplied on its next invocation.

Two applications need different parts of that result. A [closed seat traversal](https://github.com/e-wrks/eps/blob/main/papers/ClosedEventPipelines.md#three-continuations-at-the-first-acceptable-seat) can use an action to represent the work remaining after a fare is offered. Its protocol still decides what a false reply does and which active cursors an outward return must close. An [open pump-alarm rule](https://github.com/e-wrks/eps/blob/main/papers/EventEffectPropagation.md#from-a-pump-alarm-to-an-inspection-request) can retain a computation before choosing the receiving sink. Its event protocol still decides when a queued observation is visible. Repeating an action does not by itself replay the original event time.

The [domain HLVM](AlgebraicEffectsIsAllYouNeed.md#the-instruction-is-a-regional-functor) supplies the library-only comparison: the executor already represents warehouse fallback as instructions and graph edges. The [composition-cost paper](MarginalCostOfComposition.md#counting-the-things-authors-must-supply) supplies a separate engineering question: how many declarations must change when an audit policy is added? A typed action could be one implementation of the reusable middle in these examples. The [DBMR study](https://github.com/e-wrks/dsds/blob/main/papers/DSDS.md#give-each-observation-a-consistency-contract) separately determines which database updates commit together. Repeating a continuation after a reservation has committed would issue another operation unless the service supplies a stronger contract.

## Conclusion

An effectful λ-application can unite values and Invaluables in a single argument. One CoD call delivered a saved 17 alongside a loan through which the caller read 42. A subsequent write changed the second reading to 51 and left the first at 17. The same question extends beyond the store. In the inbox example the next read distinguishes one receive from two. In the serial-port example the destination distinguishes two writes with identical replies.

The proposed CoD account gives saved bits, borrowed targets and deferred actions distinct reception rules. It checks each use against its own formal. A rewrite must preserve the target and its lifetime, the identity of a free operation, the timing of invocation and the handler selected under the contract. This gives us a practical test. After comparing the answers, let a second client inspect the shared state or perform the next permitted operation. The CoD runs demonstrate particular distinctions. The inbox and controller illustrate the argument under their stated assumptions. A proof covering every exit and later composition remains open.

We can check an invocation’s effects against a capability and still need the selected operation to explain its behavior. Equal invocation contracts and equal first returns leave the second-call decision open. A choice operation with a type-correct result still owes the right entry, exit and rollback behavior. The Megaparsec control and the private CoD reader both distinguish a committed failure from a retry at the original cursor. One generic client used two library implementations of sequencing. The parser implementation preserved consumption through an empty final success. This establishes the distinction for scalar intermediates with nominal markers. The proposed cap kind and general action model remain open.

[OsOP & COP](OsOP.md) asks who supplies a joint operation and which effect symbols invoking its result may require. The experiment here asks what an implementation must do when that caller eventually invokes it. Both questions bear on the same proposed contract. An independently compiled consumer should be able to use the next operator and obtain the required trace without inspecting its producer's representation.

The monad laws depend on what a program can observe. Two invocations can agree on their results, effects and cleanup while construction of one additional receiver exhausts its owner. A semantics that permits equational rewriting must account for that difference. Delimited control additionally requires each invocation of a captured continuation to return to its own caller under the correct delimiter. In the fixed-answer model the executor can retire its current activation once the next state records the pending work and its destination. Explicit tail transfer accounts for this dispatch step. Capturing a context across an independently authored procedure, or resuming one with exclusive cleanup, still needs a separate construction. The private reader delivered a fresh mixed-owner view. The choice experiment still used a single-word payload. A choice that forwards the view itself must preserve both the surviving loans and the diagnostic work owed after a child returns.

## Appendix on separate compilation

### Can one prebuilt interpreter execute another program’s composed actions?

Fix an executor and a version of its domain language. It owes an execution to every well-formed program in that vocabulary under its deployment preconditions, including combinations absent when the executor was built. A reader containing only the closed specializations exercised by its own build may miss a legal combination. A library-defined call operation over a type-elided field ABI supplies a common execution path. Within one image, the owner-relative edge selects the receiver. For a polymorphic field, an image-local table can identify its concrete member type and the evidence needed to apply the declared method interpretation. Each opened image can resolve its own local indices to the reader's compiled implementations. A writer's ordinal 7 might mean “issue a report” where ordinal 7 in the reader's build means “return the old ID.” The same signature and layout allow both. An image table preserves the intended choice across that numbering difference. [Stored action ABI and type tables](../applications/monad/protocol.md#image-local-type-references-across-two-cfe-executables)

The reader admits required types, layouts, operations and typed connections against its vocabulary. A newly written body can run when expressed as a program over that vocabulary. For example, a grammar author may compose the existing token, sequence and choice rules in a previously unseen recursive production. A publisher-only native method has no executable interpretation solely by virtue of having a type-table entry. An unsupported required operation produces a compatibility diagnostic before the program starts. Declared external services still need a runtime provider. This contract supports independently distributed programs without requiring native sidecars, an on-demand compiler or automatic translation of arbitrary CoD methods into portable instructions.

#### What the reader actually executed

In two bounded experiments, a CoD reader was built with the booter before the writers. Each writer published both DBMR pointer widths. In the archive experiment the input was report 171080. One program divided by 1,000 and returned 171. A later one added 920, divided by 10,000, printed 17 once and returned 17. Preflight of a third program containing a print followed by an unsupported instruction stopped before printing. In the grammar experiment two images recognized different recursive languages, even though their local tables numbered the shared rule kinds differently. The same reader consumed `((x))` through offset 5 with the first image and `((yy))` through offset 6 with the second. Crossed inputs failed at offset 2. These readers used counted integer arrays expressing the programs. The production parser still owes typed semantic actions, spans and whole-file recovery. [Archive experiment](../applications/monad/protocol.md#how-far-one-dbmr-can-take-a-prebuilt-reader) · [Grammar experiment](../applications/monad/protocol.md#external-codgrammar-as-the-first-hlvm-workload)

#### What sound execution would have to preserve

Let L be a specified VM language and version, W a conforming writer and I one fixed interpreter. For every well-formed P in L and compatible target format, W’s published image must admit a reading by I. Starting that reading with the same entry, input and sequence of effect replies as the reference VM must yield the same requests in order, results or departures, and observable cleanup. A looping language compares finite trace prefixes as well as termination behavior. Ordinary capacity limits and host failures retain their specified meaning. This states both **coverage** (every valid P) and **soundness** (each admitted execution has the promised meaning). An executor that rejects every unfamiliar *graph* would satisfy a weak acceptance-only safety property and fail the HLVM requirement.

The argument has three interfaces:

1. **Writer to image.** The writer preserves instruction meanings and the typing of their connections, including nominal input/result identities, operand order, access and owner relationships. A plan must retain the report selected at composition even if its source slot is later rebound. An effect or allocation failure owed during preparation belongs to the writer’s execution; a free reporting destination belongs to each later invocation. Lowering must preserve that boundary. Only eligible persistent data enters the image. Changing specialization order or inlining must leave an equivalent VM program. Encoding details can vary within the compatibility contract.
2. **Image to checked VM program.** The reader knows the expected root schema and `ptr_bits` before open. Under the existing DBMR contract the expected width is a caller precondition; a wrong expectation is UB. Under the correct preconditions, validate the same mapped image’s completion, extent, layouts and required references. The VM must also establish that reachable nodes denote compatible operations, connections are well-typed, and the graph obeys its rules for cycles and sharing. A root compatibility identifier and a checksum serve distinct purposes. Neither certifies the meaning of every instruction. This division specifies the needed evidence and leaves its reuse and physical encoding open. [DBMR open](https://github.com/e-wrks/cod-lang/blob/main/design/ConstructionAndAcquisition.md#dbmr-modes) · [Published image validation](https://github.com/e-wrks/cod-lang/blob/main/design/ConstructionAndAcquisition.md#building-and-maintaining-dbmr-versions)
3. **Checked program to execution.** Each admitted instruction has a compatible interpretation for its operands, normal result, faults and effect requests. Each invocation supplies the corresponding live environment. An image may name the `reserve` operation; the deployment supplies the inventory service for that run. A specialization of a known graph must agree with the general executor. Code generation for a universal interpreter must retain a route for every legal instruction even when none of the examples used to build it exercises that route. [Native executors and domain vocabularies](https://github.com/e-wrks/cod-lang/blob/main/design/SymbolicDynamicScope.md#typed-dbmr-programs-and-domain-vocabularies)

For the acyclic warehouse graph there is a short conditional proof. Relate the image and reference entry by their instruction and operand correspondence. At each `TryWarehouse` both request the same warehouse. Acceptance or fault completes with the corresponding result; decline advances to related successor nodes. `Backorder` terminates both. Induction on the remaining path gives equal traces. Shared fallbacks keep the same target identity while each visit still issues its own request. A BASIC loop would instead relate the instruction position **and** the instance-local variables after each step. This proof outline assumes an encoding and instruction correspondence; it does not supply a cross-build implementation or ABI.

#### Reloading a plan and resuming an execution

Opening the warehouse plan starts a new order with fresh dynamic bindings. Resuming an order *after* its first reservation requires additional information: the compatible program revision and instruction position, completed operands and effects, the return boundary for the saved segment, and the status of any outstanding cleanup or external operation. A writer-private generated frame ordinal has the same ambiguity as ordinal 7 above. A captured lexical supplier or an open native handle requires an explicit lifetime or rebinding protocol. For an exclusive obligation, opening the same immutable DBMR twice cannot by itself grant two rights to finish it. The first cross-build claim should cover starting a published program. Persistent execution instances, one-shot custody across opens and durable multi-shot resumption each need their own contract. [Charter on persistent continuations](https://github.com/e-wrks/cod-lang/blob/main/design/Manifesto.md#62-续延与持久执行边界)

#### An experiment that could falsify the proposal

Compile the booter-built frontend before publishing a compatible grammar revision. Keep one executable through the two runs. Reorder image-local type keys, exercise a previously unseen composition of supported rules, parse two inputs into independently owned trees, and compare all four parser outcomes, spans, diagnostics and cleanup with the reference rules. A reader that rejects the new composition merely because it lacks a specialized call body fails coverage. Replace a required semantic action with an unsupported one and check admission before parsing starts. A checker that accepts two known but incompatibly connected rules fails soundness. The same two checks apply to the editor's approval revision and to the warehouse fallback order.
