<a id="what-should-a-composed-operation-retain"></a>

# Composing Operations with Different Lifetimes — Scoped Callbacks and Region-Owned Plans

**Working paper · opening draft.** The [companion developer guide](../docs/BuildingReusableDomainOperations.md) turns the argument into API and code-review decisions.

## Abstract

When can a scoped callback and a region-owned callable plan implement the same interface? CoD ties a `here` body to its supplying activation and a reusable plan to its receiver’s owner. Neither lifetime determines when a policy is selected. A composition can snapshot a value, keep a particular live receiver, or consult a provider on each invocation. A compiler-supplied forwarding receiver lets an opted-in named operation participate in an owned plan while preserving these binding choices. We derive the observable differences among these choices and give a trace-preservation argument for a finite serial traversal. Equivalence requires agreement on binding time, feedback, control destinations and cleanup. For repeated use after construction, each invocation must supply fresh execution state and any callbacks whose lifetime is bounded by that invocation.

## The question a caller needs answered

If a fare cap changes between preparing a search and asking it for seats, which price wins? If the consumer stops, who receives the stop? If a factory returns, who owns the next traversal? These questions admit independent answers. The paper studies three choices that an API can expose separately.

| Choice | Possible contracts | Observable consequence |
| --- | --- | --- |
| When is the policy selected? | Copy a value during preparation, bind a particular receiver, or consult this drive's provider. | Changing a value, rebinding a slot, and installing a different provider can yield three different lists of offers. |
| What must remain available? | A connection inside its supplying activation, or a rooted data graph in a named owner. | The second caller may arrive after the builder has returned or the graph has been reopened. |
| Who supplies execution and control? | Each invocation supplies an input, run state, a terminal and its valid control destinations. | Two drives can share a rule while stopping independently and releasing their own cursors. |

