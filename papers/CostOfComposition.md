<a id="extending-an-effect-vocabulary-and-refocusing-a-raster-computation"></a>
<a id="symbolic-effect-composition-and-comonadic-refocusing-in-cod"></a>

# The Cost of Composition — When M × N becomes M + N

*Working paper · [Developer guide and runnable examples](../docs/ScopedEffectComposition.md)*

## Abstract

When a library adds an operation, must every enclosing scope learn to forward it? We compare two representations of the same routing obligations. Explicit adapters for every pair of $M$ operation interfaces and $N$ scope forms require $\Theta(MN)$ definitions. In CoD, lookup by lexical identity lets one rule carry an operation through any number of transparent scopes. We prove preservation of the operation’s observable behavior across those scopes and construct an $O(M+N+K)$ source bound for bounded definitions and $K$ explicit interaction rules. A new transparent scope requires zero adapters for existing operations. A counting argument shows why arbitrary independent policies for every pair can still require $MN$ bits.

## What does an extension cost?

Suppose a detector gains a request for manual inspection. Its author supplies the request and a provider. A scope that adjusts camera gain has no reason to mention work orders. A shadow deployment, however, must decide whether a request can open a real order. How can we eliminate the first integration cost while retaining the second decision?

Fix the supported programs, admissible owners and required observations. We count **authored routing source** for a reusable library and its integration into an application. The marginal cost of an extension is the source its author must add or change while preserving existing contracts. Generating all possible client programs is outside the task.

## Where the M × N obligations arise

Let a row denote an independently named operation interface and a column an independently authored scope form. A cell asks how a client can use that interface inside that scope. In a *pairwise encoding*, each supported cell needs its own declaration, even when the method simply forwards the request.

For a full rectangle there are $MN$ distinct obligations. Assume each adapter has bounded size. One declaration per cell then supplies both a lower bound and a construction. Thus the pairwise routing cost is $\Theta(MN)$. A new row needs $N$ declarations, a new column needs $M$, and adding both needs

$$
(M+1)(N+1)-MN=M+N+1.
$$

For partial coverage count only required cells. In a fixed stack with one native interface per layer and a client using all $n$ interfaces, the successive layers need $0,1,\ldots,n-1$ crossings. That gives $n(n-1)/2$ crossings plus $n$ native definitions. Supporting every order requires both directions for each distinct pair, hence $n(n-1)$ crossings.

The [three-transformer example](examples/ThreeBusinessTransformers.hs) makes the unit of account concrete. Its fixed order is `CameraT (GainT (ReportT Identity))`.

| Requested interface | `CameraT` | `GainT` | `ReportT` |
| --- | --- | --- | --- |
| `MonadCamera` | Native | Other orders | Other orders |
| `MonadGain` | Fixed order | Native | Other orders |
| `MonadReport` | Fixed order | Fixed order | Native |

