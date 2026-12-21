<a id="effectful-lambda--what-can-one-action-library-share"></a>
<a id="effectful-lambda--the-ultimate-union-of-values-and-invaluables"></a>

# Effectful Lambda — The Ultimate Union of Values, Invaluables, and Effects

## Abstract

How far can we model the world through pure computation over immutable values? Within its domain, a value is fully identified by what it is. We call an entity an *Invaluable* when identifying it across observations requires a criterion supplied by the people building and using the model. A CoD far return shows how such a criterion governs an effect. Two games can award the same score through the same operation. Each score has its own destination, and cleanup can cancel delivery. A pure evaluator can account for every case once given the rule. We ask what authors gain when the rule can be expressed directly in the program they write together.

## What makes an entity an Invaluable?

There is no further question of *which seven* we mean in arithmetic. Within the semantics of the integers, equality settles identity. Referential transparency lets us replace a pure expression that evaluates to seven with seven wherever only its value matters.

Now give a bookkeeper two notices from a cash register. Each reports a payment of 100. Should the bookkeeper credit 100 or 200?

In the [shop in CoD’s charter](https://github.com/e-wrks/cod-lang/blob/v0.7.1/design/Manifesto.md#1-业务意图是一等对象), a till resends a notice after losing an acknowledgment. One payment produced both notices. Two customers paying the same amount would also produce two notices. Even distinct message numbers leave the question open if the till assigns a fresh number on every transmission.

### Recognizing the same thing again

Imagine that the cashier takes 100 from each of two customers. The first customer asks for a reprint. The reprint bears a new time and receipt number. Equal amounts can accompany distinct payments. Different receipts can concern one payment.

“I have seen this amount before” and “I have seen this very payment before” express different judgments. We call the cognitive capacity exercised in the second **sameness identification**. It lets us follow one particular thing through changes in how it appears to us. We can get that judgment wrong even when our arithmetic is impeccable. Refunding the wrong customer would leave exactly the expected total in the till.

Suppose the cashier can identify each customer’s receipt and the bookkeeper can identify each ledger entry. Which entry should the bookkeeper reverse when the cashier asks for a refund? Swap the two receipt-to-entry assignments. Every receipt and every ledger entry stays exactly as it was. The same request now reverses the other payment.

Both people can recognize their own records perfectly and still disagree about which records go together. They need a shared criterion for recognizing *the same payment* across their two accounts.

A designer can make that agreement executable. Within one business day, each till issues a fresh number for each payment, retains it on retries and reprints, and supplies it on a refund request. The bookkeeper uses the pair of till and payment number to find the corresponding entry.

The payment happened whether or not the two people agree. What their agreement establishes is how to recognize that payment *in the model*. This is the step from an individual cognitive capacity to a shared rule. A program can now apply the rule to cases its designer will never see.

We distinguish three roles in the model.

- A **Value** is identified by what it is. Two notices can report the same amount.
- An **Invaluable** is an entity whose identity in the model depends on an external act of identification. The participants specify what makes two notices refer to the same payment.
- An **Effect** is what an operation does in an interaction. Posting the payment changes the balance. Posting it twice changes what the shop believes it has received.

The same integer can state an amount or help identify a payment. Its role as an identifier comes from how people agree to use it. Copying the number onto a second receipt preserves the reference only if the till has honored that agreement. *Invaluable* is a term for this paper’s argument and adds no CoD declaration kind.

### Who says it is the same world?

Consider a pure transition function applied to a state and an operation.

```text
step(w₀, op) = (w₁, answer)
```

What entitles us to say that *the same world* has changed? The equation relates values. We could read them as two hypothetical worlds. We could also read them as successive states of one world. Putting the same identifier in both records gives us one more equality. We still owe an account of what that equality means.

A pure model can represent the relationship between the records just as readily as it represents each record. It can include the till’s numbering discipline, the ledger’s grouping rule and the entire history of notices. This makes the agreement precise enough to reason about. If the till restarts its counter at noon, two separate payments may acquire the same key. We can derive the collision by pure computation. We recognize the resulting undercount as an error because the participants agreed to count every actual payment once.

## What does β-reduction substitute?

A mutable slot exposes both directions in which identity and contents can come apart. Two counters reading 17 can be distinct. One counter can read 17 and later 42. We can tell which counter a borrower received without asking whether two references are identical. Write through the original binding and let the borrower read again.

A [CoD experiment](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7842277702) returned a saved reading and a readonly loan of the same regional Cell in one result. Here is the caller in [CoD v0.7.1 notation](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Source.md#numeric-inference-and-text-literals).

```cod
view a := observe(n)
behave @print(a.saved)
behave @print(a.live.value)
n.value <- 51
behave @print(a.saved)
behave @print(a.live.value)
```

The producer prepared the result at 17 and wrote 42 during cleanup. The caller saw **17 and 42**, then **17 and 51**. A private copy made at delivery could reproduce the first pair. The later write would expose the substitution.

In call-by-value evaluation, the [β step](https://www.cs.cornell.edu/courses/cs4110/2024sp/lectures/lecture14.pdf#page=1) substitutes the evaluated argument for the free occurrences of the parameter, avoiding capture.

```text
(λa. e) v  →  e[a := v]
```

What must `v` preserve? In a pure account let `v = (17, ℓ)`, where ℓ designates the selected Cell. A read in store σ gives `(17, σ[ℓ].value)`. Both uses substitute the same result. The stores differ at ℓ because the caller wrote through `n`. Evaluating `observe(n)` afresh at each use would repeat the producer’s cleanup.

This is one way an application unites all three roles. The caller receives a value and access to an Invaluable. A subsequent effect distinguishes keeping that access from copying what the caller first saw.

## Where does seven go?

A more revealing case needs no mutable application data. Consider the argument of an application `(λa. e) (body())`. What if evaluating `body()` leaves the very invocation that wanted the answer? There will be no local `v` to substitute.

In this [CoD v0.7.1 example](https://github.com/e-wrks/cod-lang/blob/v0.7.1/docs/IdiomaticCoD.md#preserve-the-intended-control-destination), the library adds one to the body’s answer. Its caller adds a hundred to the library’s answer.

```cod
func plus_one(here body() -> UInt64) -> UInt64 {
    body() + 1
}

proc demo() -> UInt64 {
    val n <- plus_one() { return 7 }
    return n + 100
}
```

Keep the two additions and vary only the supplied body. The language rules predict three results.

| Supplied body | Who receives seven? | Result of `demo()` |
| --- | --- | ---: |
| `{{ return 7 }}` | `plus_one` receives the result of `body()`. Both additions run. | 108 |
| `{ break 7 }` | `demo` receives the result of `plus_one`. Only the hundred is added. | 107 |
| `{ return 7 }` | The caller of `demo` receives its result. Both additions are skipped. | 7 |

The last row is a [far return](https://github.com/e-wrks/cod-lang/blob/v0.7.1/docs/Glossary.md#calling-a-supplied-body). The single-brace body returns from the particular invocation of `demo` that supplied it. Forwarding the body through another synchronous helper preserves that destination.

Here seven is the Value, the live return destination is the Invaluable and the far return is the Effect. Three control instructions could distinguish the rows. To see why even the *same* instruction needs a criterion of identity, let two invocations of one procedure be active together.

## One operation, two live destinations

In the [CoD game](https://github.com/e-wrks/cod-seed/tree/main/workloads/level-2/game-exits), an application calls a game that can start another game. A helper several calls down can end the current game with a score or close the application. The declarations in [Exit.cod](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/game-exits/Exit.cod) give each request a stable meaning across modules.

```cod
export here symbol @endGame(score:UInt64) -> ⊥;
export symbol @quitApp:here () -> ⊥;
```

Each invocation of [`runGame`](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/game-exits/Installed.cod) executes this line.

```cod
effect @endGame = (score) => { return score }
```

The [input helper](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/game-exits/InstalledInput.cod) imports `@endGame` as `@finish`. On a win it executes `behave @finish(score)`. The helper gets no score back. The selected game's caller gets the score if delivery succeeds.

There are three distinct questions here.

1. **Which operation?** Both spellings resolve to the same [symbol declaration](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Calls.md#symbol-declarations-and-installations). The import alias preserves the defining UUID.
2. **Which installation?** While the inner game is active, its installation shadows the outer game's installation. Leaving the inner game restores the previous binding.
3. **Whose return?** The selected body's `return` belongs to the invocation of `runGame` that supplied that body. The helper that requested the exit cannot redirect it to its own caller.

[CoD v0.7.1 specifies all three](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Calls.md#bottom-returning-here-symbols). The result type `⊥` rules out a normal reply to the helper. A throw or divergence could satisfy that type too. The installation tells us why this request instead initiates a far return.

Consider a variation in which **both games award 42**. The helper issues the same request with the same argument. On the first request the outer game must resume with the inner score. On the second, the application must resume with the outer score. Using the declaration UUID and the payload as a complete description of the destination makes the two indistinguishable. A model can distinguish them by looking up the installation in the current environment. It can give each activation a fresh name or distinguish the two by their positions in a nested environment.

### Cleanup can decide whether the answer arrives

The [recorded runs](https://github.com/e-wrks/cod-effects/issues/5) use 42 and 43 so we can tell the deliveries apart. The markers 80, 81, 82 and 83 identify the input helper, inner game, outer game and application finalizers. Marker 73 identifies the application's failure handler.

| Path | Observed order |
| --- | --- |
| Win the inner game, then the outer game | `80 81 42 80 82 43 83` |
| Quit the application from the inner game | `80 81 82 83` |
| [Fail in the inner finalizer](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/game-exits/Cleanup.cod) while leaving with 42 | `80 81 82 73 83` |

In the last row, the input helper has already requested the exit. The inner game has prepared the right answer for the right destination. Its finalizer prints 81 and throws. The outer game still runs its finalizer. The application catches the failure. Neither score appears.

Thus even a pair `(destination, 42)` describes a **pending** return. Treating it as a delivered answer would cause the outer game to process a score it never received. A model that correctly computes only the final failure can still miss the outer finalizer. The observation includes both the eventual completion and the order of work on the way out.

## What does structured control guarantee?

Suppose a library author must release a resource when a call ends. Can the author reason about that obligation without inspecting every client that might leave the call? Assume synchronous execution, terminating cleanup and no external interruption.

A [CoD `here` parameter](https://github.com/e-wrks/cod-lang/blob/v0.7.1/docs/Glossary.md#here-parameter) permits repeated calls and synchronous forwarding while the supplier is live. A far return abandons the intervening work, runs the applicable cleanup and gives the client no suspended copy of the abandoned work to resume. A failure escaping the game’s `finally` cancels its pending score. For [deferred work](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/ResultsAndCleanup.md#deferred-registration-and-execution), the scope drains registrations in reverse order. Failures escaping individual entries are queued while the drain continues. [Residual failures](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/ResultsAndCleanup.md#deferred-failures-and-return-state) prevent ordinary delivery.

These rules tell the author when cleanup runs and what a failure can change. They cannot promise that closing a device succeeds. How much of this structure can other accounts of control express?

**Continuation-passing style (CPS)** makes the rest of a computation an explicit argument. Let `k` stand for what the caller of `demo` will do with its answer. The three destinations in the table have simple descriptions.

```text
body completes       λv. k((v + 1) + 100)
plus_one completes   λv. k(v + 100)
demo completes       λv. k(v)
```

Applying each to 7 predicts all three answers. Delivering a game score directly to `k` in the same way would skip the finalizer that can cancel it. A faithful translation must put that decision on the exit path. CPS admits disciplines that restrict how continuations can be used, including [linear continuation passing](https://jberdine.github.io/pub/2002_hosc.pdf).

**Delimited control** can express the successful game exit as an abort to a matching prompt. Let `E` be the intervening context up to the nearest prompt tagged `p` and `K` the context outside it. For an evaluated payload, an immediate outward return and no observable cleanup, the restricted step is

```text
K[prompt_p(E[abort_p(v)])]  →  K[v]
```

A nested game shadows the same tag. Quitting the application uses a different tag and crosses both games. The [Haskell reference](examples/ScopedLoopExits.hs) exercises both selections. The reduction alone leaves out the cleanup trace. [Racket’s `dynamic-wind`](https://docs.racket-lang.org/reference/cont.html) shows how a system with continuations can arrange work on exit and on re-entry. If the first exit released an exclusive resource, who supplies one on re-entry?

Even restricting a continuation to *at most one* resumption allows zero. The [OCaml manual](https://ocaml.org/manual/5.3/effects.html) describes how a suspended task can hold resources indefinitely if a handler neither continues nor discontinues it. A CoD far return requires unwinding as part of the departure. The client has no further decision to make about disposing of a captured continuation.

The advantage we claim for this construct is local reasoning. The library author can rely on these obligations across independently written clients. A CPS translation or a delimited-control system can enforce them too. The comparison depends on which obligations the system imposes and which it leaves to each author.

## What does the author have to specify?

CoD’s [first principles](https://github.com/e-wrks/cod-lang/blob/v0.7.1/design/Manifesto.md#核心原则) start with how people already agree on the work and reason about its consequences. For the game, the rule a player and a designer can discuss is simple. A win ends the game being played. Closing the window leaves the application, however many games are nested inside it.

As with the payment, the two authors have to mean the same thing by *this game*. The game author writes the relationship once in `effect @endGame = (score) => { return score }`. Each execution of that line establishes the particular destination. The input author requests the exit without knowing the nesting depth. The [intervening helper](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/game-exits/Relay.cod) simply calls the input procedure. It has no game identifier to forward and no special outcome to unpack. Its incoming requirements still have to be met.

A pure evaluator could keep a table of installations, represent each destination by an integer and interpret `pending_return(d, 42)` against a stack of cleanup obligations. Consistently rename its private integers and the same callers still receive the same scores. Keep every integer but redirect the inner installation to the outer destination and the outer game loses its next move. The model succeeds when it preserves the relationship the authors agreed on.

Our engineering hypothesis is that expressing this relationship directly lowers the recurring cost of change. A useful comparison would give two teams the same working game, one with scoped exits and one with an explicit protocol for forwarding outcomes. Ask each to add a confirmation screen between the game and input handling. A win must still reach the current game, a quit must cross the screen, and a failed screen cleanup must withhold the score. Compare which authors must revise their interfaces and how much code each must inspect to explain all three outcomes. The existing examples establish the behavior a comparison must preserve. They leave the relative cost open.

## Conclusion

The bookkeeper counts payments. The borrower reads the original counter. The player ends the current game. In each case the people who understand the work can say what counts as the same entity and what should happen to it. A designer can turn that judgment into a rule that an execution applies.

Effectful λ-application brings Values, Invaluables, and Effects together. One call can deliver a saved reading alongside access to the counter. Another can leave its supplier altogether. Pure computation can describe both once the model says what must remain the same through change.

The far-return argument covers synchronous exits that abandon the intervening work. The game traces show why a comparison must include cleanup and failure. They leave open how to preserve those obligations across general resumption, and whether expressing these relationships directly in CoD reduces the work of maintaining a program.

---

The [companion study on action composition](OsOP.md) examines what the next caller can rely on. In the [CoD composition experiments](https://github.com/e-wrks/cod-effects/issues/27), preserving an action’s cap through generic sequencing still left the caller responsible for supplying evidence for a further operation. The [earlier study](https://github.com/e-wrks/cod-effects/pull/48) includes the detailed experiments. See also the [fixed-answer machine](examples/TailTransfer.hs) and the [independent reader](../applications/monad/protocol.md#how-far-one-dbmr-can-take-a-prebuilt-reader).