In CoD a region-owned plan can be an ordinary nominal ADT with a call-operator method `(())`. Use `proc` when that method performs procedural work such as consulting a dynamic service. Its receiver type tracks its owner, for example `const FareRule in G`. A bound `func … in O` functor *value* has separate storage rules. The durable representation considered here contains domain data with a typed root. One region may contain a whole plan. A reader reopening the graph must provide a compatible interpretation for its stored types and selected operations. [Callable kinds](https://github.com/e-wrks/cod-lang/blob/main/design/CallableStorageAndHereAccess.md#callable-value-kinds) · [Regional overload example](https://github.com/e-wrks/cod-lang/blob/main/design/ProducersAndTransformers.md#a-regional-functor-returned-by-an-overload) · [Owner-bearing types](https://github.com/e-wrks/cod-lang/blob/main/design/RegionalOwnership.md#owner-bearing-types-are-intrinsic)

## One mutation, three answers

Prepare a fare filter while the selected policy object X has a ceiling of 100. Before driving it, mutate **that same X** to 70 and select a different policy object Y with ceiling 90 for this drive. Supply the fares 80 and 95 in order. The collecting terminal accepts every offer and always replies true. Each row describes one contract implemented twice. The scoped supplier remains live throughout this experiment.

| Contract | Scoped connection | Region-owned plan | Offers |
| --- | --- | --- | --- |
| Preparation-time snapshot | Prepare an immutable scalar limit of 100. | Copy 100 into a scalar field in G. | 80, 95 |
| Live selected receiver | Prepare the receiver X and read its ceiling when driven. | Keep a permitted same-owner edge to X in G and read the field when driven. | None |
| Current drive's policy | Receive Y through a drive argument or consult the declared current service. | The plan method receives Y or consults the same current service. G retains the rule to apply. | 80 |

Mutation and rebinding require separate tests. Rebinding the original receiver slot to Y leaves an already prepared receiver designating X. A callback deliberately written to re-read the slot implements a different policy. Similarly, a readonly view of X governs access through that view. Another authorized writer can still change X. A client asking for an immutable published configuration needs the corresponding publication or writer discipline. For dynamic services, specify what is already bound and what is looked up at the call site. A permitted `behave` uses the binding current at execution. `perform` requests the selected handler's replay behavior. [Prepared connections](https://github.com/e-wrks/cod-lang/blob/main/design/ProducersAndTransformers.md#lexical-variables-for-open-pipelines) · [Effect lookup in a callback](https://github.com/e-wrks/cod-lang/blob/main/design/CallableStorageAndHereAccess.md#an-effect-in-a-here-callback)

The matrix yields two concrete counterexamples to simple storage heuristics. Copying X's ceiling into a regional ADT changes the live-receiver answer from no offers to two. Reading a mutable policy object in a scoped callback changes the snapshot answer in the opposite direction. Either change can look reasonable in a review containing only types, owners and a single unmodified run.

## What agreement during a drive means

Take a fresh fixture with a fixed cap of 100. Route A has seats priced 120, 80 and 80. Route B has one seat priced 90. The route source takes void feedback. A seat source takes Boolean feedback for *that route*. A filter replies true upstream on rejection. On acceptance it relays the consumer's ordinary reply. Each opened cursor defers its close. Both 80s are independent seats.

| Terminal behavior | Offers reaching terminal | Effect on traversal |
| --- | --- | --- |
| Always reply true | A's two 80s, then B's 90 | Both route-specific seat cursors open and close. The route cursor closes last. |
| Reply false at the first 80, then true | A's first 80, then B's 90 | False closes A's seat traversal. The outer route source advances to B. |
| Return outward at the first 80 | A's first 80 | That seat receives no normal reply. A's seat cursor then the route cursor close. The caller receives 80. B never opens. |

**Bounded proposition.** Consider the finite serial fragment consisting of a route enumeration, a per-route seat enumeration and a fare filter. Compare a scoped connection with a regional implementation after each has prepared successfully. Give both the same ordered inputs, binding contract, receiver mutations and effect responses, compatible method meanings, fresh traversal-local state, and the same terminal with a valid synchronous control destination. Assume successful cursor acquisition and cleanup for this fixture. The two implementations have the same drive trace when they execute the stages above. Observe policy reads or service requests at the points promised by the contract, ordered offers including duplicates, replies, cursor opens and closes, and the caller's result or escaping checked failure. Internal loads of a plan field are outside this domain trace.

**Argument.** Start with no route open in either implementation. An empty route stream closes without an offer. On opening a route, the two executions reach the same next seat with the same live cursors. A rejected seat records the same policy decision and receives true without invoking the terminal. For an accepted seat, both invoke the current terminal once. True advances both to the next seat. False takes both to the same route boundary, where the seat cursor closes. An outward return bypasses both normal reply paths and unwinds the active cursors from inner to outer. An uncaught checked failure from the receiving body gives the same cleanup prefix and propagates to its eligible handler. Normal exhaustion closes the seat cursor and continues the argument on the remaining routes. These cases exhaust the finite traversal. Reconstructing a result list alone would miss the false/return distinction. [Reference traversal and cleanup](https://github.com/e-wrks/cod-lang/blob/main/design/ProducersAndTransformers.md#one-fare-search-three-spellings) · [Three first-seat continuations](https://github.com/e-wrks/eps/blob/main/papers/ClosedEventPipelines.md#three-continuations-at-the-first-acceptable-seat)

## Where the equivalence ends

Let a builder return, then ask another caller to drive the same plan twice. A lexical connection depending on the builder's activation has lost a required dependency. The regional version can put its typed root in a caller-supplied writable G, or give the caller the owning region with a valid entry root. Its method accepts a fresh input and fresh callbacks on each call. A same-owner edge preserves target identity. Copying bits for an eligible scalar preserves its value. Importing a graph from another owner needs a domain transfer or lookup with a stated identity contract. These choices matter even for an in-memory region. Reopening a published DBMR adds data layout, root validation and compatible method interpretation as further prerequisites. [Regional graph transfer](https://github.com/e-wrks/cod-lang/blob/main/design/RegionalAndLexicalStorageRefactor.md#graph-transfer-with-growing-source-or-destination) · [Result owners](https://github.com/e-wrks/cod-lang/blob/main/design/ConstructionAndAcquisition.md#result-bound-owners-and-ordinary-liveness)

Reentry supplies a second test. Give a rule a two-offer limit. Drive it again from inside its first terminal, with fresh input and an independent terminal. Each drive should have two offers available. A shared mutable “remaining” field lets one drive deplete the other. A stored configured limit and an invocation-local counter implement the stated contract. A customer-wide quota has a different, legitimate contract and needs an explicitly shared owner and a defined update order. The paper's drive claim also leaves preparation effects, allocation failures, cleanup failures and publishing costs to separate observations.

### Adapting a named operation to the plan’s lifetime

A named operation can outlive the activation that selected it. What must the plan retain if the operation reads a different dynamic binding on each call? In CoD, marking a method with `own` opts its named ownerless family into compiler-supplied forwarding receivers. Where the selection, owner and allocation authority are established, the compiler can construct a receiver for the selected operation. The plan retains that receiver in its owner. [Forwarding receiver contract](https://github.com/e-wrks/cod-lang/blob/c4f6aaf536adbeb35b9870224290439e82a8a620/spec/Calls.md#callable-selection-and-storage)

Consider a variant of the [archive functions](../applications/monad/audit.cod). The maintained client composes two opted-in functions. Here we opt in the combined function `shelf_for_report` instead. The caller supplies a reporting receiver and the authority to build the plan in its owner O.

```cod
export own func shelf_for_report(id:ReportId) -> ArchiveShelf {
    return shelf_for_batch(filing_batch(id))
}

proc shelf_on_issue(report:const ReportRequest in O)
    -> action[BookingOutcome -> ArchiveShelf] from (@report_base, @print) in O
    where [owner O] {
    return shelf_for_report · report
}
```

The compiler supplies a receiver that forwards to `shelf_for_report`. The library’s `·` stores that receiver and the reporting receiver in O. Its call method supplies the booking outcome to the reporting stage and passes the resulting ID to the shelf function. The caller can let the builder return before invoking the plan. Each receiver construction can fail before any reporting operation runs. [Function and procedure composition](https://github.com/e-wrks/cod-lang/blob/c4f6aaf536adbeb35b9870224290439e82a8a620/spec/libraries/Monad.md#function-and-procedure-layouts-of-composition)

We checked this variant in isolation with the [checked booter](https://github.com/e-wrks/cod-seed/commit/53bc42559a6080b0a913eafbac897a4085a90994). For order 17, we installed `@report_base` at 1000 after the builder returned and supplied outcome 80. The trace was `33 17`. One reporting call produced ID 171080 and the caller received shelf 17. Removing only `own` from the combined function made both declaration checking and hosted execution reject the composition at the function name.

The [audit module](../applications/monad/audit.cod) already declares `own proc consult_supervisor`. We prepared `action check in desk = consult_supervisor` once, printed marker 1 and called `check(3:UInt64)` with `@on_duty` set first to zero and then to one. The trace through the second result was `1 53 0 53 1`. Each 53 records one invocation. The same selected operation returned false and then true as the active binding changed.

The fare filter exposes the limit. A `here` body that reads the builder’s mutable cap needs that particular live slot. Its activation ends on return. Saving the current cap in a wrapper would silently give the snapshot row of the fare matrix. Preserving live updates requires putting the cap in a policy receiver with a sufficient lifetime and retaining its edge. The compiler can supply forwarding code. The application still decides what data survives and when each drive observes it.

## Two tests beyond fare search

**Parsing.** In the planned production toolchain `pcl.cod` is the parsing HLVM. The CoD parser is an application of that HLVM. A driver can compose and consume a grammar in one lexical scope. The independent-reader workload opens the external `cod.grammar` DBMR in a prebuilt frontend. Store alternative nodes and their typed grammar edges in G. On each drive supply input and session storage, a result owner N that covers subsequent tree use and four fresh callbacks for consumed success, consumed failure, empty success and empty failure. Ordinary ordered choice restores entry on either kind of rejection, including after consumption. This also applies to the last arm. Empty success commits to the left result. Consumption is a protocol decision and cannot in general be reconstructed from an offset comparison. The proposed rule contract selects one outcome exactly once on normal completion. General `here` callability by itself supplies no such law. To exercise independently releasable trees, one run closes the first result region while keeping G, then parses again into another result region with different callbacks. Expressing a generic owner-indexed rule interface and a storable heterogeneous graph remains part of the parser study. [Rule protocol](https://github.com/e-wrks/cod-lang/blob/main/design/ParserCombinatorLibSupport.md#the-rule-interface) · [External grammar workload](../applications/monad/protocol.md#external-codgrammar-as-the-first-hlvm-workload)

Suppose two clients keep their trees simultaneously, one in N1 and one in N2. The *same* expression rule must deliver each root in the owner supplied for that invocation. Capturing N1 when constructing the rule would give the second client the wrong tree lifetime. Capturing the first run’s cursor would also let one parse advance the other. A reader can share the verified grammar and its concrete type interpretations across runs of that image. Each run still supplies a separate session, an authorized output destination and its own continuations. Successful composition preserves these owner relationships in addition to the union of the declared effects.

**Event processing.** A live gateway and a replay driver can share the rule “decode frames, then normalize.” A synchronous admission step can use a fresh receiver. If work continues in a later Actor turn, preserve the chosen processing site or queue identity and the admitted payload under their actual ownership rules. Deliver with that turn's execution context. An observer must distinguish local admission from a later alarm. The event paper supplies an experiment in which splitting two readings across sites stays quiet, while pairing them at one site can emit an alarm. Re-selecting the site at delivery can change that outcome even with identical normalized values. [Live and replay ingress](https://github.com/e-wrks/eps/blob/main/papers/EventEffectPropagation.md#one-ingress-plan-for-live-and-replay) · [Worker observations](https://github.com/e-wrks/eps/blob/main/papers/EventEffectPropagation.md#a-worker-that-can-distinguish-the-histories)

For both domains, an operator can compose a reusable middle before a client supplies either endpoint. In PCL a regional `left <|> right` could build a grammar node with two typed child edges and defer its choice until a parse. A local numeric `RuleId` alone would identify neither the grammar owner nor the protocol of its result. A homogeneous arena of expression rules is a useful first case. Rules with different result types require additional evidence before an arbitrary stored child can be invoked safely. For an event pipeline the corresponding obligation is the compatibility of the two stages' message and transport protocols. A common composition idiom gives each library room to express its own obligations.

## Evidence and next experiments

Retaining a fare policy fixes which receiver a later drive uses. Retaining the rest of an *active* drive also requires a record of where to continue and where to return each answer. The filing study derives this distinction for a policy that uses its caller twice. [Effectful Lambda](EffectfulLambda.md#a-machine-for-the-fixed-answer-fragment)

The [closed-pipeline study](https://github.com/e-wrks/eps/blob/main/papers/ClosedEventPipelines.md#where-a-closed-event-pipeline-ends) and [open-network study](https://github.com/e-wrks/eps/blob/main/papers/EventEffectPropagation.md#connecting-two-closed-drives) extend the drive comparison to a seat admitted for later audit. Their joint [Event Processing Systems plan](https://github.com/e-wrks/eps/blob/main/design/EventProcessingSystems.md) uses that boundary to investigate what a local stage and its deployment adapters can share.

The fare traces are hand derivations. The forwarding examples above test selection and invocation in a live owner. The following experiments would test the broader argument and its limits.

1. Run all six cells of the fare matrix, then repeat with a slot rebind in isolation. A policy lookup at the wrong time should produce a distinguishable offer list.
2. Instrument both drive implementations with cursor identities and normal replies. Exercise an empty route, duplicate prices, a false reply, an outward return and a checked failure. Compare ordered events up to the stated observation boundary.
3. Drive the regional plan after its builder has returned and again during reentry. Check the lexical escape diagnostic separately. Reopen a data-only graph and repeat with a compatible reader. A stale callback, lost root or shared per-drive counter fails its corresponding case.
4. Compare the two representations on a real change request. Add an audit terminal, then replace a live source with replay. Record changed declarations, duplicated policy code and protocol adapters. These measurements could support or qualify the productivity rationale in the companion guide.
5. Compare the generated shelf receiver with an explicitly written forwarding receiver after the builder returns and the desk backing moves. Check the same shelf and filing count, then refuse allocation during preparation and check that filing never starts.

## Relation to prior work

Danvy and Nielsen study how defunctionalization represents functions as data and recovers application through an interpreter. CoD gives a domain-library author a related source-level choice. The added questions here are which actual owner keeps the graph valid, when its policy is bound, and which synchronous control destinations each execution supplies. A general transformation, full parser equivalence and measured development-cost results remain open research. [Danvy and Nielsen, *Defunctionalization at Work* (2001)](https://doi.org/10.7146/brics.v8i23.21684)

Brachthäuser, Schuster and Ostermann use second-class functions and capabilities to reason about the safe use of effect handlers. Their work gives a point of comparison for passing an operation a caller-supplied capability during a bounded execution. Tofte and Talpin use a stack of regions in a translation of a typed call-by-value language. Their storage semantics supplies another comparison for lifetimes. The CoD case combines scoped control with an explicitly owned application graph that another client may reopen. Its review obligation spans both lifetimes and the domain's decision about which values or identities survive. [*Effects as Capabilities* (2020)](https://doi.org/10.1145/3428194) · [*Implementation of the Typed Call-by-Value λ-Calculus Using a Stack of Regions* (1994)](https://doi.org/10.1145/174675.177855)

## Conclusion

A reusable plan must distinguish what survives preparation from what each invocation supplies anew. A forwarding receiver can retain a selected operation in a live owner while the caller supplies fresh dynamic bindings. A callback using a particular lexical slot still depends on the activation that owns it. Preserving a selection alone cannot extend that activation’s lifetime.

For the finite traversal studied here, matching binding choices and corresponding each offer, reply and cleanup gives the same observable drive. Changing even one binding from a snapshot to a live read breaks the argument under mutation. A type that identifies only the owner leaves that choice to the operation’s contract.
