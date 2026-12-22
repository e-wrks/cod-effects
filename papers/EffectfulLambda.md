<a id="effectful-lambda--what-can-one-action-library-share"></a>
<a id="effectful-lambda--the-ultimate-union-of-values-and-invaluables"></a>

# Effectful Lambda — The Ultimate Union of Values, Invaluables, and Effects

## Abstract

To what extent can we model the world by pure computation over immutable values? A value is identified by what it is. To say that something has changed, we must recognize it as the same thing precisely where its observed values differ. We trace this judgment from a single observer to a rule that independent authors can share. We call an entity whose identity in a model depends on such a judgment an *Invaluable*. A mutable slot is the simplest example. A live return destination is a more revealing one. In CoD, two identical requests can end different games, and cleanup can prevent a score from arriving. Pure computation can describe these outcomes once we specify what must count as the same. We ask what authors gain by expressing that agreement directly.

## What makes an entity an Invaluable?

### In what sense does a value identify itself?

How many sevens are there in `7 + 7`? There are two occurrences of a numeral. In the integers there is only one seven. No question remains about *which seven* the addition received on the left.

This is the sense in which a **Value** is self-identifying. Within its domain, *what it is* settles *which one it is*. Referential transparency gives this idea a practical expression. We can replace a pure expression denoting seven by seven wherever its value is used. The resulting seven carries no trace of which expression supplied it.

What could seven *describe*? It might be a score, a count of games or the number assigned to a game. The integer alone settles none of this. Even a numeral describing an integer spans two domains. An interpretation connects a string of marks to a number. A pure function can express the interpretation. What makes it the right one for our purpose?

### What has to stay the same for anything to change?

Suppose I observe 17 and later 42. I have observed a difference. Have I observed a change?

I can answer only if I can say *what* went from 17 to 42. If I read two different counters, both may have stood still. If I read the same counter twice, its reading changed. In saying that something changed I have already made a judgment of sameness.

We call the cognitive capacity to recognize something as the very thing encountered before **sameness identification**. It works in both directions. I can recognize one counter across different readings and distinguish two counters whose readings have always agreed.

Let `a` and `b` be distinct mutable slots containing 17. Let `c` refer to one of them. Write 42 through `a` and read through `c`. I get 42 if I chose `a` and 17 if I chose `b`. Even before the write, the slots differed in what could happen through them. The slot has an identity independent of its present contents.

Now make both slots permanently immutable and allow only reads. If their contents agree, substituting one for the other preserves every permitted observation. In this model they can collapse to one value. What work would a further distinction between two entities do?

Allow a caller to ask whether `c` refers to `a`, and the answer can differ even though the contents never will. We have given a relation an observable consequence of its own. Of course, granting a test for identity already assumes the very distinction we are trying to explain.

**Change presupposes identity. Does identity presuppose mutability?** The harder question is whether the identity of an immutable entity can matter without anyone asking for it directly. To answer it we must look beyond the entity itself. What difference could substituting one for the other make *to someone else*?

### Who says it is the same world?

Consider a pure transition function.

```text
step(w₀, op) = (w₁, answer)
```

Neither value changes. What licenses us to say that *one world* has changed? We could read the values as descriptions of alternative worlds, or as successive states of one world. Even the subscripts express an interpretation we brought to the equation.

If we say that an *interaction* took place, who was affected? How did the operation change what that participant could observe or do? Even framing the question commits us to identifying a participant across the situations we compare. What changes may be the participant’s relation to something that itself stays fixed.

Put the same identifier in both records. We have gained an equality of values. Reuse the number for a new entity and the equality survives while the identification fails. An identifier can carry a judgment of sameness from one computation to another. What gives it that authority?

<a id="recognizing-the-same-thing-again"></a>

### Recognizing the same thing together

Set aside how a subject recognizes its own continuity. Grant two observers the ability to track a pair of counters over time. One calls them `a` and `b`, the other `x` and `y`. Every reading so far has been 17. Does `a` refer to `x` or `y`?

Either correspondence preserves each observer’s entire history of readings and judgments of sameness. Yet if the first writes 42 through `a`, one correspondence predicts that the second will read 42 through `x`. The other predicts 17.

