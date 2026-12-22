# Closures Are a Poor Man’s Objects

**Direct Lexical Access is all you need**

## Abstract

**Control never escapes. State can.** When state escapes, represent it with objects the machine can track and use directly.

Can a maintainer tell that a two-line helper is acting as an object factory? We reduce a reported mail bug to a tempting edit. Moving a lambda into the loop still creates two functions. They now share a recipient binding. In CoD¹, removing the helper leaves two explicit constructions in place. We then show what a reviewer can see when two notices deliberately share a mutable recipient. We show why the recipient must survive registration and why the counter used during delivery can stay local.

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

[CommitNotice.cod](examples/CommitNotice.cod) gives the pending message a name. It stores the chosen recipient in a `Notice` and lets the caller supply the sending operation at delivery. Both notices and the names they refer to live in region `G`.

```cod
data Notice { recipient:String }
data Batch { ref first:Notice, ref second:Notice }

func make_notice(person:const Person in G) -> ref Notice in G ∀[owner G] {
    ref notice = make Notice in G { recipient = person.name }
    return notice
}
```

We write out two iterations so the reassignment is visible. On entry, `current` selects Jo. The batch will keep `a` and `b`.

```cod
ref a = make_notice(current)
current = lin
ref b = make_notice(current)
```

Suppose the maintainer again sees a redundant helper and substitutes its construction expression at both call sites.

```cod
ref a = make Notice in G { recipient = current.name }
current = lin
ref b = make Notice in G { recipient = current.name }
```

**The calls disappear. Both constructions remain.** The first initializer reads `current.name` while `current` selects Jo. The field keeps the selected string. Rebinding `current` changes what the second initializer reads. It cannot redirect the first field. When `prepare_inline` returns, its local reference slot can disappear. Neither notice needs it. [CoD v0.7.2 reference binding](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Storage.md#reference-assignment-and-swap)

[CommitNotice.cod](examples/CommitNotice.cod) checks both versions after the builder returns. Each produces two distinct notices addressed to Jo and Lin. Dropping `make Notice` too and leaving just `current.name` fails declaration checking at the `Batch` initializer. Its fields require notices. A `here` body that would look up `current.name` later cannot be stored there either. [Callable selection and storage](https://github.com/e-wrks/cod-lang/blob/v0.7.2/spec/Calls.md#callable-selection-and-storage)

### What would it take to send both messages to Lin?

Give the two notices a shared place to look up the recipient. In [SharedRecipient.cod](examples/SharedRecipient.cod) we replace the name field with a reference to a mutable selection.

```cod
data Selection { name:String }
data Notice { ref selection:Selection }
```

Now read this as a reviewer. You have just prepared Jo’s notice. What does the next assignment do to it?

```cod
ref current = make Selection in store { name = jo_name }
ref a = make Notice in store { selection = current }
current.name = lin_name
ref b = make Notice in store { selection = current }
```

**That assignment edits the very object Jo’s notice already refers to.** The local variable `current` can disappear. Both notices refer to the same selection in `store` and both read Lin. The same dependency that was implicit in the Python closure now appears as a field in each notice and a write to their shared target.

| Change between the two constructions | What the first notice sees | What the second sees |
| --- | --- | --- |
| `current = make Selection in store { name = lin_name }` | Jo | Lin |
| `current.name = lin_name` | Lin | Lin |

The program checks that `a` initially reads Jo and that `a` and `b` are distinct in both runs. Only the second run gives them the same selection. A reviewer can now point at the write and ask, **“Why does preparing Lin’s mail change Jo’s?”** The reviewer can spot the change to Jo’s notice before looking up when the transaction commits.

## Which call has to stay alive?

In the original batch, sharing is exactly what we want for a preview counter. The second visit must see the first visit’s update. A second preview should start at zero. Each preview supplies a fresh body to `deliver`.

```cod
const ref preview = make StringBuilder()
val count <- 0
deliver(batch, keep_second) (notice) => {{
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

The Python helper gave each message its own recipient binding. CoD¹ puts that decision in `make Notice`. A maintainer can remove the helper without first recognizing its role as a factory. Reproducing the shared binding requires a different [object model](https://github.com/e-wrks/cod-lang/blob/main/design/CallableViewsAndCaptures.md#language-model-no-closure-abstraction), while `here` lets a caller share a live counter directly.

The guarantee is narrow. Substituting the construction expression preserves the recipient. A programmer can still choose a shared selection or put the same notice in both batch fields. The examples show where a reviewer can see those choices. Whether reviewers catch them faster remains an empirical question.

Who should get the mail in the first place? [Objects Are a Poor Man’s Closures](ObjectsAreAPoorMansClosures.md) asks why answering that question should require designing a batch at all.
