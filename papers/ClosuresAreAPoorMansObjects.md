# Closures Are a Poor Man’s Objects

**Direct Lexical Access is all you need**

## Abstract

**Control never escapes. State can.** When state escapes, represent it with objects the machine can track and use directly.

Can a maintainer tell that a two-line helper is acting as an object factory? In a reconstruction of a reported mail bug, moving a Python lambda into a loop makes two pending callbacks share one recipient binding. We try the same edit in CoD¹. Each iteration still constructs a callable object with its own recipient. Reproducing the bug requires an explicit shared object and a write that changes whom the first callback will reach. A second case, Zulip’s delayed notifications, shows why the recipient must sometimes be remembered while the decision to send must wait.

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

Use the same two strings and the same timing. Register a zero-argument callback for each name, return from registration, then commit. Which name will the first callback read?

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

The commit queue needs two kinds of callback. A pending notice must survive the return from `register`. An observer that counts deliveries needs access to its caller’s local counter only while `commit` runs.

```cod
val count <- 0
val sent <- commit(() => {{ (count <-:+ 1):void }}, tx)
assert count == sent
```

The replay also checks each delivered name inside that observer. **`here` is CoD¹’s solution to this use of a closure.** The parameter `here observed() -> void` lets `commit` run the caller’s body after each delivery. The body has [direct lexical access](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#direct-lexical-access) to the same live `count` every time. The library cannot store it for the next transaction.

A forwarding call can even retire first. The original supplying invocation, the slots and owners the body uses, and its control destinations must remain live. Keeping a slot alone cannot restore a departed caller’s return destination. The [forwarding experiment](examples/FareChecks.md#which-call-has-to-stay-alive) moves retirement up one call to show where this breaks.

If the observer itself must run after its supplier returns, the interface must change. The reviewer can ask at that boundary who will own the count and where the answer should go.

## Where OOP, OsOP and COP meet

Should we fix every delayed callback by saving everything it can see? Consider a notification that should **disappear** while it waits.

### Four pending notifications, one email

Suppose Jo and Lin are offline when two messages arrive in the same channel topic. Both users qualify for notifications about both messages within one batching interval. Lin comes back and reads both before the worker checks. Jo stays away. Under [Zulip’s notification rules](https://zulip.com/help/email-notifications), Jo should get one email covering both messages. Lin should get none.

Zulip’s [queue worker](https://github.com/zulip/zulip/blob/main/zerver/worker/missedmessage_emails.py#L96-L103) records a user ID, a message ID, a trigger and a scheduled time for each pending notification. When the batch comes due, the [notification handler](https://github.com/zulip/zulip/blob/main/zerver/lib/email_notifications.py#L712-L770) checks which messages that user still has unread and groups them by conversation. Zulip also has a [development mail backend](https://zulip.readthedocs.io/en/stable/subsystems/email.html#development-and-testing) that lets a developer inspect the outgoing mail.

**Remember the user. Check again whether they have read the message.** A factory that trusted the `unread` flag it saved at registration would preserve the wrong answer for Lin just as faithfully as it preserved the right name for Jo. Even if each callback checked the flag again, two independent calls to `send` would still give Jo two emails.

### Three decisions a maintainer can change independently

Imagine implementing these requirements in a CoD¹ high-level virtual machine (HLVM) for notifications. The following division of responsibilities is our design proposal.

**Object-Oriented Programming (OOP) encapsulates state.** A pending notification keeps the user ID, message ID and due time. Where should the read flag live? The same message is read by Lin and unread by Jo. A record for the user–message pair can answer that question even after the worker has discarded the pending notification.

**Objects-Oriented Programming (OsOP) expresses joint behavior.** Which messages belong in one email? A selected [`knowhow` implementation](OsOP.md#the-extra-letter) can plan the batch using the pending notifications, current read records and messages. It drops Lin’s two entries and groups Jo’s by conversation. If the second message had arrived in a different topic, the same operation would produce two emails for Jo. If the product switches to one email per message, only the planning rule needs to change.

**Capability-Oriented Programming (COP) connects that behavior to a particular run.** Suppose the worker can either preview or deliver the plan. An action’s [cap](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#capability-contracts-for-actions) bounds the effects it may require. The caller [installs](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#symbol-declarations-and-installations) a recorder or a mail service for the delivery request. Hold the plan fixed. A preview should record one envelope for Jo. A live run should submit that same envelope for delivery. Saving a live sender in every pending notice would let an old decision bypass the preview.

The [commit replay](examples/CommitNotice.cod) isolates the first decision. Its `Mail` cap is empty and it writes to a log directly. A [separate CoD experiment](OsOP.md#what-survives-in-the-regular-compiler) shows that a stored action can observe a temporary installation and then the restored outer one. Neither experiment implements Zulip’s batching policy.

The same division explains how [one stored grammar can serve successive parses](AlgebraicEffectsIsAllYouNeed.md#the-cod-parser-as-an-application-of-the-parsing-hlvm). The grammar retains its rules. A combinator determines how several rules work together. A caller could install a different diagnostic reporter for each parse. Keeping the grammar alive gives us no reason to keep the first parse alive with it.

## Conclusion

The Python helper gave each message its own recipient binding. In CoD¹ the placement of `make Selection` makes that decision visible. A maintainer can remove the helper without first recognizing its role as a factory. Reproducing the shared binding requires [explicit shared state](https://github.com/e-wrks/cod-lang/blob/main/design/CallableViewsAndCaptures.md#language-model-no-closure-abstraction), while `here` lets a caller share a live counter directly.

The guarantee is narrow. Inlining the construction preserves the recipient. As the Zulip example shows, deciding which facts to retain still requires knowing the rule for delivery. A programmer can still choose a shared selection or register the same receiver twice. The examples show where a reviewer can see those choices. Whether reviewers catch them faster remains an empirical question.

Who should get the mail in the first place? [Objects Are a Poor Man’s Closures](ObjectsAreAPoorMansClosures.md) asks why answering that question should require designing a batch at all.
