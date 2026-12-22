# Closures Are a Poor Man’s Objects

**Direct Lexical Access is all you need**

## Abstract

**Control never escapes. State can.** When state escapes, represent it with objects the machine can track and use directly.

Can a maintainer tell that a two-line helper is acting as an object factory? In a reconstruction of a reported mail bug, moving a Python lambda into a loop makes two pending callbacks share one recipient binding. We try the same edit in CoD¹. Each iteration still constructs a callable object with its own recipient. Reproducing the bug requires an explicit shared object and a write that changes whom the first callback will reach.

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

## Try the same edit in CoD¹

Give both programs the same job. A loop visits Jo and Lin, registering one zero-argument callback per person. Registration returns before the transaction commits. When the callbacks finally run, what remains of the loop that created them?

In [CommitNotice.cod](examples/CommitNotice.cod) a pending call is a [stateful owned callable](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#owned-callables). The receiver remembers whom to reach. Its `()` method sends to that person when the transaction invokes it. CoD¹ reserves the `functor` declaration for stateless receivers, so we declare this one with `data`.

```cod
data Notice[owner G] { ref target:Person }

proc (Notice in G).(())() -> UInt64 ∀[const owner G] {
    return send(self.target)
}

proc make_callback(person:Person in G) -> action[-> UInt64] with Mail in G ∀[owner G] {
    action callback:[-> UInt64] with Mail in G = make Notice in G { target = person }
    return callback
}
```

The transaction and the callable objects live in the same region. `on_commit` stores a [typed action](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#callable-selection-and-storage) in the transaction. That field retains the receiver and the operation to invoke. The local name `callback` can expire.

As in Python, the loop visits each name in order. Both iterations rebind the same `recipient` parameter. The address book maps each name to the person whose inbox we can check after commit.

```cod
const ref names = ["Jo", "Lin"]
for (i in 0 .. names.size) {
    recipient = lookup(book, names[i:UInt32])
    on_commit(tx, make_callback(recipient))
}
```

Now move the body of `make_callback` into the loop. The double braces give `callback` a local scope for each iteration.

```cod
const ref names = ["Jo", "Lin"]
for (i in 0 .. names.size) {{
    recipient = lookup(book, names[i:UInt32])
    action callback:[-> UInt64] with Mail in G = make Notice in G { target = recipient }
    on_commit(tx, callback)
}}
```

**The factory call disappears. The construction stays inside the loop.** Each iteration creates a receiver in `G`. The first receiver’s `target` selects Jo. Rebinding `recipient` to Lin leaves that field alone. At commit, `tx.first()` and `tx.second()` each read their own receiver’s target. Neither call has a path back to the loop variable. [Reference binding](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Storage.md#reference-assignment-and-swap)

### What would it take to send both messages to Lin?

Make the shared state an object. In the third version each callback has its own `Follow` receiver, and each receiver points to the **same** mutable `Selection`. At commit, `Follow` looks up `selection.recipient`.

```cod
data Selection { ref recipient:Person }
data Follow[owner G] { ref selection:Selection }
```

Allocate the selection once, outside the loop. Each iteration now writes the recipient into that shared object.

```cod
ref current = make Selection in G { recipient = recipient }
const ref names = ["Jo", "Lin"]
for (i in 0 .. names.size) {{
    recipient = lookup(book, names[i:UInt32])
    current.recipient = recipient
    action callback:[-> UInt64] with Mail in G = make Follow in G { selection = current }
    on_commit(tx, callback)
}}
```

On the second iteration, `current.recipient = recipient` writes to the object the first callback will consult. A reviewer can point to that line and ask, **“Why does preparing Lin’s mail change Jo’s?”** The corresponding write in Python looked like the ordinary advance of a loop variable.

| Recipients observed at commit | Factory | Handwritten inline | Explicit shared selection |
| --- | --- | --- | --- |
| Python, both registrations | Jo, Lin | Lin, Lin | — |
| CoD¹, both registrations | Jo, Lin | Jo, Lin | Lin, Lin |
| Python, roll back Lin’s registration | Jo | Lin | — |
| CoD¹, roll back Lin’s registration | Jo | Jo | Lin |

In the last row the transaction discards the second callback. **The first callback alone sends to Lin** in the shared version. Removing a pending call cannot undo the earlier write to the selection.

The booter we tested accepts the array literal but cannot use it directly as a `for` source. We iterate a [range](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Iteration.md#range-and-slice-values) of indices instead. The array’s size is a `UInt64` and its [default index type](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/libraries/Collections.md#indexed-storage-and-traversal) is `UInt32`.

The [Python replay](examples/CommitNotice.py) uses Django and SQLite. The [CoD¹ replay](examples/CommitNotice.cod) models a two-entry commit queue and a rollback of the last registration. It checks both inboxes before commit and after each callback, then verifies that a second commit sends nothing. Each send increments the selected person’s inbox count and returns one. Neither replay sends real mail.

## Which call has to stay alive?

The commit queue needs two kinds of callback. A pending notice must survive the return from `register`. An observer that counts deliveries needs access to its caller’s local counter only while `commit` runs.

```cod
val count <- 0
val sent <- commit(() => {{ (count <-:+ 1):void }}, tx)
assert count == sent
```

The replay also checks the inboxes inside that observer. **`here` is CoD¹’s solution to this use of a closure.** The parameter `here observed() -> void` lets `commit` run the caller’s body after each delivery. The body has [direct lexical access](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#direct-lexical-access) to the same live `count` every time. The library cannot store it for the next transaction.

A forwarding call can even retire first. The original supplying invocation, the slots and owners the body uses, and its control destinations must remain live. Keeping a slot alone cannot restore a departed caller’s return destination. The [forwarding experiment](examples/FareChecks.md#which-call-has-to-stay-alive) moves retirement up one call to show where this breaks.

If the observer itself must run after its supplier returns, the interface must change. The reviewer can ask at that boundary who will own the count and where the answer should go.

## Where OOP, OsOP and COP meet

A preview should select the same recipients as a live run without mailing anyone. Three authors have different reasons to change the program.

- **Object-Oriented Programming (OOP) encapsulates state.** The notice keeps the recipient chosen at registration. Reusing the loop variable must leave that choice intact.
- **Objects-Oriented Programming (OsOP) expresses joint behavior.** Which notices should a batch deliver, and how often? A `knowhow` can name that operation. Its selected implementation can apply the commit decisions without making each notice understand transactions.
- **Capability-Oriented Programming (COP) connects behavior to this invocation.** A cap bounds the effects an action may require. The caller installs a recorder for a preview and a mail service for a live run. The notices can stay the same.

The replay uses an empty `Mail` cap and updates inboxes directly. Generalizing commit through a `knowhow` and installing alternate mail services are design possibilities. A [separate experiment](examples/FareChecks.md#three-ways-to-get-203) exercises composition and changes the active installation.

## Conclusion

The Python helper gave each message its own recipient binding. CoD¹ puts that decision in `make Notice`. A maintainer can remove the helper without first recognizing its role as a factory. Reproducing the shared binding requires a different [object model](https://github.com/e-wrks/cod-lang/blob/main/design/CallableViewsAndCaptures.md#language-model-no-closure-abstraction), while `here` lets a caller share a live counter directly.

The guarantee is narrow. Moving the construction into the loop preserves the recipient. A programmer can still choose a shared selection or register the same receiver twice. The examples show where a reviewer can see those choices. Whether reviewers catch them faster remains an empirical question.

Who should get the mail in the first place? [Objects Are a Poor Man’s Closures](ObjectsAreAPoorMansClosures.md) asks why answering that question should require designing a batch at all.
