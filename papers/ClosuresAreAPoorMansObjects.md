# Closures Are a Poor Man’s Objects

**Direct Lexical Access is all you need**

## Abstract

**Control never escapes. State can.** When state escapes, represent it with objects the machine can track and use directly.

When a callback outlives the call that created it, what survives of the original decision? In a reported mail bug, each recipient got a separate callback, yet every message went to the same person. We show how a binding can survive even as its value changes, and how partial application makes the intended choice explicit. We use this example to ask when direct lexical access suffices in CoD¹ and when a program needs an object of its own.

## Can I inline this helper?

A [developer registering mail for delivery after commit](https://github.com/carljm/django-transaction-hooks/issues/17) saw a distinct function for each message in the debugger. Yet the last recipient got all the mail. Even after fixing the bug, the developer worried about putting a loop around another function that registered callbacks.

In our reduction, Jo and Lin are the intended recipients. Each call to `on_commit` schedules a callback for the next successful commit. A maintainer wants to inline a helper that seems to do very little.

```python
def make_callback(send, recipient):
    return lambda: send(recipient)

def register_both(send):
    for recipient in ("Jo", "Lin"):
        on_commit(make_callback(send, recipient))
```

Replace the last line with `on_commit(lambda: send(recipient))`. If each iteration commits before the next one starts, both versions work. Now another maintainer wraps the whole call in one transaction. The callbacks will run after `register_both` returns.

**The helper gave each recipient a separate binding.** Each call created a fresh parameter that its closure kept alive. After inlining, both functions share one [closure cell](https://docs.python.org/3.13/reference/datamodel.html#function.__closure__) for the loop variable. The first iteration binds `recipient` to `"Jo"`. The second rebinds it to `"Lin"`. Each callback reads the cell when it runs. [The maintainer’s explanation](https://github.com/carljm/django-transaction-hooks/issues/17#issuecomment-69368533)

Try one more assignment, `recipient = "Sam"`, after the loop but before returning. Nobody registered a message for Sam. Both inlined callbacks send to Sam. **Keeping a binding alive gives a later call access to whatever that binding holds then.** The programmer wanted to preserve what it held at registration.

## Choose the recipient now, send later

Python’s [partial application](https://docs.python.org/3.13/library/functools.html#partial-objects) expresses that intent directly.

```python
from functools import partial

def register_both(send):
    for recipient in ("Jo", "Lin"):
        on_commit(partial(send, recipient))
```

Python evaluates `recipient` at registration. Each call to `partial` returns a separate callable object that stores `send` and the selected argument. Inspect their `.args` fields and you will find `("Jo",)` and `("Lin",)`. Calling either object needs no further lookup of `recipient`. [Django illustrates this form for commit callbacks](https://docs.djangoproject.com/en/5.2/topics/db/transactions/#performing-actions-after-commit).

| [Replay](examples/CommitNotice.py) | Helper | Inlined lambda | Partial application |
| --- | --- | --- | --- |
| Commit each iteration | Jo, Lin | Jo, Lin | Jo, Lin |
| Commit after return | Jo, Lin | Lin, Lin | Jo, Lin |
| Rebind to Sam before return, then commit | Jo, Lin | **Sam, Sam** | Jo, Lin |

Why prefer `partial` when the helper also works? A reviewer can see at registration exactly which argument the program keeps. With the lambda, even a reviewer who knows Python’s rules must find the call that creates the binding, the writes that can reach it and the caller that decides when it will be read.

The choice of argument still matters. Binding a mutable record lets the later call see edits to that record. Binding its immutable name string preserves the name selected now.

## Which call has to stay alive?

Now suppose we also want a running count during a preview. The second visit must see the first visit’s update to the counter. A second preview should start at zero. Here the very sharing that misdirected the mail is useful.

In [CommitNotice.cod](examples/CommitNotice.cod), `prepare` records each name in a `Notice` and returns the region that owns the notices. The Python `partial` binds both the recipient and `send` at registration. Here we keep just the name. The preview supplies the sending operation later, when it calls `deliver`.

```cod
const ref preview = make StringBuilder()
val count <- 0
deliver(batch.first, batch.second, keep_second) (notice) => {{
    count <-:+ 1
    append(preview, notice)
}}
```

The library knows which notices to visit. Only the caller needs to know about the preview and its counter. **`here` is CoD¹’s solution to this use of a closure.** The caller’s body has [direct lexical access](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#direct-lexical-access) to `count`. The library accepts it through `here send(notice:const Notice in G) -> void`. The library may invoke the body or forward it through another `here` parameter. It cannot save it for a later preview.

A forwarding call can even retire first. The original supplying invocation, the slots and owners the body uses, and its control destinations must remain live. Keeping a slot alone cannot restore a departed caller’s return destination. The [forwarding experiment](examples/FareChecks.md#which-call-has-to-stay-alive) moves retirement up one call to show where this breaks.

Now consider an edit that queues delivery until after the preview returns. The author has to change the interface. The reviewer can ask at that boundary who will own the count and where the answer should go.

## Where OOP, OsOP and COP meet

A preview should select the same recipients as a live run without mailing anyone. Three authors have different reasons to change the program.

- **Object-Oriented Programming (OOP) encapsulates state.** The notice keeps the recipient chosen at registration. Reusing the loop variable must leave that choice intact.
- **Objects-Oriented Programming (OsOP) expresses joint behavior.** Which notices should a batch deliver, and how often? A `knowhow` can name that operation. Its selected implementation can apply the commit decisions without making each notice understand transactions.
- **Capability-Oriented Programming (COP) connects behavior to this invocation.** A cap bounds the effects an action may require. The caller installs a recorder for a preview and a mail service for a live run. The notices can stay the same.

The example takes the commit decision as input and uses a plain procedure with a synchronous observer. The reusable operation and service installations describe a proposed design. A [separate experiment](examples/FareChecks.md#three-ways-to-get-203) exercises composition and changes the active installation.

## Conclusion

The recipient and the counter need opposite promises. Keep the recipient chosen earlier. Read the counter as it stands now. Python’s `partial` makes the first promise visible in a callable object. In CoD¹ the `here` parameter lets a caller safely share its local counter for the duration of a preview. By excluding closure values, CoD¹ commits to one [object model](https://github.com/e-wrks/cod-lang/blob/main/design/CallableViewsAndCaptures.md#language-model-no-closure-abstraction) for the state that must survive. A maintainer tracing that state can rule out every `here` body as a stored callback.

Pass `batch.second` twice and the program still type-checks. We got **Lin, Lin**. The count was right, but the check against the expected names failed. The wrong choice is visible in one call. Whether reviewers find it faster remains an empirical question.

Who should get the mail in the first place? [Objects Are a Poor Man’s Closures](ObjectsAreAPoorMansClosures.md) asks why answering that question should require designing a batch at all.