Counting only the three capability classes, the fixed order uses six instance heads and eleven method bindings. All six orders together use nine heads and fifteen bindings. The count depends on the representation. [Modular lifting](https://www.fceia.unr.edu.ar/~mauro/pubs/mmt/mmt.pdf) or a shared forwarding rule can cover multiple cells. Charge such a rule once wherever it applies. Repeated uses of one interface, such as [five journals](examples/ComposedTileReport.md), also do not create five independent interfaces.

<a id="additive-source-extension"></a>
<a id="when-m--n-becomes-m--n"></a>

## Why transparent scopes need no pairwise adapters

### Counting the things authors must supply

Count declarations, references and other syntax nodes, treating an identifier as one symbol. Include the library, registrations, providers, implementation selections, application wiring and inputs to generators. Count a shared definition once and every explicit use where it is written. A central dispatcher edited for each new pair incurs the same charge as separate adapters.

Let $C_0$ cover the fixed lookup, checking and restoration machinery. Write $u_i$ for the size of interface $i$ with its provider and integration, $v_j$ for scope $j$ with its installations and integration, and $w_k$ for an additional interaction rule with its wiring. Assign each piece of source once. The issue is whether these descriptions suffice **without any further source for transparent crossings**.

### What must a crossing preserve?

Model the active environment $E$ as a map from lexical identities to bindings. A frame $F$ supplies a partial map. For identity $x$, nearest-binding lookup is

$$
(E \oplus F)(x)=
\begin{cases}
F(x) & x\in\mathrm{dom}(F),\\
E(x) & \text{otherwise}.
\end{cases}
$$

Fix a request with its arguments, dispatch and [invocation mode](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#procedure-call-forms). Both `behave` and `perform` select the active handler. The former uses current bindings and the latter uses the required bindings saved at installation. Include in the request’s dependencies the handler selection, all transitively consulted bindings and the resources reached through them. Saving a binding to a mutable target leaves later writes to that target visible.

The following conditions suffice for a scope to be **transparent for this request**. They must hold on each admitted path through the nesting.

1. It runs its body once with the agreed inputs, propagates the result or checked failure and restores its frame on either exit.
2. Its frame binds none of the required identities. Entry and exit code neither interfere with the resources observed by the request nor add events to its observed trace. A write through a differently named alias can violate this condition.
3. The call remains admissible. Required bindings are available, the selected implementation is unchanged and the actual owners remain live with the required access.

Assume deterministic steps for fixed inputs, including external responses. Compare executions with the same inputs and intervening client operations. Observe the request’s destination, ordered events, result or failure and changes to the relevant resources. Independent work private to a scope falls outside this projection.

### Why transparent frames compose

**Lemma.** Inserting a finite sequence of transparent frames preserves the projected observations of the request.

**Proof.** With no added frame the executions coincide. Suppose the first $r$ transparent frames preserve the required bindings and resource state at the call. Push one more. For every required identity the lookup equation gives the preceding binding. The new frame’s entry work preserves the relevant state. Hence the same handler is selected, with the same current or saved dependencies, and the request produces the same observations.

On return or checked failure the innermost frame is removed first. Its exit work preserves the observations and passes the outcome outward. Applying the induction hypothesis to the remaining frames restores the original bindings. The request’s own writes survive this unwinding. This proves the claim for any finite nesting satisfying the conditions at each crossing. ∎

### Deriving the source bound

**Theorem.** If every crossing is transparent or covered by an explicit interaction rule, the construction below requires $O(M+N+K)$ authored source under bounded local descriptions.

**Construction.** Give each interface one identity per operation and supply its provider once. Each scope describes only the bindings it introduces. Use the common lookup rule at every request. By the lemma, removing an explicit forwarder whose sole meaning was transparent passage preserves the required observations. Repeating this elimination leaves only the interface and scope descriptions plus the rules for intentional interactions. Consequently the construction costs at most

$$
C_0+\sum_{i=1}^{M}u_i+\sum_{j=1}^{N}v_j+\sum_{k=1}^{K}w_k.
$$

If the three sizes are bounded by constants $a,b,c$, respectively, this is at most $C_0+aM+bN+cK$. With transparent crossings throughout, $K=0$. Since each independent interface and scope still needs a declaration, the resulting source size is $\Theta(M+N)$ in that fragment.

For the **marginal** bound, freeze the old definitions. Append the new interfaces, scopes and rules, including their registration at extension points. The lemma applies to new crossings in either order. No old forwarder needs editing. For extensions that preserve the assumptions, the additional source therefore satisfies

$$
\Delta C \le a\,\Delta M+b\,\Delta N+c\,\Delta K.
$$

In particular, adding one interface and one scope with no new interaction costs at most $a+b$, independent of the $M+N+1$ new cells. The argument depends on the edits in the construction. A bound on total size alone would permit a complete rewrite on each extension. If a scope must enumerate every operation, its $v_j$ grows with $M$ and only the sum-of-sizes bound survives. The same applies to per-pair proof declarations or explicit wiring. ∎

CoD’s [`knowhow` inheritance](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#inheriting-knowhow-implementations-through-caps) illustrates the accounting. [`Inspection extends Ordinary`](examples/scoped-inspection/Detector.cod) lets the library’s `Monad[Ordinary]` supply sequencing for `Inspection`. Another detector using that cap adds no sequencing method. Conversely, [two caps admitting the same effects](examples/scoped-inspection/Preference.cod) can choose different actions. Charge those implementations separately.

<a id="composing-retry-and-publication"></a>
<a id="compose-the-inspection-retry-and-publication"></a>

## How much information can interactions require?

Can the interaction term be dropped? In the [tile replay](examples/TileReport.cod), the first inspection fails with journal entry $(1,3)$ and the second succeeds with $(2,4)$. Staging each attempt publishes only $(2,4)$. Staging the entire retry publishes both entries. Both runs accept and finish with serial 2, four credits and gain 5. Observing only the return value and final camera state would conceal the difference. Retry may run the body twice and staging changes which writes escape. The deployment must specify their order.

One order can govern many requests. At the opposite extreme, suppose each pair independently chooses publish or discard, and a client can distinguish the choices at any one cell. Then there are $2^{MN}$ distinguishable policies. Fewer than $MN$ bits give at most $2^{MN}-1$ binary strings of all shorter lengths combined. Two policies would share a description, contradicting the distinguishing client. Thus some policy requires at least $MN$ bits across source and configuration, even with a generator. This is an information bound. It does not imply one source declaration per bit.

## Conclusion

A shared lookup rule removes the marginal cost of forwarding an existing operation across a new transparent scope. With bounded local descriptions and wiring, independent extension costs $O(M+N+K)$ in total authored source. The proof assumes admissible lifetimes and noninterference. It leaves open how often real deployments need independent interaction rules and how expensive those conditions are to check. Source counts alone establish neither runtime speed nor maintenance effort.

<a id="a-focused-grid-gives-the-rules-a-reference-semantics"></a>
<a id="recompute-the-northern-score-in-cod"></a>
<a id="three-ways-to-get-the-right-looking-program-wrong"></a>
<a id="appendix-a"></a>

The [developer guide](../docs/ScopedEffectComposition.md) works through the [routing failure](../docs/ScopedEffectComposition.md#diagnose-an-unexpected-destination), [publication order](../docs/ScopedEffectComposition.md#choose-what-a-retry-commits) and [cost of recomputing a score](../docs/ScopedEffectComposition.md#decide-when-to-cache-a-score).