Here the argument is holistic in a specific sense. The two individual accounts together leave a joint prediction undetermined. What is missing is a relation between perspectives. The observers might discover it by interacting. Two designers might stipulate it when they decide what their respective programs will share. A pure model can represent either correspondence. Choosing which one it must preserve requires a judgment about the world being modeled.

We call an entity an **Invaluable** when its identity in the model depends on an external judgment of what counts as the same. The judgment belongs to the people who design and use the model. Agreement cannot make two physical counters one. It establishes the criterion by which the participants will recognize an entity in their model.

An **Effect** is what an operation does to the participants in an interaction. A write changes what another participant can read. A far return changes who can continue.

Could we encode the agreement as a value? Certainly. An immutable table recording that `a` and `x` designate one slot would do. Its equality as a table is settled by its entries. Its correctness as an account of what the two observers share can be challenged by a single write. This is why the distinction survives representation by values. It concerns the roles things play in a model and adds no declaration kind to CoD.

## What does β-reduction substitute?

One caller can hold both perspectives. It can retain its original access to a counter and receive a loan from a function. Do the two paths still lead to the same slot after the function returns?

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

Here seven is the Value, the live return destination is the Invaluable and the far return is the Effect. Where is the mutability in this example? The link from the supplied body to its return destination stays fixed throughout the call. Its identity matters because substituting a different destination changes who gets to continue. No one needs to compare the destinations or write into them. The observable change is in the work that remains to be done.

Three different control instructions distinguish the rows. To see why even the *same* instruction needs a criterion of identity, let two invocations of one procedure be active together.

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

The game author and the input author have to mean the same thing by *this game*. The game author writes the relationship once in `effect @endGame = (score) => { return score }`. Each execution of that line establishes the particular destination. The input author requests the exit without knowing the nesting depth. The [intervening helper](https://github.com/e-wrks/cod-seed/blob/main/workloads/level-2/game-exits/Relay.cod) simply calls the input procedure. It has no game identifier to forward and no special outcome to unpack. Its incoming requirements still have to be met.

A pure evaluator could keep a table of installations, represent each destination by an integer and interpret `pending_return(d, 42)` against a stack of cleanup obligations. Consistently rename its private integers and the same callers still receive the same scores. Keep every integer but redirect the inner installation to the outer destination and the outer game loses its next move. The model succeeds when it preserves the relationship the authors agreed on.

Our engineering hypothesis is that expressing this relationship directly lowers the recurring cost of change. A useful comparison would give two teams the same working game, one with scoped exits and one with an explicit protocol for forwarding outcomes. Ask each to add a confirmation screen between the game and input handling. A win must still reach the current game, a quit must cross the screen, and a failed screen cleanup must withhold the score. Compare which authors must revise their interfaces and how much code each must inspect to explain all three outcomes. The existing examples establish the behavior a comparison must preserve. They leave the relative cost open.

## Conclusion

A difference between values becomes evidence of change only when we can say what remained the same. A mutable slot makes that dependence easy to see. A far return goes further. Two identical requests can have different consequences solely because they belong to different live invocations. The authors must agree on whose invocation counts, even if their programs never exchange a name for it.

Effectful λ-application brings Values, Invaluables, and Effects together. One call can deliver a saved reading alongside access to the counter. Another can leave its supplier altogether. Pure computation can describe both once the model says what must remain the same through change.

The far-return argument covers synchronous exits that abandon the intervening work. The game traces show why a comparison must include cleanup and failure. They leave open how to preserve those obligations across general resumption, and whether expressing these relationships directly in CoD reduces the work of maintaining a program.

---

[OsOP & COP](OsOP.md#which-choice-survives-a-result-change) asks what the next caller can rely on after generic sequencing. In [an earlier version of this paper](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#which-guarantee-survives-a-public-result), `changed = twice(x, to_number, to_bit)` preserves the parser’s cap through two changes of result type. The caller still needs evidence for `Alternative[TextParser]` to write `changed <|> fallback`. The [parser experiments](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#the-family-survives-does-commitment) trace when the fallback runs.

See also the [fixed-answer machine](examples/TailTransfer.hs) and the [independent reader](../applications/monad/protocol.md#how-far-one-dbmr-can-take-a-prebuilt-reader).
