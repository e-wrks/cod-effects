# Closures Are a Poor Man’s Objects

**Direct Lexical Access is all you need**

## Abstract

**Control never escapes. State can.** When state escapes, represent it with objects the machine can track and use directly.

How much of a program must a maintainer understand to remove a two-line helper? We reduce a reported mail bug to two edits. One changes how long a callback waits. The other changes which binding it reads. Either edit alone preserves the recipients. Together they send both messages to the same person. CoD¹ makes the distinction visible at the call site. A `here` body can borrow a live caller’s state. A notice records the decision that must survive.

## Can I inline this helper?

A [developer registering mail for delivery after commit](https://github.com/carljm/django-transaction-hooks/issues/17) found that every message went to the last recipient. The debugger showed a different function for each message. Even after fixing the bug, the developer worried about putting a loop around any function that might register a callback somewhere inside.

In our reduction, `on_commit` schedules a call for the end of the transaction. The loop calls this helper once for 17 and once for 42.

```python
def register_one(send, recipient):
    on_commit(lambda: send(recipient))
```

A maintainer inlines the helper. We omit the commit boundaries for a moment.

```python
def register_both(send):
    for recipient in (17, 42):
        on_commit(lambda: send(recipient))
```

Another maintainer changes the caller to commit the whole batch together. Neither maintainer changes the expression that sends the mail.

| When the caller commits | With the helper | After inlining |
| --- | --- | --- |
| After each recipient | 17, 42 | 17, 42 |
| After the loop | 17, 42 | **42, 42** |

**The helper was providing storage.** Each call gave `recipient` a fresh binding. Inlining left two closures reading one binding. Committing each iteration hid the difference because the first callback ran before the next assignment. With one commit, the first callback read the second recipient. [The maintainer’s explanation](https://github.com/carljm/django-transaction-hooks/issues/17#issuecomment-69368533)

To approve a local edit, the reviewer had to look *outward* for the caller that decides when the callback runs and *inward* for the call that gives each recipient a separate binding. Moving either boundary changed the meaning of code on the other side. Neither boundary appeared in `send(recipient)`.

For integer IDs, Python’s `lambda recipient=recipient: send(recipient)` settles the choice at registration. Our [runnable reduction](examples/CommitNotice.py) also rolls back the second registration. Only the first callback survives. In the inlined version it still sends to 42.

## Which call has to stay alive?

The chosen recipient’s ID has to survive registration. A count of messages sent during a preview has a different lifetime. A second preview should start at zero. Why make the reviewer trace both through the same chain of callbacks?

In [CommitNotice.cod](examples/CommitNotice.cod), `prepare` writes each ID into a `Notice` and returns the region that owns the notices. Its local bindings can expire. Later, the preview supplies a body to `deliver`.

```cod
val count <- 0
deliver(batch.first, batch.second, keep_second) (id) => {{
    count <-:+ 1
    behave @print(id)
}}
behave @print(count)
```

The library knows which notices to visit. Only the caller needs to know about the counter. **`here` is CoD¹’s solution to this use of a closure.** The caller’s body has [direct lexical access](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#direct-lexical-access) to `count`. The library accepts it through `here send(id:UInt64) -> void`. The library may invoke the body or forward it through another `here` parameter. It cannot save it for a later preview.

A forwarding call can even retire first. The original supplying invocation, the slots and owners the body uses, and its control destinations must remain live. Keeping a slot alone cannot restore a departed caller’s return destination. The [forwarding experiment](examples/FareChecks.md#which-call-has-to-stay-alive) moves retirement up one call to show where this breaks.

Now consider an edit that queues delivery until after the preview returns. The author has to change the interface. The reviewer can ask at that boundary who will own the count and where the answer should go.

## Where OOP, OsOP and COP meet

A preview should select the same recipients as a live run without mailing anyone. Three authors have different reasons to change the program.

- **Object-Oriented Programming (OOP) encapsulates state.** The notice keeps the recipient chosen at registration. Reusing the loop variable must leave that choice intact.
- **Objects-Oriented Programming (OsOP) expresses joint behavior.** Which notices should a batch deliver, and how often? A `knowhow` can name that operation. Its selected implementation can apply the commit decisions without making each notice understand transactions.
- **Capability-Oriented Programming (COP) connects behavior to this invocation.** A cap bounds the effects an action may require. The caller installs a recorder for a preview and a mail service for a live run. The notices can stay the same.

The example takes the commit decision as input and uses a plain procedure with a synchronous observer. The reusable operation and service installations describe a proposed design. A [separate experiment](examples/FareChecks.md#three-ways-to-get-203) exercises composition and changes the active installation.

## Conclusion

A language can support both escaping closures and nonescaping parameters. The Python repair is economical. CoD¹ excludes closure values and pays for extra declarations in its [explicit object model](https://github.com/e-wrks/cod-lang/blob/main/design/CallableViewsAndCaptures.md#language-model-no-closure-abstraction) so a maintainer tracing what survives a call can rule out every `here` body and inspect the retained objects.

Pass `batch.second` twice and CoD¹ still accepts the program. We reproduced **42, 42** that way. The wrong choice is visible in one call. Whether reviewers find it faster remains an empirical question.

Who should get the mail in the first place? [Objects Are a Poor Man’s Closures](ObjectsAreAPoorMansClosures.md) asks why answering that question should require designing a batch at all.
