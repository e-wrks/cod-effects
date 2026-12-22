# Closures Are a Poor Man’s Objects

**Direct Lexical Access is all you need**

## Abstract

**Control never escapes. State can.** A closure earns its brevity when a reader can see at a glance what a callback does and what it keeps alive. An explicit object earns its extra code when it makes clear which state each callback keeps private, which state it shares and who can change it.

Why, then, does CoD¹ rule out closure values altogether? A library can invoke a caller-supplied `here` body that still has direct access to the caller’s live variables. Work that survives the call must account for its state through ordinary ownership rules. In our example those rules let the runtime reclaim a batch of callbacks without tracing the objects they reference.

In a reconstruction of a reported mail bug, inlining a two-line Python helper makes two callbacks share one recipient binding. The same edit in CoD¹ preserves their separate recipients. In Rust, replacing a field read with an accessor changes how long a callback keeps an unrelated resource alive. Finally, Zulip’s delayed notifications show why the delivery queue itself may need to be chosen later.

## Can I inline this helper?

A [developer registering mail for delivery after commit](https://github.com/carljm/django-transaction-hooks/issues/17) saw a different function for each message in the debugger. Yet the last recipient got all the mail. Even after fixing the bug, the developer worried about putting a loop around another function that registered callbacks.

Here is our reconstruction. Jo and Lin should each get one message when the transaction commits.

```python
def make_callback(send, recipient):
    return lambda: send(recipient)

def register_both(send):
    for recipient in ("Jo", "Lin"):
        on_commit(make_callback(send, recipient))
```

This works. Now imagine a maintainer reading the helper as a convenient way to spell the lambda. It has no other callers. Why keep it?

```python
        on_commit(lambda: send(recipient))
```

The debugger still shows two functions. The expression `send(recipient)` is unchanged. If each iteration commits before the next one starts, the edit even passes a delivery test. Let the caller commit the batch after `register_both` returns and Lin gets both messages.

### The helper was an object factory

Think of each pending message as an object. What would you expect to find in its `recipient` field? Jo in the first and Lin in the second. **Each call to `make_callback` did the work of creating and initializing that field.** The parameter belonged to one invocation. The returned function kept its [closure cell](https://docs.python.org/3.13/reference/datamodel.html#function.__closure__) alive after that invocation returned.

After the edit, both functions use the loop variable in the same invocation of `register_both`. The second iteration rebinds that variable. The first callback reads it only when it runs. [The original maintainer’s explanation](https://github.com/carljm/django-transaction-hooks/issues/17#issuecomment-69368533)

| [Python replay](examples/CommitNotice.py) | Distinct functions | Distinct recipient cells | Recipients at batch commit |
| --- | --- | --- | --- |
| With the helper | 2 | 2 | Jo, Lin |
| After the handwritten inline | 2 | 1 | Lin, Lin |

The replay checks the cells directly. Assign `recipient = "Sam"` after the loop and the two inlined callbacks both reach Sam, even though nobody registered a message for Sam.

The trap is that `lambda: send(recipient)` still looks like the place where a message is created. The call that gave each message its own state has disappeared. To see what that costs, a reviewer has to find which invocation owns the binding, what can still write it and which caller decides when it will be read. A compiler inlining the helper correctly would have to preserve the separate bindings.

### When does a field earn its name?

The original helper makes a good case for a closure. Its caller needs just one operation, sending the message later. The two parameters tell us exactly what that operation needs. Declaring a type, initializing its fields and writing a call method would take more code to say the same thing.

Now review the loop. Both notices should use the same delivery log. Each must remember the name it was given. **Can registering the second callback redirect the first message?** If answering that question requires reconstructing which calls created which bindings, the short spelling has shifted work from the author to every reviewer. A field and the code that initializes it can put the answer next to the decision.

Either representation can keep more state alive than intended. In the replay, `send` is `sent.append`. Keeping that bound method alive also keeps the whole list alive, whether a closure captures the method or an object stores it in a field. The reason to make the state explicit is to expose that choice for review. The spelling alone tells us little about allocation cost.

## Try the same edit in CoD¹

CoD¹ makes this trade-off at the language level. Even the two-line helper pays the cost of spelling out the state that survives registration. What does a maintainer gain in return? Keep the same names and timing. Register both callbacks, return, then commit.

```cod
const ref names:const array[String, UInt64] = ["Jo", "Lin"]
for (i in 0 .. names.size) {{
    const ref recipient:const String = names[i]
    on_commit(tx, make_callback(log, recipient))
}}
```

In [CommitNotice.cod](examples/CommitNotice.cod) each pending notice is a [stateful owned callable](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#owned-callables). Two callbacks should share the delivery log, but each should remember its own recipient. We can see both decisions in the factory.

```cod
data Selection { recipient:String }
data Notice[owner G] { ref log:Deliveries, ref selection:Selection }

proc make_callback(log:Deliveries in G, recipient:const String in S)
    -> action[-> UInt64] with Mail in G ∀[owner G, const owner S] {
    ref target = make Selection in G { recipient = make String(recipient) in G }
    action callback:[-> UInt64] with Mail in G = make Notice in G { log = log; selection = target }
    return callback
}
```

The factory takes the string directly. A [stored string](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/libraries/String.md#immutable-text) belongs to its containing object’s owner, so `make String(recipient) in G` copies the name into the transaction’s region. Each call creates a new `Selection` there. The [typed action](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#callable-selection-and-storage) stored by `on_commit` retains the notice and its `()` operation. At commit that operation sends the name in `selection.recipient` to the log.

Now move the factory body into the loop.

```cod
const ref names:const array[String, UInt64] = ["Jo", "Lin"]
for (i in 0 .. names.size) {{
    const ref recipient:const String = names[i]
    ref target = make Selection in G { recipient = make String(recipient) in G }
    action callback:[-> UInt64] with Mail in G = make Notice in G { log = log; selection = target }
    on_commit(tx, callback)
}}
```

**The factory call disappears. The construction stays inside the loop.** The double braces give each iteration a local binding for `recipient`. Neither notice can consult that binding after registration returns. The first selection still holds `"Jo"` when the second notice is prepared for `"Lin"`.

### What would it take to send both messages to Lin?

Keep the same receiver type. Allocate a single `Selection` called `current` before entering the loop. Give every notice a reference to it.

```cod
const ref names:const array[String, UInt64] = ["Jo", "Lin"]
for (i in 0 .. names.size) {{
    const ref recipient:const String = names[i]
    current.recipient = make String(recipient) in G
    action callback:[-> UInt64] with Mail in G = make Notice in G { log = log; selection = current }
    on_commit(tx, callback)
}}
```

On the second iteration, the assignment to `current.recipient` overwrites the name the first callback will read. A reviewer can point to that line and ask, **“Why does preparing Lin’s mail change Jo’s?”** In Python the corresponding write looked like the ordinary advance of a loop variable.

| Recipients observed at commit | Factory | Handwritten inline | Explicit shared selection |
| --- | --- | --- | --- |
| Python, both registrations | Jo, Lin | Lin, Lin | — |
| CoD¹, both registrations | Jo, Lin | Jo, Lin | Lin, Lin |
| Python, roll back Lin’s registration | Jo | Lin | — |
| CoD¹, roll back Lin’s registration | Jo | Jo | Lin |

In the last row the transaction discards the second callback. **The first callback alone sends to Lin** in the shared version. Removing a pending call cannot undo the earlier write to the selection.

The tested booter requires an indexed loop here. The replay declares a `UInt64` index to match its implementation of `.size`. [CoD v0.7.3](https://github.com/e-wrks/cod-lang/releases/tag/v0.7.3) specifies direct iteration over the literal and gives `.size` the array’s index type.

The [Python replay](examples/CommitNotice.py) uses Django and SQLite. The [CoD¹ replay](examples/CommitNotice.cod) models a two-entry commit queue and a rollback of the last registration. It checks that the log is empty before commit, checks the name and count after each delivery, then verifies that a second commit sends nothing. Neither replay sends real mail.

## Which call has to stay alive?

The [same transaction](examples/CommitNotice.cod) has a second callback. The caller wants to count deliveries and needs the answer when `commit` returns. Only the library knows when to increment the counter.

```cod
val count <- 0
val sent <- commit(() => {{ (count <-:+ 1):void }}, tx)
assert count == sent
```

Requiring a counter object here would be a poor bargain. The caller already has the right variable in the right place. **All the library needs is permission to run the caller’s code while that variable is live.** That is the point of `here`.

### What direct lexical access buys the caller

The parameter `here observed() -> void` lets `commit` invoke the supplied body after each delivery. The name `count` still denotes the local variable of the particular call to `replay` that supplied the body. The first visit changes it from zero to one. The second changes the same slot from one to two. A recursive call to `replay` would have its own slot.

The [contract](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#direct-lexical-access) lets the library invoke the body repeatedly and forward it synchronously through a compatible `here` parameter. Reading the signature tells the caller that the library cannot keep the body for tomorrow. How often the library calls it still matters. The replay checks that separately.

We tried to turn this observer into pending work. To match the queue’s zero-argument, `UInt64`-returning actions, we used this small variation in the transaction example.

```cod
proc probe(here cb() -> UInt64, tx:Transaction in G) -> void ∀[owner G] {
    behave @print(cb())
    return
}
```

With `val amount <- 1` in `replay`, the call `probe(() => {{ return amount }}, tx)` printed one. Replacing `behave @print(cb())` with `tx.first = cb` failed declaration checking at the assignment. The two callbacks agree on their inputs and result. They make different promises about **when** the body can run.

### Why keeping the variable alive would solve only half the problem

A body can depend on a live destination for control as well as a live slot for data. In the [fare experiment](examples/FareChecks.md#which-call-has-to-stay-alive), `total` supplies a body, `relay` forwards it and `scan` offers fares of 80 and 95. The body adds each fare to `sum` and executes `return sum`.

| Body supplied by `total` | Where the first `return sum` goes | Result of `total` |
| --- | --- | --- |
| `(fare) => {{ … }}` | Back to `scan`, which offers the second fare | 175 |
| `(fare) => { … }` | Out of `total`, through the intervening cleanup | 80 |

The relay can retire before either visit. The invocation of `total` that supplied the body must still be live. Suppose the scanner could save the single-brace body until after `total` had returned. Even with `sum` safely stored in a heap cell, **where would the answer go?** Double braces give the body its own return destination. They leave the lifetime of its access to `sum` unchanged.

### Why not let the programmer choose?

A language could keep `here` and also offer escaping closures with explicit capture lists and local returns. A programmer could save a private copy of each recipient and share the log safely. The mail bug alone cannot rule out that design.

**The choice is optional for the author. It becomes compulsory reading for the maintainer.** Consider a change to background delivery. The old caller reads `count` as soon as `commit` returns. Even a perfectly safe shared counter could still read zero then. Someone must decide who owns the count, when it is final and how the caller learns that.

Keeping `here` would already prevent the library from silently queuing this observer. What does [excluding closure values](https://github.com/e-wrks/cod-lang/blob/v0.7.3/design/ComprehendOnDemand.md#彻底排除闭包这一语言抽象) buy beyond that? It gives readers one set of ownership rules for the state a callback retains. Follow the saved action to its receiver, then follow ordinary fields and references to their owners. The same reasoning that explains why Jo and Lin have separate selections explains why they share a log.

If capture has its own rules for copying, sharing or extending lifetimes, every library user may need to learn those rules alongside the object model. If a capture list means exactly what constructing a receiver means, its remaining advantage is concision. CoD¹ gives up that convenience so the same source forms identify retained state wherever it is created. An implementation may choose how to store a local variable. It [cannot extend its lifetime](https://github.com/e-wrks/cod-lang/blob/v0.7.3/design/CallableViewsAndCaptures.md#language-model-no-closure-abstraction) to make an otherwise invalid lexical access legal.

That is the scope of **Direct Lexical Access is all you need**. To let a library participate in a live call, supply a body. For work that survives that call, name the owner of the state and decide where the next call will deliver its result.

### Who reclaims Lin’s cancelled notice?

In the factory version, `rollback_last` replaces the second action with a no-op. Lin’s notice will never run. Jo’s notice still needs the shared delivery log. **Must the runtime now walk the graph to discover what it can free?**

The [replay](examples/CommitNotice.cod) can wait until the batch ends. The observer uses `count` directly while `replay` is live. It leaves no captured cell for a collector to reclaim. The notices, their recipient selections and the log all live in the region `store` owned by `replay`. Once the caller finishes checking the deliveries, it can release the entire region. Even [cycles inside a region](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Regions.md#graph-edges-and-backing-movement) need no special treatment at that boundary.

We inspected the LLVM IR emitted for `CommitNotice.cod`. The six calls to `replay` share a procedure with one region acquisition site and one release site in its cleanup. The [runtime](https://github.com/e-wrks/cod-seed/blob/bbf9217ed225ca9b703a01ad6add161e3823f3e1/booter/shared/runtime/cod_lang_runtime.c#L1184-L1188) calls a [storage release routine](https://github.com/e-wrks/cod-seed/blob/bbf9217ed225ca9b703a01ad6add161e3823f3e1/booter/shared/include/cod_region_storage.h#L66-L80) without following the notices’ references to the log.

This is how the closure decision supports **GC-free execution**. Direct lexical access cannot silently extend a local variable’s lifetime. A saved action must identify state with an adequate lifetime. Regional ownership then gives the runtime a point at which to reclaim the whole graph.

Tracing consumes CPU time even when it runs alongside application code. A mostly concurrent collector such as [G1](https://docs.oracle.com/en/java/javase/25/gctuning/garbage-first-g1-garbage-collector1.html) also stops application threads for some work. Running without a collector eliminates both the tracing work and the pauses it would impose.

The trade-off is visible in the rollback. Lin’s unused notice can occupy space until the batch ends. Allocation and cleanup still take time. Giving every transaction in a long-running service the same region would forfeit the advantage of [reclaiming each batch on completion](https://github.com/e-wrks/cod-mem-mgmt/blob/main/papers/CoarseGrainedOwnership.md#start-with-the-events-that-end-a-lifetime).

Reclamation also leaves open the question of **address space fragmentation**. Neither Rust’s ownership rules nor CoD¹’s regions guarantee a contiguous span for the next allocation. In [our companion paper’s fixed address window](https://github.com/e-wrks/cod-mem-mgmt/blob/main/papers/CoarseGrainedOwnership.md#how-1-gb-free-can-fail-a-10-mb-request), 125 free spans of 8 MB add up to 1 GB, yet a 10 MB virtual buffer cannot fit. Grouping allocations by lifetime lets the same allocator satisfy the request.

### Why not adopt Rust’s closures?

Rust offers a strong alternative. [Ownership](https://doc.rust-lang.org/book/ch04-01-what-is-ownership.html) lets a closure take Jo’s name with it and release it without a garbage collector. Rust can even leave the rest of a draft behind. **Can a maintainer tell when it will do so?**

Suppose preparing Jo’s message takes a temporary workspace, `draft.scratch`. Registration returns a callback to run at commit. We want to release the workspace as soon as registration returns. A maintainer encapsulates the field read in a method whose entire body is `&self.recipient`.

```rust
// Before
let callback = move || send(&draft.recipient);
// After
let callback = move || send(draft.recipient());
```

Both say `move`. That tells us the closure [captures by value](https://doc.rust-lang.org/reference/types/closure.html#capture-modes). To tell **what moves**, we must read the body. In [Rust 2021 and later editions](https://doc.rust-lang.org/stable/edition-guide/rust-2021/disjoint-capture-in-closures.html), the first closure takes just the `String` field. The second needs a `Draft` to borrow as `&self` when the callback runs. Even though the method only reads the name, the closure now owns the whole draft.

We compiled [the two versions](examples/notice_capture.rs) with Rust 1.85.1 in both the 2021 and 2024 editions. A destructor prints when the stand-in for the workspace is dropped. We then repeated the edit with an explicit `drop(draft.scratch)` just before returning the callback.

| How registration releases the workspace | Field read | Accessor |
| --- | --- | --- |
| Leave it to scope exit | Release → commit → send to Jo | Commit → send to Jo → release |
| Call `drop(draft.scratch)` | Release → commit → send to Jo | E0382, use of moved value |

The diagnostic helps. It points straight to a conflict between two claims on the workspace. **The harder review is the one that compiles.** A test that checks who got the mail still passes. To spot the longer lifetime, the reviewer must reconsider which fields the closure owns even though the edit touched only the recipient.

Rust gives the author a simple way to make the boundary explicit.

```rust
let recipient = draft.recipient;
let callback = move || send(&recipient);
```

CoD¹ makes that separation a rule for saved work. The `Notice` operation sees the log and the selection through its receiver. Replacing a field read with a method call on the selection cannot bring a local draft from registration into that receiver. Keeping the draft would require a path to it through stored state. For a callback that only needs the draft during registration, `here` already gives direct access.

The reviewer still has to check ownership. The extra declaration lets the reviewer start with the same list of fields before and after an edit to the callback body.

### What costs time during a refactor?

One edit can take several rounds of feedback. In [a study of people learning Rust](https://mhicks.me/papers/rust-challenges.pdf), participant P10 corrected a repeated type error across several methods, only to uncover borrowing errors in three places. Even automating a familiar refactoring requires reasoning about ownership. [Thy and colleagues’ Extract Method tool](https://andrecostea.github.io/pdf/rem-oopsla2023.pdf) infers how the extracted function should share its inputs and uses the compiler to check lifetimes. Neither study measures how much time a CoD¹ reviewer might save.

Waiting for a rebuild is a separate cost. In the [2025 Rust compiler performance survey](https://blog.rust-lang.org/2025/09/10/rust-compiler-performance-survey-2025-results/), 55% of respondents reported waiting over ten seconds after an edit on the project that gave them the most build trouble. Attributing that wait to borrow checking would require a compiler profile. In [Beránek’s profiles of `ripgrep`](https://kobzol.github.io/rust/rustc/2024/03/15/rustc-what-takes-so-long.html), LLVM dominated a clean debug build and linking took a much larger share after a small edit.

## Where OOP, OsOP and COP meet

Should we fix every delayed callback by saving everything it can see? Consider a notification that should **disappear** while it waits.

### Four pending notifications, one email

Suppose Jo and Lin are offline when two messages arrive in the same channel topic. Both users qualify for notifications about both messages within one batching interval. Lin comes back and reads both before the worker checks. Jo stays away. Under [Zulip’s notification rules](https://zulip.com/help/email-notifications), Jo should get one email covering both messages. Lin should get none.

Zulip’s [queue worker](https://github.com/zulip/zulip/blob/main/zerver/worker/missedmessage_emails.py#L96-L103) records a user ID, a message ID, a trigger and a scheduled time for each pending notification. When the batch comes due, the [notification handler](https://github.com/zulip/zulip/blob/main/zerver/lib/email_notifications.py#L712-L770) checks which messages that user still has unread and groups them by conversation. Zulip also has a [development mail backend](https://zulip.readthedocs.io/en/stable/subsystems/email.html#development-and-testing) that lets a developer inspect the outgoing mail.

**Remember the user. Check again whether they have read the message.** A factory that trusted the `unread` flag it saved at registration would preserve the wrong answer for Lin just as faithfully as it preserved the right name for Jo. Even if each callback checked the flag again, two independent calls to `send` would still give Jo two emails.

### What else did the bound method save?

A natural object-oriented design gives each user a batch and asks it to deliver itself. In [our Python model](examples/notification-batch/Batch.py), a worker prepares a zero-argument callback for each batch. This is a reconstruction of the design choice, independent of Zulip’s implementation. We use a list as the mail spool so we can inspect every submission.

```python
class Worker:
    # Fields omitted.
    def schedule(self, recipient, messages, read):
        batch = Batch(recipient, messages, read, self.queue, self.spool)
        self.pending.append(batch.deliver)

    def run(self):
        for callback in self.pending:
            callback()


class Batch:
    # Fields omitted.
    def deliver(self):
        groups = {}
        for message, topic in self.messages:
            if message not in self.read:
                groups.setdefault(topic, []).append(message)
        for group in groups.values():
            self.spool.append((self.queue, self.recipient, tuple(group)))
```

This works. Each bound method remembers the right user’s batch. It can consult the current read set and see both messages together. Now consider two maintenance requests.

**“Send a separate email for each unread message.”** Change the grouping key from `topic` to `message`. The edit is small. Checking it through the public method requires running delivery and inspecting the spool. A team that wants to display the planned emails must either repeat the grouping rule or arrange for delivery to write somewhere harmless. A method that returned a plan would let both teams use the same rule.

**“Preview the callbacks already waiting for commit.”** An operator wants to run the pending jobs on a preview worker. A maintainer uses `dataclasses.replace` to copy the worker with the same jobs and a different queue.

```python
worker = Worker("live", spool)
worker.schedule("Jo", messages, jo_read)
worker.schedule("Lin", messages, lin_read)
lin_read.update(["first", "second"])

preview = replace(worker, queue="preview")
preview.run()
```

The spool records **one live submission for Jo**. Why did the change to Lin’s read set take effect while the change of queue went unnoticed? `schedule` gave the batch a reference to the set that Lin updated. It also gave the batch the value of `self.queue` at scheduling time. The copied worker invokes the original bound methods. Its own queue field is never read by `run`.

Scheduling the jobs again on a preview worker works. That requires reconstructing the original inputs. Temporarily changing the queue on every batch would affect other callers sharing those receivers until someone restored the fields.

**Inlining the factory lost a binding we needed. Saving the method kept a binding we wanted to choose later.** Both calls look like `callback()`. To decide whether a preview is safe, a reviewer has to follow `run` back through `schedule` and into `Batch.deliver`.

### Give the batch rule and the delivery request separate names

Consider the same changes in a CoD¹ notification engine. The [executable model](examples/notification-batch/__main__.cod) fixes the batch size at two to make every outcome visible. In this example both messages are due in one channel.

**Object-Oriented Programming (OOP) encapsulates state.** The pending pair keeps the recipient and the two topics. Each user has a separate read record. Lin can read both messages after the jobs have been prepared without changing Jo’s record.

```cod
export data Pending { recipient:String, first:Topic, second:Topic }
export data Reads { first:bool, second:bool }
```

**Objects-Oriented Programming (OsOP) expresses joint behavior.** The [`Digest` contract](examples/notification-batch/Policy.cod) names an operation on a batch and a read record. A [separate module](examples/notification-batch/Digest.cod) supplies the selected implementation. A caller can ask `plan(jo, jo_reads)` what would go out before any queue has been chosen.

```cod
export knowhow Digest[Pending,Reads] {
    export func plan(batch:const Pending in G, seen:const Reads in S) -> Plan
        ∀[const owner G, const owner S] {
        if (seen.first && seen.second) { return Skip:Plan }
        if (seen.first) { return Second:Plan }
        if (seen.second) { return First:Plan }
        if (batch.first == batch.second) { return Together:Plan }
        return Separate:Plan
    }
}
```

For the first request, remove the `Together` branch. The remaining branches still exclude read messages. When both messages are unread the planner returns `Separate`, which the delivery code already handles. We tried both one-line edits. Both gave Jo two emails. The difference is what a maintainer can check in isolation. The CoD¹ replay checks `plan` before installing a queue or submitting a single envelope.

**Capability-Oriented Programming (COP) connects behavior to this invocation.** The job keeps the pending pair, the read record and the spool. The action takes zero arguments. Its [cap](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#capability-contracts-for-actions) makes the remaining queue requirement visible. The caller can prepare the action before choosing a queue.

```cod
cap Mail { val @queue:UInt64 }
data Job[owner G] { ref batch:Pending, ref seen:Reads, ref spool:Spool }
```

```cod
action for_jo:[-> UInt64] with Mail in store = make Job in store {
    batch = jo; seen = jo_reads; spool = spool
}
```

Only `enqueue` reads the destination, with `spool.queue <- Mail::@queue`. For the second request, the caller [installs](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#symbol-declarations-and-installations) the preview queue around the two calls. The same saved actions run again after the outer installation resumes.

```cod
effect Mail::@queue <- live;
{{
    effect Mail::@queue <- preview
    val recorded <- for_jo()
    val skipped <- for_lin()
    assert recorded == 1 && skipped == 0
}};
val sent <- for_jo()
val skipped <- for_lin()
assert sent == 1 && skipped == 0
```

| Observation in the two replays | Preview queue | Live queue |
| --- | --- | --- |
| Python, run the saved callbacks on a preview worker | Empty | Jo, both messages together |
| Python, schedule the jobs again on a preview worker | Jo, both messages together | Empty |
| CoD¹, invoke the saved actions inside the preview scope | Jo, both messages together | Empty |
| CoD¹, invoke those actions again after leaving the scope | Empty | Jo, both messages together |

Each row counts only new submissions. The replays also put the messages in different topics and check that Jo gets two separate emails in order. Run [`Batch.py`](examples/notification-batch/Batch.py) with Python and [`__main__.cod`](examples/notification-batch/__main__.cod) with `cod-booter --run`. Both use in-memory spools. The CoD¹ replay prints `4` for one preview, one live submission and two separate submissions.

### Dependency injection, taken seriously

An OO design can make the same separation. A worker that controls the call signature could use an injected planner and pass the queue explicitly.

```python
for envelope in planner.plan(batch, reads):
    spool.submit(queue, envelope)
```

Our commit queue already holds zero-argument callbacks. An OO application can inject a provider that resolves the queue when a callback runs. This works too. A maintainer now needs to know which dependency the application selects when it assembles the worker, which one the provider resolves on each call, and how far a temporary override reaches.

[OsOP and COP](OsOP.md#the-extra-letter) give dependency injection a first-class vocabulary. The `knowhow` head `Digest[Pending, Reads]` names the contract for the joint operation on those types. The selected implementation supplies `plan`. The action’s `with Mail` bounds the effects it may require. The scoped `effect` supplies the queue for this invocation. The vocabulary a reviewer uses to explain the design is also the vocabulary the compiler checks.

### Zero overhead for whom?

Imagine moving Jo’s job into a library. **How much of the original application’s dependency injection scheme must the next author reconstruct?** Our target is zero. The author still needs to understand what a digest means and when a preview should end. The language contracts should carry everything else needed to select the operation and supply its effects.

We made four independent edits to the [CoD¹ replay](examples/notification-batch/__main__.cod). For the first three, the compiler can answer a question a maintainer might otherwise have to trace through several calls.

| Edit | What the booter observed |
| --- | --- |
| Import `Digest` and `plan` from `Policy.cod` alone, omitting the implementation in `Digest.cod`. | Declaration checking rejected the call to `plan` for lack of a matching implementation. |
| Give the saved actions an empty cap while `enqueue` still reads `Mail::@queue`. | Checking the first action reported the missing queue symbol. |
| Keep the preview installation and remove the outer live installation. | The checker could no longer establish a supply for the queue after preview. |
| Make `enqueue` always write the live queue ID. | Declaration checking succeeded. The preview assertion failed. |

The last edit is the limit of the argument. A cap bounds what an action may request. It cannot make the action consult the queue. A reviewer still has to ask whether preview reached the intended destination.

**For people**, a zero-overhead abstraction lets a maintainer reason about the operation, its requirements and their scope without having to simulate a project’s injection mechanism mentally.

**For the machine**, the same principle means paying no more than equivalent hand-written code for the operation, the queue selection and the restoration of the previous queue. A [cap has no runtime payload](https://github.com/e-wrks/cod-lang/blob/v0.7.3/spec/Calls.md#cap-declarations-and-parameters). The queue value and the work of making it available still matter.

These are two design goals. The replay shows which obligations the checker discharges. Establishing the performance claims would require comparing generated code and observing maintainers making equivalent changes.

The same division in a high-level virtual machine (HLVM) explains how [one stored grammar can serve successive parses](AlgebraicEffectsIsAllYouNeed.md#the-cod-parser-as-an-application-of-the-parsing-hlvm). The grammar retains its rules. A combinator determines how several rules work together. A caller could install a different diagnostic reporter for each parse. Keeping the grammar alive gives us no reason to keep the first parse alive with it.

## Conclusion

The Python helper gave each message its own recipient binding. In CoD¹ the placement of `make Selection` makes that decision visible. A maintainer can remove the helper without first recognizing its role as a factory. Reproducing the shared binding requires [explicit shared state](https://github.com/e-wrks/cod-lang/blob/main/design/CallableViewsAndCaptures.md#language-model-no-closure-abstraction), while `here` lets a caller share a live counter directly. The extra receiver declaration gives the reader an ownership boundary to inspect. In this batch the runtime can reclaim all the notices together without a tracing collector. That removes GC pauses from this path without promising a bound on cleanup time.

The guarantee is narrow. Inlining the construction preserves the recipient. The Rust example shows why a reader might also want to know which other resources survive registration even when delivery is correct. In the notification example, the batch planner determines which messages still warrant delivery. The caller chooses where to send them when invoking the saved jobs. A programmer can still choose a shared selection or register the same receiver twice. The examples show where a reviewer can see those choices and which dependency errors the compiler catches.

Who should get the mail in the first place? [Objects Are a Poor Man’s Closures](ObjectsAreAPoorMansClosures.md) asks why answering that question should require designing a batch at all.
