<a id="effectful-lambda--what-can-one-action-library-share"></a>

# Effectful Lambda — The Ultimate Union of Values and Invaluables

## Abstract

What does a program need in order to return the number seven? In one CoD expression, three ways of sending seven produce 108, 107 and 7. The difference lies in which invocation receives the answer. We use a **far return** to ask where an account of computation in terms of independent values loses information. We call a live return destination an *Invaluable* when preserving its role requires preserving a relationship to a particular execution. We give a criterion for this dependence, compare it with borrowing a mutable location and show how a pure model can express both. A nested game in CoD separates the identity of an operation, the activation it reaches and the cleanup that decides whether an answer arrives.

## Where does seven go?

A caller supplies the body of a small calculation. The library adds one to the body's answer. The caller adds a hundred to the library's answer.

```cod
func plus_one(here body() -> UInt64) -> UInt64 {
    body() + 1
}

proc demo() -> UInt64 {
    val n <- plus_one() { return 7 }
    return n + 100
}
```

Which additions run? It depends on what the body completes. Keep both additions and vary just the body supplied to `plus_one`.

| Supplied body | Where seven goes | Result of `demo()` |
| --- | --- | ---: |
| `{{ return 7 }}` | Back to `plus_one` as the result of `body()`. Both additions run. | 108 |
| `{ break 7 }` | To the caller as the result of `plus_one`. Only the hundred is added. | 107 |
| `{ return 7 }` | To the caller of `demo` as its result. Both additions are skipped. | 7 |

