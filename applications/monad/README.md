# Effectful Lambda — The Ultimate Trivially Composable Monad Library

Read **`action[-> A] throwing X from F in O`** as “a computation I can run to obtain an A.” A Haskell reader can think of `request :: IO Quote`: holding the request gives the desk a computation, and executing it obtains the quote. In CoD the desk calls `request()`. The receiver lives in O, X bounds its checked failures, and F lists the dynamic bindings needed at invocation. A second call can obtain a different quote under a different tariff. [Reading the action type](protocol.md#reading-an-action-type)

**Trivially composable** describes the work required of a monad author. The freight team writes its domain operations and declares their `throwing` and `from` effects. The audit team does the same for reporting. Those declarations are all either team contributes to composition. The shipping desk can immediately write `request >>= book >>= report`. Both teams use one implementation of `>>=` from a library written independently of them. [Freight declarations](surface/freight.cod) · [Audit declarations](surface/audit.cod) · [Shipment](shipping.cod)

The [shared library](surface/monad.cod) declares `data (>>=)` with two `action` fields. Its factory selects two receivers in one owner. Its call method obtains the first field’s result and passes it to the second. Type parameters carry the two checked-exception sets and the two incoming-symbol sets. The library writes the union formula once for every compatible pair of actions. Its Boolean operators use the same field and union rules. Their call bodies use ordinary short-circuit `&&` and `||`. This lets accounts and supervisors compose independent approval decisions. The archive example below retains the existing proposed `cod/lang` mapper vocabulary.

The library defines `join` for a computation that selects another action. When the desk already has an issued report ID, `issued = pure(issued_id)` constructs a `pure[ReportId]` receiver in the field’s owner. Its one-argument constructor saves the ID and its niladic call operator returns it. In [`filing_for_quote`](shipping.cod), a low quote selects an issued report ID and a high quote selects a fresh filing. Calling `request >>= policy` obtains the quote and returns that selection. Calling `join(request >>= policy)` also invokes the selection. Only the fresh filing issues a report. The [engineering analysis](protocol.md#implementing-the-library) traces these declarations through separate compilation, receiver storage and invocation.

The desk can also keep the selected report with `make pureref IssuedReport (planned `e-wrks/cod-seed`) in desk`. If the desk switches to another report, the saved action still returns the original. Correcting that report changes the number seen by a later reader. An ID already saved with `pure(issued_id)` keeps its original number. [Report correction example](protocol.md#remembering-a-number-or-a-report)

These files serve two different experiments. The proposed library and its client are source examples for compiler delivery. The [runnable shipment](__main__.cod) uses ordinary products and explicit calls, with both pointer widths and a finite owner budget. Its observed traces are below.

## Mapping an issued report

```cod
action shelved = (shelf_for_batch · filing_batch) <$> report
```

What does this expression describe? Read the parentheses first. `filing_batch` maps an issued `ReportId` to a `FilingBatch`. `shelf_for_batch` maps that batch to an `ArchiveShelf`. The middle dot composes those two functions right to left. A retrieval clerk looking up report 171080 gets batch 171 and shelf 17. That lookup works from the printed ID alone. At a shelf boundary, issued IDs 179999 and 180000 give shelves 17 and 18 respectively, with no reporting destination installed.

Now read `<$> report`. The issuing desk starts with a `BookingOutcome`. It needs to issue the report under the current reporting destination, then give the clerk the shelf for the newly issued ID. Mapping the shelf function over `report` does exactly that. Constructing `shelved` prepares a receiver. When the desk calls `shelved(outcome)`, the action issues one report and applies the shelf function to its result. The expected trace contains one report marker (33) and the answer 17. Looking up an already issued report produces the shelf directly. [Proposed source for both desks](shipping.cod) · [Executable filing rules](audit.cod)

## What can you substitute?

```cod
action two_maps = shelf_for_batch <$> (filing_batch <$> report)
action one_map  = (shelf_for_batch · filing_batch) <$> report
```

With both actions prepared, give each the same live inputs and effects. Each reports once and gives the same shelf. The first form constructs two mapping receivers. The second constructs one. The budget example below shows why a substitution valid for invocation can change observable behavior during preparation. The booter must compile the written `·` expression and preserve its function-value type. For the two named archive functions, a shared composition entry can consume their statically selected identities in order. This proposal revises the [earlier code-generation requirement](https://github.com/e-wrks/cod-lang/blob/main/design/SymbolicDynamicScope.md#function-composition). The current executable comparator writes the pure composition as `shelf_for_batch(filing_batch(id))` and builds the two receiver shapes explicitly. [Invocation laws](protocol.md#functor-and-the-mapped-receiver-type)

## What can you repeat?

In `request >>= book >>= report`, each stage receives the preceding stage’s normal result. The `shipment` factory returns a lexical action view in the caller’s owner O. After the factory returns, `charge` still has the selected receiver. It installs the tariff and reporting destination and calls `job()`. Each new call to the *whole* workflow obtains a quote. [Shipment and charge](shipping.cod)

Sometimes the policy needs one quote and *two uses of the remainder*. The runnable example supplies that remainder as a `here` filing body. On the two-shot path, the trace reads `21 33 271 33 172 271`: one quote, two filings with distinct answers, then their maximum. The body can be used repeatedly during its supplying call. The paper asks when the compiler can give the same remainder an owner-bound action representation directly from the surrounding expression. [Delimited-control comparison](../../papers/EffectfulLambda.md#which-equivalence-could-we-establish)

## Run it

The executable prototype is ordinary CoD. From the repository root, use a hosted booter installation and its companion Clang on PATH:

```sh
cod-booter --run applications/monad/__main__.cod
```

The [entry](__main__.cod) runs the shipment twice, once with a 32-bit and once with a 64-bit region. The [executable graph](demo.cod) allocates each leaf and each binary composition as a real ADT with ordinary same-owner reference fields. It expands the calls explicitly for this shipment and its eligibility rule. The actual pricing, booking, reporting and predicate effects come from the same [freight](freight.cod) and [audit](audit.cod) procedures as in the proposed source. No preparation tool or generated input is required.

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

The final three runs at each width quote once and synchronously forward the caller’s filing body to the archive policy. The policy invokes it zero, one or two times before the supplying call returns. [Callable lifetimes](protocol.md#what-keeps-a-callable-usable-for-its-next-invocation) The traces are `21 0`, `21 33 271 271` and `21 33 271 33 172 271`. The last number is the highest batch filed, or zero when the policy declined. The [paper](../../papers/EffectfulLambda.md) uses this explicit remainder as a control for a proposed compiler-generated resumption.

At booter revision `a83192d4` the positional object command and the hosted run both succeed. Three single-edit object controls reject: allocate the booking limit in a second region before linking it into the first, pass the quote directly to the report procedure that requires a booking outcome, or remove the installation of `@on_duty`. The standalone declaration checker on that revision stops earlier at the imported branded quotation result with a checked exception. The booter also rejects the proposed operator syntax in [shipping.cod](shipping.cod). The executable establishes the behavior of the concrete graph. Checking the action fields and compiling calls through the library are required booter work. Delivery plan (planned `e-wrks/cod-seed`)

## Research question

The proposed paper thesis is that ordinary library authors can give these receivers their sequencing, mapping and invocation rules. Its first test is an imported sequencing operator whose call body and two action fields are visible in library source. The first production HLVM workload is an external `cod.grammar` read by the installed `pcl.cod` executor. A [two-writer grammar experiment](protocol.md#external-codgrammar-as-the-first-hlvm-workload) exercises new recursive compositions and an unsupported rule kind with an unchanged reader. The [paper draft](../../papers/EffectfulLambda.md) also studies delimited control and space use. Capturing the remainder of an arbitrary caller would require separate evidence. [Invocation laws](protocol.md#functor-and-the-mapped-receiver-type) · [CoD world preparation](https://github.com/e-wrks/cod-lang/blob/main/design/AheadOfTimeExecutionPreparation.md#selected-worlds-and-required-dynamic-context) · [Wadler, *Monads for functional programming*](https://homepages.inf.ed.ac.uk/wadler/papers/marktoberdorf/baastad.pdf)
