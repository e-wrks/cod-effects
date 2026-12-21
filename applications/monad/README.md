# Composing actions with the bundled `monad` library

How can independent modules agree on a callable interface while choosing different ways to handle the same result? [Effectful Lambda](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#one-action-two-questions) and [OsOP & COP](../../papers/OsOP.md) use this client to test a proposed account of an action. The program exercises the installed library. Its successful calls leave open what a public result needs to guarantee for the next composition.

## What the library supplies

The [working specification](https://github.com/e-wrks/cod-lang/blob/c4f6aaf536adbeb35b9870224290439e82a8a620/spec/libraries/Monad.md#migration-from-v030) assigns `<&>` to source-first mapping and names conjunction `both`. In [v0.3.0](https://github.com/e-wrks/cod-lang/blob/v0.3.0/spec/libraries/Monad.md#operation-families), `<&>` meant conjunction. The local [historical source](surface/monad.cod) records that earlier interface. The client imports `"monad"` from the installed library.

An `action[-> A] throwing X from F in O` is a computation that takes no arguments and produces an A on normal completion. Its receiver lives in O, X bounds its checked failures and F lists the dynamic bindings needed at invocation. Preparing the action selects the receiver. Invoking it twice under different bindings can produce different answers. [Reading an action type](protocol.md#reading-an-action-type)

The authors of [freight](surface/freight.cod) and [audit](surface/audit.cod) supply operations and their invocation contracts. A third module writes [`request >>= book >>= report`](shipping.cod). The second bind needs a guarantee about the result of the first. The [library experiment](https://github.com/e-wrks/cod-lang/blob/161eac0/spec/libraries/Monad.md#proposed-capabilities-for-composition) asks whether a generic caller can keep that guarantee through a `Monad` requirement.

The [bundled library](https://github.com/e-wrks/cod-seed/blob/53bc42559a6080b0a913eafbac897a4085a90994/booter/library/monad/__modu__.cod) stores the two operands of `>>=` in typed action fields in one owner. It passes the first action’s normal result to the second. Its public contract combines both checked-exception ceilings and both sets of required bindings. A failed first call skips the second.

A Boolean result exposes a different choice. With `source <&> mapper`, false reaches the mapper. With `both(source, policy)`, false skips the policy. The [Boolean control](https://github.com/e-wrks/cod-seed/blob/53bc42559a6080b0a913eafbac897a4085a90994/workloads/level-2/monad-action-mapping/__main__.cod) distinguishes those outcomes. In the shipment’s `both(item, customer <|> supervisor)`, a false stock check skips both approval checks and a true customer approval skips the supervisor.

The library defines `join` for a computation that selects another action. When the desk already has an issued report ID, `issued = pure(issued_id)` constructs a `pure[ReportId]` receiver in the field’s owner. Its one-argument constructor saves the ID and its niladic call operator returns it. In [`filing_for_quote`](shipping.cod), a low quote selects an issued report ID and a high quote selects a fresh filing. Calling `request >>= policy` obtains the quote and returns that selection. Calling `join(request >>= policy)` also invokes the selection. Only the fresh filing issues a report. The [engineering analysis](protocol.md#implementing-the-library) traces these declarations through separate compilation, receiver storage and invocation.

The desk can also keep the selected report with `make pure[ref IssuedReport](desk.current) in desk`. If the desk switches to another report, the saved action still returns the original. Correcting that report changes the number seen by a later reader. An ID already saved with `pure(issued_id)` keeps its original number. [Report correction example](protocol.md#remembering-a-number-or-a-report)

The [library client](shipment.cod) exercises the imported operators. The [explicit-call comparator](__main__.cod) uses ordinary products and calls to check a wider range of control and allocation behavior.

## Mapping an issued report

The [working language](https://github.com/e-wrks/cod-lang/blob/41c8d110110545d5249bcfb7a1254708a13b9a63/spec/Calls.md#owned-callables) lets one declaration serve direct lookup and storage in a plan. With both operations declared as plain `functor`, the desk can write

```cod
val shelf <- shelf_for_batch(filing_batch(id))
action shelved = (shelf_for_batch · filing_batch) · reporting
action ready = shipment(request, limit, report) <&> filing_batch <&> shelf_for_batch
```

The direct call needs no desk allocation. The composition borrows the reporting receiver and prepares the two function receivers in its owner. Calling `shelved(outcome)` issues one report. The ready action needs no argument. A failed quotation skips both conversions. Report 171080 goes to batch 171 and shelf 17.

**Running the installed compiler.** [shipping.cod](shipping.cod) uses two explicit data receivers over the [direct functions](audit.cod). It uses `·` for the unary path. On the niladic path the installed checker rejects `ready <&> batch` with code 2 for the explicit BatchOfReport receiver. We use `ready >>= batch` and then `filed >>= shelf` in this control. Both functions are total, add no effects and consume just the previous result. Bind has a broader input contract. This comparison cannot verify function-only admission, singleton sharing or the cost of the new declaration.

The [earlier mapper](https://github.com/e-wrks/cod-effects/blob/04c59ef01464327396affe5c037ba900ab8b0217/applications/monad/shipping.cod#L80-L103) uses the retired family markers. To compare the two versions, run the commands below at that revision and at the current revision. The shipment and explicit comparator produced byte-identical output across revisions, 31 and 134 lines respectively.

## What can you substitute?

Staging the two report mappings through separate unary compositions or composing the functions before mapping can produce the same shelf and one filing. The two expressions can differ during construction. Each receiver requires storage in the actual owner, and an earlier refusal can skip later preparation. The explicit-call comparator exercises both receiver shapes and a hard owner budget. [Invocation laws](protocol.md#functor-and-the-mapped-receiver-type)

## What can you repeat?

In `request >>= book >>= report`, each stage receives the preceding stage’s normal result. The `shipment` factory returns a lexical action view in the caller’s owner O. After the factory returns, `charge` still has the selected receiver. The writable booking limit gives it authority to construct the job in that owner. It installs the tariff and reporting destination and calls `job()`. Each new call to the *whole* workflow obtains a quote. [Shipment and charge](shipping.cod)

Sometimes the policy needs one quote and *two uses of the remainder*. The runnable example supplies that remainder as a `here` filing body. On the two-shot path, the trace reads `21 33 271 33 172 271`: one quote, two filings with distinct answers, then their maximum. The body can be used repeatedly during its supplying call. The paper asks when the compiler can give the same remainder an owner-bound action representation directly from the surrounding expression. [Delimited-control comparison](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#which-equivalence-could-we-establish)

## Run it

From the repository root, use a hosted booter with the [bundled mapping and Boolean API](https://github.com/e-wrks/cod-seed/blob/53bc42559a6080b0a913eafbac897a4085a90994/booter/library/monad/__modu__.cod) and its companion Clang on PATH. The first command runs the shipment through that library. The second runs the explicit-call comparator.

```sh
cod-booter --run applications/monad/shipment.cod
cod-booter --run applications/monad/__main__.cod
```

The first command prints 31 lines. The direct calculation gives 17. On success each of two calls gives shelf 17, encoded together as 1717. A failed quote returns the original shipment ID 2. The correction checks each give 1. Joined selection returns 171080 for the saved action and 171089 for a new report. Only the latter emits marker 33 in that comparison.

The [comparator entry](__main__.cod) runs the shipment twice, once with a 32-bit and once with a 64-bit region. The [executable graph](demo.cod) allocates each leaf and each binary composition as a real ADT with ordinary same-owner reference fields. It expands the calls explicitly for this shipment and its eligibility rule. The actual pricing, booking, reporting and predicate effects come from the same [freight](freight.cod) and [audit](audit.cod) procedures as in the library-based shipment. No preparation tool or generated input is required.

Each width yields the following observations, in order. Each number is printed on its own line.

| Operation | Trace | Meaning |
| --- | --- | --- |
| Prepare the shipment, then replace the pending root | `11 12 13 9` | The root now selects shipment 9. The composed ADT still selects shipment 2. |
| Apply tariff 78 with limit 100 | `21 31 33 171080` | Quote 80 books and the first report destination receives the outcome. |
| Apply tariff 128 with the same limit | `21 32 33 272130` | Quote 130 goes to referral and uses the second report destination. |
| Apply tariff zero | `21 92` | The caller catches `QuoteUnavailable` for shipment 2. Booking and reporting are skipped. |
| Lower the original limit to 70 and repeat the first tariff | `21 32 33 172080` | The same workflow now refers quote 80. A snapshot of the limit at composition would incorrectly book it. |
| Invoke the mapped shipment, then give it tariff zero | `21 32 33 172` / `21 92` | The mapped result is batch 172. The second call delivers the original checked failure. |
| Invoke the mapped report with two outcomes and two destinations | `33 171` / `33 172` / `33 272` | The same mapped receiver takes a booking outcome on every call and reads the current destination. |
| Find an archive shelf using two maps, then one composed map | `33 17` / `33 17` | Each calls the underlying reporting operation once and yields the same shelf. |
| Prepare all three eligibility receivers | `41 42 43` | Preparation is eager. |
| Apply three different eligibility policies | `51 0` / `51 52 1` / `51 52 53 1` | Out of stock skips both approval calls. Preapproval skips the supervisor. The third policy calls all three. |

After the two shipment runs, the four construction calls print `102 7 102 7`. In each width the smaller owner budget admits the booking composite and report receiver, then refuses construction of the final composite. The catch reads 2 and 100 from the still-live first link. The larger budget completes the graph and the caller reads order ID 7. No tariff or report destination is installed for these four construction calls.

The identity-map control prints `33 171080 61` and `33 171080 33 171080` at each width. Both budgets admit the original report. Marker 61 identifies the smaller budget's refusal to construct the additional mapping node. The larger budget admits that node and its invocation preserves the report ID.

The final three runs at each width quote once and synchronously forward the caller’s filing body to the archive policy. The policy invokes it zero, one or two times before the supplying call returns. [Callable lifetimes](protocol.md#what-keeps-a-callable-usable-for-its-next-invocation) The traces are `21 0`, `21 33 271 271` and `21 33 271 33 172 271`. The last number is the highest batch filed, or zero when the policy declined. The [extended study](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#when-can-the-surrounding-expression-itself-be-a-value) uses this explicit remainder as a control for a proposed compiler-generated resumption.

## What the runs establish

The bundled client shows how one operator definition serves actions from different modules. The comparator shows that an extra receiver can make construction fail even when invocations would agree. Neither run establishes that a precompiled library can accept every future action or capture an arbitrary caller’s continuation. The [paper](https://github.com/e-wrks/cod-effects/blob/279937c266884ebbda6d5674993df31c63b5fa70/papers/EffectfulLambda.md#what-would-establish-the-thesis) describes the further evidence needed. [Invocation laws](protocol.md#functor-and-the-mapped-receiver-type) · [Independent-reader experiment](protocol.md#external-codgrammar-as-the-first-hlvm-workload)