These are the [CoD v0.7.1 guide's predictions](https://github.com/e-wrks/cod-lang/blob/v0.7.1/docs/IdiomaticCoD.md#preserve-the-intended-control-destination). The last row is a [far return](https://github.com/e-wrks/cod-lang/blob/v0.7.1/docs/Glossary.md#calling-a-supplied-body). The single-brace body leaves the particular invocation of `demo` that supplied it, crossing an intervening call. Forwarding the body through another synchronous helper preserves that destination.

The program is deterministic. It needs no observable mutation or interaction with a device. An account of what the body does must still let its context distinguish three uses of the same number.

Consider a proposed evaluator that hands the surrounding calculation just the integer produced by the body. At the same call site, with the same remaining input, it must do the same thing with seven each time. It cannot give all three answers. A pure evaluator that passes a different continuation to each transfer, or returns a description of the transfer for its caller to interpret, can give all three. What information did that evaluator preserve?

## What makes an entity an Invaluable?

Imagine giving a participant a description of an entity while severing every connection to it. We call such a description *independent*. A saved reading can settle what the meter showed yesterday. To find out what the same meter shows today, the participant needs a way back to it.

We propose the following use of *Invaluable*.

> An entity plays the role of an Invaluable when an operation depends on a continuing relationship to that particular entity in the running computation. Replacing the relationship with an independent description can change an observation that the surrounding program is entitled to make.

For any proposed replacement, hold its description fixed and let the surrounding program exercise its remaining rights. If a permitted interaction distinguishes the original from the replacement, we have refuted the sufficiency of **that description**. The qualification matters. If all we ask of one closed, terminating run is its final number, a constant can reproduce it.

The opening example establishes that the integer alone is inadequate. Even a small enumeration of three control operations would distinguish its three rows. To see why a *particular live destination* matters, consider what happens when a recursive call installs the same operation again.

A far return is an operation. Its destination is the Invaluable in this account. The number seven is a value. A description of the destination can also be a value. These distinctions concern the roles things play in an interaction. They introduce no new kind of CoD declaration.

### A reading and the right to read again

A mutable location gives the simplest parallel. A producer observes a counter at 17. It prepares a result containing the reading and a readonly loan of the counter. Before delivery its cleanup writes 42. Later another writer stores 51. Here is what the consumer can observe through the **same** result.

| Observation | Saved reading | Read through the loan |
| --- | ---: | ---: |
| On delivery | 17 | 42 |
| After the later write | 17 | 51 |

The [CoD experiment](https://github.com/e-wrks/cod-lang/issues/77#issuecomment-7842277702) used a regional Cell as the borrowed target. Copying the original reading into both fields loses 42. Copying the reading at delivery into the second field still loses 51. A second private Cell with the same contents at delivery fails for the same reason. The other writer still reaches the original.

The distinction applies to an inbox as well. With `ACK, ACK, END` waiting, receiving once and duplicating the answer gives the same pair as receiving twice. The next reader gets `ACK` in one case and `END` in the other. What survives an interaction can matter as much as the answer.

## What does β-reduction substitute?

In call-by-value evaluation, after the argument yields `v`, the [β step](https://www.cs.cornell.edu/courses/cs4110/2024sp/lectures/lecture14.pdf#page=1) substitutes that result for the free occurrences of the parameter, avoiding capture.

```text
(λa. e) v  →  e[a := v]
```

The step leaves a question for a model of the language. What counts as the evaluated argument?

For the counter, let ℓ name the selected location, let σ be a store and let the delivered record be `d = (17, ℓ)`. A pure evaluator can compute the observation as `(d.saved, σ[d.live])`. Updating σ at ℓ changes the second component. Substitution of the same record at both uses preserves the relationship because both lookups use ℓ in the corresponding store. Running the producer twice would repeat its cleanup. Even if the body ignores its argument, call-by-value evaluation still leaves the producer’s write in the store.

Far return adds another possibility. In `(λa. e) (body())`, the body may leave the supplier before it delivers any argument to this application. There is then no local `v` to substitute. Computing the argument has already determined which surrounding work survives. A model that always proceeds to the local β step has lost that possibility.

This is the sense in which effectful application unites values and Invaluables. An evaluated argument can carry access to a live target. A supplied computation can exercise that access or leave by a live exit. The caller needs to know when ordinary substitution applies and what relationships each later use must preserve.

## One operation, two live destinations

In the [CoD game](https://github.com/e-wrks/cod-seed/tree/77ef5996b1590b811bc2b3b69b50720422924176/workloads/level-2/game-exits), an application calls a game that can start another game. A helper several calls down can end the current game with a score or close the application. The declarations in [Exit.cod](https://github.com/e-wrks/cod-seed/blob/77ef5996b1590b811bc2b3b69b50720422924176/workloads/level-2/game-exits/Exit.cod) give each request a stable meaning across modules.

```cod
export here symbol @endGame(score:UInt64) -> ⊥;
export symbol @quitApp:here () -> ⊥;
```

Each invocation of [`runGame`](https://github.com/e-wrks/cod-seed/blob/77ef5996b1590b811bc2b3b69b50720422924176/workloads/level-2/game-exits/Installed.cod) executes this line.

```cod
effect @endGame = (score) => { return score }
```

The [input helper](https://github.com/e-wrks/cod-seed/blob/77ef5996b1590b811bc2b3b69b50720422924176/workloads/level-2/game-exits/InstalledInput.cod) imports `@endGame` as `@finish`. On a win it executes `behave @finish(score)`. The helper gets no score back. The selected game's caller gets the score if delivery succeeds.

There are three distinct questions here.

1. **Which operation?** Both spellings resolve to the same [symbol declaration](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Calls.md#symbol-declarations-and-installations). The import alias preserves the defining UUID.
2. **Which installation?** While the inner game is active, its installation shadows the outer game's installation. Leaving the inner game restores the previous binding.
3. **Whose return?** The selected body's `return` belongs to the invocation of `runGame` that supplied that body. The helper that requested the exit cannot redirect it to its own caller.

The first choice is about the program. The second depends on the current dynamic environment. The third follows the lexical relationship between a particular supplied body and its activation. [CoD v0.7.1 specifies all three](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/Calls.md#bottom-returning-here-symbols). The result type `⊥` rules out a normal reply to the helper. A throw or divergence could satisfy that type too. The installation tells us why this request instead initiates a far return.

Consider a variation in which **both games award 42**. The helper issues the same request with the same argument. On the first request the outer game must resume with the inner score. On the second, the application must resume with the outer score. Using the declaration UUID and the payload as a complete description of the destination makes the two indistinguishable. A model can distinguish them by looking up the installation in the current environment. It could also give each activation a fresh name and carry that name on the departure. The first strategy needs no such names. Positions in a nested environment can suffice.

### Cleanup can decide whether the answer arrives

The [recorded runs](https://github.com/e-wrks/cod-effects/issues/5) use 42 and 43 so we can tell the deliveries apart. The markers 80, 81, 82 and 83 identify the input helper, inner game, outer game and application finalizers. Marker 73 identifies the application's failure handler.

| Path | Observed order |
| --- | --- |
| Win the inner game, then the outer game | `80 81 42 80 82 43 83` |
| Quit the application from the inner game | `80 81 82 83` |
| [Fail in the inner finalizer](https://github.com/e-wrks/cod-seed/blob/77ef5996b1590b811bc2b3b69b50720422924176/workloads/level-2/game-exits/Cleanup.cod) while leaving with 42 | `80 81 82 73 83` |

In the last row, the input helper has already requested the exit. The inner game has prepared the right answer for the right destination. Its finalizer prints 81 and throws. The outer game still runs its finalizer. The application catches the failure. Neither score appears.

Thus even a pair `(destination, 42)` describes a **pending** return. Treating it as a delivered answer would cause the outer game to process a score it never received. A model that correctly computes only the final failure can still miss the outer finalizer. The observation includes both the eventual completion and the order of work on the way out.

## In what sense is the exit structured?

For these calls, a useful question about structure is whether a library author can establish the fate of an entered scope without inspecting every client that can leave it. Assume synchronous execution, termination of the relevant cleanup and no external interruption.

When a far return crosses the library invocation, its ordinary continuation is abandoned. The library's applicable cleanup still runs. The client receives no suspended copy of that invocation to resume later. A [`here` parameter](https://github.com/e-wrks/cod-lang/blob/v0.7.1/docs/Glossary.md#here-parameter) can be called repeatedly or forwarded synchronously while its supplier is live. The receiver cannot retain the supplied body past that lifetime. Repeated calls to a live body and re-entering a scope already left are different operations.

CoD also specifies what happens if cleanup itself fails. The ordinary `finally` failure in the game cancels the pending score. For [deferred work](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/ResultsAndCleanup.md#deferred-registration-and-execution), the scope drains registrations in reverse order. A failure escaping one entry is queued while the drain continues. [Residual deferred failures](https://github.com/e-wrks/cod-lang/blob/v0.7.1/spec/ResultsAndCleanup.md#deferred-failures-and-return-state) prevent ordinary delivery. A guarantee that cleanup runs says little about which answer survives until these rules are given. It cannot guarantee that an external operation such as closing a device succeeds.

### Comparing like with like

**Continuation-passing style (CPS)** makes the rest of a computation an explicit argument. Let `k` stand for what the caller of `demo` will do with its answer. In the opening example the three destinations have these pure descriptions, in the same order as the table.

```text
body completes       λv. k((v + 1) + 100)
plus_one completes   λv. k(v + 100)
demo completes       λv. k(v)
```

Applying each to 7 predicts the three results. This derivation assumes that leaving the intervening calls has no other observable consequences. In the game, using the last line to deliver the score directly would skip the inner finalizer. A faithful translation must put the intervening cleanup and the choice of the surviving completion on the exit path.

An unrestricted function type by itself gives little assurance about whether a caller will skip, retain or duplicate a continuation. CPS also admits much stronger disciplines. [Berdine, O’Hearn, Reddy and Thielecke](https://jberdine.github.io/pub/2002_hosc.pdf) formalize linear use of continuations for several forms of control. A comparison must specify which uses the target permits and what the translation does on each exit.

**Delimited control** can describe the successful game exit directly. Let `p` be a prompt tag. Let `E` be the context up to the nearest matching prompt, and `K` the context outside it. For an evaluated payload `v`, an immediate outward return and no observable cleanup, the restricted step is

```text
K[prompt_p(E[abort_p(v)])]  →  K[v]
```

In the game, another game shadows the same tag. A differently tagged application exit crosses both games. With these nested installations, the same intervening calls are abandoned in the CoD and prompt accounts. Our [Haskell reference](examples/ScopedLoopExits.hs) exercises both selections. To predict the last row of the cleanup table, the model must also run the finalizers and let a failure change the outcome.

Delimiters can coexist with automatic cleanup. [Racket's `dynamic-wind`](https://docs.racket-lang.org/reference/cont.html) arranges work on exits and on re-entry through continuations. A resource released permanently on exit raises a further question for re-entry. Who supplies a valid resource for the next visit? The CoD far return leaves no resumption of the abandoned work, so this particular obligation never arises.

Conversely, restricting a continuation to **at most one** resumption still allows zero. The [OCaml manual](https://ocaml.org/manual/5.3/effects.html) explains how a suspended task can hold a resource indefinitely if its handler neither continues nor discontinues it. In the CoD example, abandoning the pending computation itself requires unwinding the scopes. The caller has no separate decision to make about disposing of a captured continuation.

The comparison supports a local claim. CoD puts the destination, non-escape and cleanup obligations in the contract of this source construct. A library author may rely on them across a separately authored caller. A CPS translation or a delimited-control system can enforce the same obligations. Establishing that correspondence requires accounting for failure as well as the successful answer.

## If identity is a value, does everything reduce to values?

A value can name an operation. The integer 7 could designate a command in a dispatch table just as easily as it could denote a score. In the former use, which command it names depends on an interpretation. The distinction matters even for functions. A pure function can give a rule directly, while a number naming that function needs a convention connecting the two.

Suppose a pure evaluator keeps a table of active installations, a stack of return destinations and a list of pending cleanups. It can represent an operation by a value and interpret its invocation as a pure transition on a model of the running program. For the game it might compute the following steps. The notation describes one possible evaluator.

```text
resolve(environment, endGame)       = installation
destination(installation)           = d
unwind(stack, pending_return(d, 42)) = (remaining_stack, outcome, trace)
```

The identifier `d` can be an integer. The entire stack can be a value. Even the transition function can be a value in the language used to write the evaluator. A closed model of both games can therefore be purely functional all the way down.

What, then, does *Invaluable* add?

Consider two transformations of that model. First rename every private destination consistently, including all references to it. Assuming these names are fresh and unobservable except through the relationships they encode, the same callers receive the same answers in the same order. Now preserve every name but change the inner installation to point at the outer destination. The first score goes directly to the application and the outer game's next move disappears. Preserving the token is neither necessary nor sufficient for preserving this relationship. Publicly observable identities, such as a declaration UUID in a diagnostic, must of course retain their specified representation.

The distinction also matters when an evaluator offers a value to a client. A client can copy a description of a departure and inspect both copies. Does it have the right to complete the same pending invocation twice? The two copies settle nothing about that right. A model can enforce it by passing on an updated state in which the activation has retired. Running the transition twice on copies of the *old* state explores two possible histories. It does not complete one invocation twice in a single history.

This gives two different senses to the suggestion that values are fundamental. As a medium of representation, values suffice for the model just sketched. As a criterion for replacing part of a running computation, equality of the payload or identifier alone is too weak. Equality of a sufficiently rich denotation can work precisely because that denotation includes how the computation acts in each permitted context.

The word *Invaluable* marks what an account of an interaction must preserve even when every component of its formal description is a value. The counterexample concerns a choice of abstraction. It makes no claim that a pure language lacks the power to describe control, or that a program must represent a destination explicitly at runtime.

## Conclusion

A callback can send the same integer to its invoker, to the caller of a library operation or to the caller of its supplier. The same declared operation can reach different activations of the same code. Even after the correct activation has been selected, cleanup can prevent the prepared answer from arriving. These are three separate ways to lose information in an account of application.

Our proposal is to judge a replacement by the uses still available to the surrounding program. For a loan, can another writer still change what the borrower reads? For a far return, does the right caller continue, after the required cleanup, with the surviving outcome? Both questions admit pure mathematical answers. Both require the model to preserve a live relationship.

The prompt argument covers synchronous exits with immediate outward return and unobservable cleanup. The game shows what a more general correspondence must preserve. Resumption would add a different obligation. In the [reference program](examples/ScopedLoopExits.hs), resuming the context `1 + □` with 2 and again with 3 gives two answers, 3 and 4. What would justify the second use if the first had discharged the only obligation to release a resource? A general equivalence for resumable control remains open.

---

The [companion study on action composition](OsOP.md) examines what the next caller can rely on. In the [CoD composition experiments](https://github.com/e-wrks/cod-effects/issues/27), preserving an action’s cap through generic sequencing still left the caller responsible for supplying evidence for a further operation. The [extended study accepted in PR #48](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md) retains the detailed composition experiments, the fixed-answer machine and the separate-compilation analysis.
